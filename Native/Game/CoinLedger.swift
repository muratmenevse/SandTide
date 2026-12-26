import Foundation

struct RescueDebit: Codable, Equatable {
    let id: UUID
    let token: UUID
    let cost: Int
}

struct CoinLedger: Codable, Equatable {
    var balance = 150
    var pendingDebit: RescueDebit?
    var clearedLevels = Set<Int>()
    var bonusLevels = Set<Int>()
    var deliveredTransactions = Set<UInt64>()
    // Optional, so ledgers saved before daily gifts still load.
    var giftDay: Int?
    var giftStreak: Int?

    static let gifts = [15,20,25,30,35,40,75]

    /// The gift waiting on this calendar day, or nil once it has been claimed.
    /// Consecutive days climb through the week. A missed day starts it again.
    func gift(on day:Int) -> (step:Int, coins:Int)? {
        if let giftDay, day <= giftDay {return nil}
        let step = giftDay == day-1 ? (giftStreak ?? 0)%Self.gifts.count : 0
        return (step,Self.gifts[step])
    }

    mutating func claimGift(on day:Int) -> Int? {
        guard let gift = gift(on:day), credit(gift.coins) else {return nil}
        giftDay = day
        giftStreak = gift.step+1
        return gift.coins
    }

    mutating func settle(_ debit:RescueDebit, amount:Int) -> Bool {
        guard pendingDebit == debit, (1...75).contains(debit.cost),
              amount == 0 || (amount == debit.cost && credit(amount)) else {return false}
        pendingDebit = nil
        return true
    }

    mutating func credit(_ amount:Int) -> Bool {
        guard amount > 0, balance >= 0, balance <= Int.max - amount else {return false}
        balance += amount
        return true
    }

    mutating func deliver(id:UInt64, coins:Int, quantity:Int) -> Int? {
        guard !deliveredTransactions.contains(id), coins > 0, quantity > 0,
              quantity <= Int.max / coins, credit(coins * quantity) else {return nil}
        deliveredTransactions.insert(id)
        return coins * quantity
    }
}

/// Commit the balance and transaction IDs together before acknowledging StoreKit.
struct LedgerStore {
    var file = URL.applicationSupportDirectory.appending(path:"sandTideCoinLedger.v1.json")
    var defaults = UserDefaults.standard
    var migrateLegacy = true
    static let localTest = _isDebugAssertConfiguration() && ProcessInfo.processInfo.arguments.contains("-localStoreKitTest")
    static var current: LedgerStore {
        guard localTest else {return LedgerStore()}
        return LedgerStore(file:URL.applicationSupportDirectory.appending(path:"sandTideStoreKitTest.json"),
                           migrateLegacy:false)
    }
    static let legacyKey = "sandTideCoinLedger.v1"

    func load() throws -> CoinLedger {
        do {
            return try decode(Data(contentsOf:file))
        } catch CocoaError.fileReadNoSuchFile {
            guard migrateLegacy, let legacy = defaults.object(forKey:Self.legacyKey) else {return CoinLedger()}
            guard let data = legacy as? Data else {throw CocoaError(.fileReadCorruptFile)}
            let ledger = try decode(data)
            try save(ledger)
            defaults.removeObject(forKey:Self.legacyKey)
            return ledger
        }
    }

    private func decode(_ data:Data) throws -> CoinLedger {
        let ledger = try JSONDecoder().decode(CoinLedger.self,from:data)
        guard ledger.balance >= 0, ledger.bonusLevels.isSubset(of:ledger.clearedLevels),
              ledger.clearedLevels.allSatisfy({$0 > 0}) else {throw CocoaError(.fileReadCorruptFile)}
        return ledger
    }

    func save(_ ledger:CoinLedger) throws {
        try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
        try JSONEncoder().encode(ledger).write(to:file,options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication])
    }
}
