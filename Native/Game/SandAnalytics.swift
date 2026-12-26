import Foundation
import FirebaseCore
import FirebaseAnalytics
import StoreKit

/// Only sends analytics after explicit player opt-in and a valid Firebase app configuration.
@MainActor
final class SandAnalytics {
    static let shared = SandAnalytics()
    private let defaults = UserDefaults.standard
    private let consentKey = "sandTideAnalyticsConsent"
    private(set) var isConfigured = false
    var isEnabled:Bool {isConfigured && defaults.bool(forKey:consentKey)}
    var shouldAsk:Bool {isConfigured && defaults.object(forKey:consentKey)==nil}

    func configure(){
        guard !isConfigured,
              let path = Bundle.main.path(forResource:"GoogleService-Info",ofType:"plist"),
              let options = FirebaseOptions(contentsOfFile:path),
              options.bundleID==Bundle.main.bundleIdentifier else {return}
        FirebaseApp.configure(options:options)
        isConfigured = true
        applyConsent(defaults.bool(forKey:consentKey))
    }

    func setEnabled(_ enabled:Bool){
        guard isConfigured else {return}
        defaults.set(enabled,forKey:consentKey)
        applyConsent(enabled)
    }

    private func applyConsent(_ enabled:Bool){
        // Analytics permission and advertising personalization are kept separate.
        Analytics.setConsent([
            .analyticsStorage:enabled ? .granted:.denied,
            .adStorage:.denied,
            .adUserData:.denied,
            .adPersonalization:.denied
        ])
        Analytics.setAnalyticsCollectionEnabled(enabled)
    }

    func log(_ name:String,_ parameters:[String:Any] = [:]){
        guard isEnabled else {return}
        Analytics.logEvent(name,parameters:parameters)
    }

    func setProgress(_ cleared:Int){
        guard isEnabled else {return}
        Analytics.setUserProperty(String(cleared),forName:"levels_cleared")
    }

    func nextAttempt(level:Int)->Int {
        guard isEnabled else {return 0}
        let key = "sandTide.analytics.attempt.\(level)"
        let count = min(Int.max-1,max(0,defaults.integer(forKey:key)))+1
        defaults.set(count,forKey:key)
        return count
    }

    func coins(_ quantity:Int,source:String,balance:Int,level:Int? = nil){
        var parameters:[String:Any] = [
            "virtual_currency_name":"coins",
            "value":abs(quantity),
            "source":source,
            "coin_balance":balance
        ]
        if let level {parameters["level_number"] = level}
        log(quantity>=0 ? "earn_virtual_currency":"spend_virtual_currency",parameters)
    }

    func purchaseDelivered(_ transaction:StoreKit.Transaction,coins:Int,balance:Int){
        guard isEnabled else {return}
        // A sandbox purchase is useful for testing fulfillment, but must not be
        // counted as real revenue in our production acquisition dashboards.
        let production = transaction.environment == .production
        log("coin_pack_delivered",[
            "product_id":transaction.productID,
            "coin_amount":coins,
            "coin_balance":balance,
            "test_purchase":production ? 0:1
        ])
        if production {Analytics.logTransaction(transaction)}
    }
}

/// Aggregates a run's actions into a single level-end event rather than
/// generating an event for every grain or rendering frame.
struct LevelAttempt {
    let level:Int
    let attempt:Int
    let difficulty:Int
    let beganAt:Float
    var deliveries = 0
    var stagingReplays = 0
    var overflowCount = 0
    var rescueCount = 0
    var peakStaging = 0

    var base:[String:Any] {
        ["level_number":level,"level_name":Level.title(level),"level_tier":Campaign.tier(level).rawValue,"attempt_number":attempt,"difficulty":difficulty]
    }

    func metrics(_ game:Level)->[String:Any] {
        let total = max(1,game.initial.reduce(0,+))
        let remaining = game.mass.reduce(0,+)
        return base.merging([
            "duration_seconds":Int(max(0,game.time-beganAt)),
            "sand_remaining_pct":Int(100*remaining/total),
            "elephants_sent":deliveries+stagingReplays,
            "staging_replays":stagingReplays,
            "peak_staging":peakStaging,
            "overflows":overflowCount,
            "rescues":rescueCount
        ]){_,new in new}
    }
}
