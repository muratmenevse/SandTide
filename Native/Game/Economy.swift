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

    private struct Ledger: Codable {
        var balance = 150
        var clearedLevels = Set<Int>()
        var bonusLevels = Set<Int>()
        var deliveredTransactions = Set<UInt64>()
    }

    static let shared = CoinWallet()
    static let didChange = Notification.Name("SandTideCoinWalletDidChange")
    private let storageKey = "sandTideCoinLedger.v1"
    private let defaults: UserDefaults
    private var ledger: Ledger
    private var transactionTask: Task<Void,Never>?
    private var purchaseInProgress = false

    let rescueCost = 75
    let rewardedShopCoins = 25
    var balance: Int {ledger.balance}

    init(defaults:UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey:storageKey),
           let saved = try? JSONDecoder().decode(Ledger.self,from:data) {
            ledger = saved
        } else {
            ledger = Ledger()
        }
    }

    @discardableResult
    private func persist(_ updated:Ledger) -> Bool {
        guard let data = try? JSONEncoder().encode(updated) else {return false}
        defaults.set(data,forKey:storageKey)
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
        updated.balance += amount
        guard persist(updated) else {return 0}
        SandAnalytics.shared.coins(amount,source:"level_clear",balance:balance,level:level)
        return amount
    }

    @discardableResult
    func rewardWinBonus(level:Int) -> Int {
        guard ledger.clearedLevels.contains(level), !ledger.bonusLevels.contains(level) else {return 0}
        let amount = rewardAmount(for:level)
        var updated = ledger
        updated.bonusLevels.insert(level)
        updated.balance += amount
        guard persist(updated) else {return 0}
        SandAnalytics.shared.coins(amount,source:"win_bonus_ad",balance:balance,level:level)
        return amount
    }

    func canRewardWinBonus(level:Int) -> Bool {
        ledger.clearedLevels.contains(level) && !ledger.bonusLevels.contains(level)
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
        updated.balance += rescueCost
        if persist(updated) {SandAnalytics.shared.coins(rescueCost,source:"rescue_refund",balance:balance)}
    }

    /// The caller invokes this only after the rewarded-ad service reports a completed view.
    func rewardShopAd() {
        var updated = ledger
        updated.balance += rewardedShopCoins
        if persist(updated) {SandAnalytics.shared.coins(rewardedShopCoins,source:"shop_ad",balance:balance)}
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
        guard !purchaseInProgress, product.type == .consumable,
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
        guard case .verified(let transaction) = verification,
              transaction.productType == .consumable,
              transaction.revocationDate==nil,
              let pack = Pack.all.first(where:{$0.id==transaction.productID}) else {return false}
        if !ledger.deliveredTransactions.contains(transaction.id) {
            let quantity = max(1,transaction.purchasedQuantity)
            var updated = ledger
            updated.balance += pack.coins*quantity
            updated.deliveredTransactions.insert(transaction.id)
            guard persist(updated) else {return false}
            SandAnalytics.shared.purchaseDelivered(transaction,coins:pack.coins*quantity,balance:balance)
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
        !showing && defaults.integer(forKey:key(placement))<placement.dailyLimit &&
            (provider?.isReady(placement) ?? false)
    }

    /// No provider is installed in development builds, so this always declines until configured.
    func show(_ placement:Placement,from controller:UIViewController) async -> Bool {
        guard isReady(placement), let provider else {return false}
        let limitKey = key(placement)
        showing = true
        defer {showing = false}
        let details:[String:Any] = [
            "placement":placement.rawValue,
            "test_ad":AdMobProvider.shared.isTestMode ? 1:0
        ]
        SandAnalytics.shared.log("rewarded_ad_start",details)
        let completed = await provider.show(placement,from:controller)
        SandAnalytics.shared.log("rewarded_ad_result",details.merging(["completed":completed ? 1:0]){_,new in new})
        guard completed else {return false}
        defaults.set(defaults.integer(forKey:limitKey)+1,forKey:limitKey)
        return true
    }
}
