import Foundation
import StoreKit
import UIKit

/// Local prototype wallet. Keep the balance and delivery ledger in one persisted value so
/// a StoreKit transaction can be delivered exactly once even if finishing it is interrupted.
@MainActor
final class CoinWallet {
    struct Pack {
        let id: String
        let coins: Int

        static let all = [
            Pack(id:"com.muratmenevse.sandtide.native.coins.500",coins:500),
            Pack(id:"com.muratmenevse.sandtide.native.coins.1600",coins:1600),
            Pack(id:"com.muratmenevse.sandtide.native.coins.3600",coins:3600)
        ]
    }

    static let shared = CoinWallet()
    static let didChange = Notification.Name("SandTideCoinWalletDidChange")
    private let store: LedgerStore
    private var ledger: CoinLedger
    private(set) var available: Bool
    private var transactionTask: Task<Void,Never>?
    private var purchaseInProgress = false

    let rescueCost = 75
    let rewardedShopCoins = 25
    var balance: Int {ledger.balance}

    init(store:LedgerStore = LedgerStore()) {
        self.store = store
        do {
            ledger = try store.load()
            available = true
        } catch {
            // Preserve unreadable data for recovery. Never issue a second starter balance.
            ledger = CoinLedger(balance:0)
            available = false
        }
    }

    private func persist(_ updated:CoinLedger) -> Bool {
        guard available else {return false}
        do {
            try store.save(updated)
        } catch {
            available = false
            NotificationCenter.default.post(name:Self.didChange,object:self)
            return false
        }
        ledger = updated
        NotificationCenter.default.post(name:Self.didChange,object:self)
        return true
    }

    func rewardAmount(for level:Int) -> Int {
        level.isMultiple(of:10) ? 50 : 25
    }

    @discardableResult
    func rewardFirstClear(level:Int) -> Int {
        guard level>0, !ledger.clearedLevels.contains(level) else {return 0}
        let amount = rewardAmount(for:level)
        var updated = ledger
        updated.clearedLevels.insert(level)
        guard updated.credit(amount), persist(updated) else {return 0}
        SandAnalytics.shared.coins(amount,source:"level_clear",balance:balance,level:level)
        return amount
    }

    @discardableResult
    func rewardWinBonus(level:Int) -> Int {
        guard canRewardWinBonus(level:level) else {return 0}
        let amount = rewardAmount(for:level)
        var updated = ledger
        updated.bonusLevels.insert(level)
        guard updated.credit(amount), persist(updated) else {return 0}
        SandAnalytics.shared.coins(amount,source:"win_bonus_ad",balance:balance,level:level)
        return amount
    }

    func canRewardWinBonus(level:Int) -> Bool {
        available && ledger.clearedLevels.contains(level) && !ledger.bonusLevels.contains(level)
    }

    @discardableResult
    func spendForRescue() -> Bool {
        guard balance>=rescueCost else {return false}
        var updated = ledger
        updated.balance -= rescueCost
        guard persist(updated) else {return false}
        SandAnalytics.shared.coins(-rescueCost,source:"rescue",balance:balance)
        return true
    }

    /// Only call when a previously paid rescue failed to be applied.
    func refundRescue() {
        var updated = ledger
        if updated.credit(rescueCost), persist(updated) {SandAnalytics.shared.coins(rescueCost,source:"rescue_refund",balance:balance)}
    }

    /// The caller invokes this only after the rewarded-ad service reports a completed view.
    func rewardShopAd() -> Bool {
        var updated = ledger
        guard updated.credit(rewardedShopCoins), persist(updated) else {return false}
        SandAnalytics.shared.coins(rewardedShopCoins,source:"shop_ad",balance:balance)
        return true
    }

