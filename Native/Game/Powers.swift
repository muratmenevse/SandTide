import Foundation

/// Boosts bought with coins. Each one lasts for the current run only.
enum Power: Int, CaseIterable {
    case tray, space, giant

    /// Prices sit around the rescue (75). A plain level pays 20, a hard one 40,
    /// so a power costs two to four levels of play and saving for one is a choice.
    var cost: Int {
        switch self {
        case .tray: return 40   // Faster play. Rarely saves a run alone.
        case .space: return 60  // Like a rescue bought ahead, so a little cheaper.
        case .giant: return 90  // Clears an elephant's whole share of open sand at once.
        }
    }

    var unlockLevel: Int {
        switch self {
        case .tray: return 12
        case .space: return 16
        case .giant: return 20
        }
    }

    var title: String {
        switch self {
        case .tray: return "+1 Tray"
        case .space: return "+1 Space"
        case .giant: return "Giant"
        }
    }

    var detail: String {
        switch self {
        case .tray: return "One more tray on the belt for this level."
        case .space: return "One more return space for this level."
        case .giant: return "Tap an awake elephant. A giant swallows its whole load of sand at once."
        }
    }

    func unlocked(at level:Int) -> Bool {level >= unlockLevel}

    private static let freeKey = "sandTide.freePowers"
    /// The first use of each power is free, so every player sees what it does.
    static func isFree(_ power:Power, defaults:UserDefaults = .standard) -> Bool {
        !(defaults.array(forKey:freeKey) as? [Int] ?? []).contains(power.rawValue)
    }
    static func useFree(_ power:Power, defaults:UserDefaults = .standard) {
        defaults.set((defaults.array(forKey:freeKey) as? [Int] ?? []) + [power.rawValue],forKey:freeKey)
    }
}

/// Five lives. Starting a level takes one, winning gives it back, so a loss or
/// leaving mid-level costs a heart. One returns every 30 minutes, up to five.
struct Hearts {
    static let max = 5
    static let refillSeconds: TimeInterval = 30*60
    static let refillCost = 90
    /// The tutorial levels never cost a heart.
    static let freeThrough = 5
    static let didChange = Notification.Name("SandTideHeartsDidChange")

    var defaults = UserDefaults.standard
    var now: () -> Date = Date.init
    private let countKey = "sandTide.hearts", stampKey = "sandTide.heartsSince"

    /// Hearts after adding every one that has regrown since the last change.
    var count: Int {settle().count}

    /// Seconds until the next heart, or nil when full.
    var nextIn: TimeInterval? {
        let state = settle()
        guard state.count < Self.max else {return nil}
        return Swift.max(0,Self.refillSeconds-now().timeIntervalSince(state.since))
    }

    private func settle() -> (count:Int, since:Date) {
        guard defaults.object(forKey:countKey) != nil else {return (Self.max,now())}
        let stored = Swift.min(Self.max,Swift.max(0,defaults.integer(forKey:countKey)))
        let since = defaults.object(forKey:stampKey) as? Date ?? now()
        if stored >= Self.max {return (Self.max,now())}
        // A clock set backwards never takes hearts away or grants them.
        let elapsed = Swift.max(0,now().timeIntervalSince(since))
        let grown = Int(elapsed/Self.refillSeconds)
        let count = Swift.min(Self.max,stored+grown)
        let next = since.addingTimeInterval(Double(grown)*Self.refillSeconds)
        return (count, count >= Self.max ? now() : (since > now() ? now() : next))
    }

    private func store(_ count:Int, since:Date) {
        defaults.set(count,forKey:countKey)
        defaults.set(since,forKey:stampKey)
        NotificationCenter.default.post(name:Self.didChange,object:nil)
    }

    /// Takes a heart to start a level. False when none are left.
    @discardableResult
    func take() -> Bool {
        let state = settle()
        guard state.count > 0 else {return false}
        // The 30 minutes start when the player drops below five.
        store(state.count-1, since:state.count >= Self.max ? now() : state.since)
        return true
    }

    func give(_ amount:Int = 1) {
        let state = settle()
        let count = Swift.min(Self.max,state.count+amount)
        store(count, since:count >= Self.max ? now() : state.since)
    }

    func fill() {store(Self.max, since:now())}
}
