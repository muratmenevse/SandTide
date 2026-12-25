import Foundation

let suite = "SandTideWalletTests.\(UUID().uuidString)"
let defaults = UserDefaults(suiteName:suite)!
let folder = FileManager.default.temporaryDirectory.appending(path:suite)
let store = LedgerStore(file:folder.appending(path:"ledger.json"),defaults:defaults)
defer {
    defaults.removePersistentDomain(forName:suite)
    try? FileManager.default.removeItem(at:folder)
}

var ledger = try store.load()
precondition(ledger.balance == 150)
precondition(ledger.deliver(id:1,coins:500,quantity:2) == 1000)
precondition(ledger.balance == 1150)
ledger.clearedLevels.insert(1)
ledger.bonusLevels.insert(1)
defaults.set(try JSONEncoder().encode(ledger),forKey:LedgerStore.legacyKey)
let testStore = LedgerStore(file:folder.appending(path:"test.json"),defaults:defaults,migrateLegacy:false)
var testCoins = try testStore.load()
precondition(testCoins.balance == 150)
precondition(testCoins.deliver(id:1,coins:500,quantity:1) == 500)
try testStore.save(testCoins)
let simulated = try testStore.load()
precondition(simulated.balance == 650)
let migrated = try store.load()
precondition(migrated == ledger && defaults.object(forKey:LedgerStore.legacyKey) == nil)
var reopened = try store.load()
precondition(reopened.deliver(id:1,coins:500,quantity:2) == nil)
for quantity in [0,-1,Int.max] {
    precondition(reopened.deliver(id:2,coins:500,quantity:quantity) == nil)
}
precondition(!reopened.credit(Int.max) && reopened == ledger)
let debit = RescueDebit(id:UUID(),token:UUID(),cost:50)
reopened.pendingDebit = debit
try store.save(reopened)
var recovered = try store.load()
precondition(!recovered.settle(debit,amount:75))
precondition(recovered.settle(debit,amount:50))
precondition(!recovered.settle(debit,amount:50))
precondition(recovered.balance == ledger.balance + 50 && recovered.pendingDebit == nil)
try store.save(recovered)
let settled = try store.load()
precondition(settled == recovered)
try Data("broken".utf8).write(to:store.file)
do {
    _ = try store.load()
    fatalError("Corrupt ledger was silently reset")
} catch is DecodingError {}
let original = try Data(contentsOf:store.file)
precondition(original == Data("broken".utf8))
print("Wallet migration, persistence, duplicate delivery, overflow and corruption passed")