    func start() {
        guard transactionTask==nil else {return}
        transactionTask = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                guard !Task.isCancelled else {return}
                _ = await self?.deliver(result)
            }
        }
    }

    func products() async throws -> [Product] {
        let products = try await Product.products(for:Pack.all.map(\.id))
        return products.filter {$0.type == .consumable}
    }

    enum PurchaseOutcome {
        case delivered, cancelled, pending, unavailable, failed
    }

    func purchase(_ product:Product) async -> PurchaseOutcome {
        guard available, !purchaseInProgress, product.type == .consumable,
              Pack.all.contains(where:{$0.id==product.id}) else {return .unavailable}
        purchaseInProgress = true
        defer {purchaseInProgress = false}
        do {
            switch try await product.purchase() {
            case .success(let verification):
                return await deliver(verification) ? .delivered : .failed
            case .userCancelled:
                return .cancelled
            case .pending:
                return .pending
            @unknown default:
                return .failed
            }
        } catch {
            return .failed
        }
    }

    private func deliver(_ verification:VerificationResult<StoreKit.Transaction>) async -> Bool {
        guard available, case .verified(let transaction) = verification,
              transaction.appBundleID == Bundle.main.bundleIdentifier,
              transaction.productType == .consumable,
              transaction.revocationDate==nil,
              let pack = Pack.all.first(where:{$0.id==transaction.productID}) else {return false}
        if !ledger.deliveredTransactions.contains(transaction.id) {
            var updated = ledger
            guard let amount = updated.deliver(id:transaction.id, coins:pack.coins,
                                               quantity:transaction.purchasedQuantity) else {return false}
            guard persist(updated) else {return false}
            SandAnalytics.shared.purchaseDelivered(transaction,coins:amount,balance:balance)
        }
        await transaction.finish()
        return true
    }
}

/// A production SDK adapter must confirm the SDK's earned-reward callback before returning true.
@MainActor
protocol RewardedAdProvider: AnyObject {
    func isReady(_ placement:RewardedAds.Placement) -> Bool
    func show(_ placement:RewardedAds.Placement,from controller:UIViewController) async -> Bool
}

@MainActor
final class RewardedAds {
    enum Placement: String {
        case rescue, winBonus, shopCoins

        var dailyLimit: Int {
            switch self {
            case .rescue: return 3
            case .winBonus: return 3
            case .shopCoins: return 4
            }
        }
    }

    static let shared = RewardedAds()
    static let didChange = Notification.Name("SandTideRewardedAdsDidChange")
    var provider: RewardedAdProvider?
    private var showing = false
    private let defaults = UserDefaults.standard
    private let dayFormatter: DateFormatter = {
        let format = DateFormatter()
        format.locale = Locale(identifier:"en_US_POSIX")
        format.timeZone = TimeZone(secondsFromGMT:0)
        format.dateFormat = "yyyy-MM-dd"
        return format
    }()

    private func key(_ placement:Placement) -> String {
        "sandTide.ads.\(dayFormatter.string(from:Date())).\(placement.rawValue)"
    }

    func isReady(_ placement:Placement) -> Bool {
        !showing && (0..<placement.dailyLimit).contains(defaults.integer(forKey:key(placement))) &&
            (provider?.isReady(placement) ?? false)
    }

    func show(_ placement:Placement,from controller:UIViewController) async -> Bool {
        guard isReady(placement), let provider else {return false}
        let limitKey = key(placement)
        let count = defaults.integer(forKey:limitKey)
        guard (0..<placement.dailyLimit).contains(count) else {return false}
        showing = true
        defer {
            showing = false
            NotificationCenter.default.post(name:Self.didChange,object:self)
        }
        let details:[String:Any] = [
            "placement":placement.rawValue,
            "test_ad":AdMobProvider.shared.isTestMode ? 1:0
        ]
        SandAnalytics.shared.log("rewarded_ad_start",details)
        let completed = await provider.show(placement,from:controller)
        SandAnalytics.shared.log("rewarded_ad_result",details.merging(["completed":completed ? 1:0]){_,new in new})
        guard completed else {return false}
        defaults.set(count+1,forKey:limitKey)
        return true
    }
}
