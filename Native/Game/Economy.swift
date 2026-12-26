import Foundation
import StoreKit
import UIKit

/// Earned coins stay local. In server mode only the verified wallet grants purchased coins.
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
    private let server = ServerWallet.enabled ? ServerWallet() : nil
    private var settling = false
    var balance: Int {ledger.balance + min(server?.balance ?? 0, Int.max - ledger.balance)}

    func refresh() async throws {
        guard let server else {return}
        try await server.refresh()
        if ledger.pendingDebit != nil {try await settleDebit()}
        NotificationCenter.default.post(name:Self.didChange,object:self)
    }

    // Commit a durable request ID before spending. On restart, any debit already
    // processed by the server is returned to this device as usable rescue credit.
    private func settleDebit() async throws {
        guard !settling, let server, let debit = ledger.pendingDebit else {throw ServerWallet.Failure.unavailable}
        settling = true
        defer {settling = false}
        let amount = try await server.debit(debit)
        var updated = ledger
        guard updated.settle(debit,amount:amount), persist(updated) else {throw ServerWallet.Failure.unavailable}
    }

    init(store:LedgerStore = .current) {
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
        switch Campaign.tier(level) {
        case .relief,.normal: return 20
        case .hard: return 40
        case .finale: return 75
        }
    }

    private var today: Int {
        Calendar(identifier:.gregorian).dateComponents([.day],from:DateComponents(
            calendar:Calendar(identifier:.gregorian),year:2026,month:1,day:1).date!,to:Date()).day ?? 0
    }
    var dailyGift: (step:Int, coins:Int)? {available ? ledger.gift(on:today) : nil}

    @discardableResult
    func claimDailyGift() -> Int {
        var updated = ledger
        guard let amount = updated.claimGift(on:today), persist(updated) else {return 0}
        SandAnalytics.shared.coins(amount,source:"daily_gift",balance:balance)
        return amount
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
    func spendForRescue() async -> Bool {await spend(rescueCost,source:"rescue")}

    /// Spends local coins first. The server releases at most 75 per request,
    /// so a larger price may take more than one retry-safe pull.
    @discardableResult
    func spend(_ cost:Int, source:String) async -> Bool {
        guard cost > 0, available, !settling, balance >= cost else {return false}
        while ledger.balance < cost {
            guard let server, let token = server.token, server.balance > 0 else {return false}
            if ledger.pendingDebit == nil {
                var pending = ledger
                pending.pendingDebit = RescueDebit(id:UUID(),token:token,cost:min(server.balance,75))
                guard persist(pending) else {return false}
            }
            let before = ledger.balance
            do {try await settleDebit()} catch {return false}
            guard ledger.balance > before else {return false}
        }
        var updated = ledger
        updated.balance -= cost
        guard persist(updated) else {return false}
        SandAnalytics.shared.coins(-cost,source:source,balance:balance)
        return true
    }

    /// Only call when a paid rescue or power failed to be applied.
    func refundRescue() {refund(rescueCost,source:"rescue")}
    func refund(_ amount:Int, source:String) {
        var updated = ledger
        if updated.credit(amount), persist(updated) {SandAnalytics.shared.coins(amount,source:source+"_refund",balance:balance)}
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
        if server != nil {
            Task {
                try? await refresh()
                for await result in StoreKit.Transaction.unfinished { _ = await deliver(result) }
            }
        }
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
            var options = Set<Product.PurchaseOption>()
            if let server {
                try await refresh()
                guard let token = server.token else {return .unavailable}
                options.insert(.appAccountToken(token))
            }
            switch try await product.purchase(options:options) {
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
              (transaction.environment == .xcode) == LedgerStore.localTest,
              transaction.appBundleID == Bundle.main.bundleIdentifier,
              transaction.productType == .consumable,
              transaction.revocationDate==nil,
              let pack = Pack.all.first(where:{$0.id==transaction.productID}) else {return false}
        if let server {
            guard let amount = try? await server.deliver(verification.jwsRepresentation) else {return false}
            NotificationCenter.default.post(name:Self.didChange,object:self)
            if amount > 0 {SandAnalytics.shared.purchaseDelivered(transaction,coins:amount,balance:balance)}
        } else if transaction.appAccountToken != nil {
            // A server purchase must never be fulfilled by an offline build.
            return false
        } else if !ledger.deliveredTransactions.contains(transaction.id) {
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
        case rescue, winBonus, shopCoins, hearts

        var dailyLimit: Int {
            switch self {
            case .rescue: return 3
            case .winBonus: return 3
            case .shopCoins: return 4
            case .hearts: return 3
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
