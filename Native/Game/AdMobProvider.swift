import GoogleMobileAds
import UserMessagingPlatform
import UIKit

/// One adapter for the three optional reward placements. The shipped test build
/// uses Google's public demonstration IDs, so playtesting never generates revenue.
@MainActor
final class AdMobProvider:NSObject, RewardedAdProvider, FullScreenContentDelegate {
    static let shared = AdMobProvider()
    static let testUnit = "ca-app-pub-3940256099942544/1712485313"

    private struct CachedAd {
        let ad:RewardedAd
        let loadedAt:Date
    }

    private let placements:[RewardedAds.Placement] = [.rescue,.winBonus,.shopCoins,.hearts]
    private let mode = Bundle.main.object(forInfoDictionaryKey:"SandTideAdMode") as? String ?? "disabled"
    private let configuredUnits = Bundle.main.object(forInfoDictionaryKey:"SandTideAdUnits") as? [String:String] ?? [:]
    private var loaded:[RewardedAds.Placement:CachedAd] = [:]
    private var loading = Set<RewardedAds.Placement>()
    private var generation = 0
    private var consentStarted = false
    private var consentInProgress = false
    private var initializing = false
    private var initialized = false
    private var currentAd:RewardedAd?
    private var currentPlacement:RewardedAds.Placement?
    private var completion:CheckedContinuation<Bool,Never>?
    private var earned = false

    var isTestMode:Bool {mode=="test"}
    var requiresPrivacyOptions:Bool {
        ConsentInformation.shared.privacyOptionsRequirementStatus == .required
    }

    private func unit(for placement:RewardedAds.Placement)->String? {
        if isTestMode {return Self.testUnit}
        guard mode=="live",
              let appID = Bundle.main.object(forInfoDictionaryKey:"GADApplicationIdentifier") as? String,
              appID.hasPrefix("ca-app-pub-"), appID.contains("~"), !appID.contains("3940256099942544"),
              let id = configuredUnits[placement.rawValue], id.hasPrefix("ca-app-pub-"), id.contains("/"),
              !id.contains("3940256099942544") else {return nil}
        return id
    }

    private func topController(_ root:UIViewController)->UIViewController {
        var visible = root
        while let presented = visible.presentedViewController, !presented.isBeingDismissed {
            visible = presented
        }
        return visible
    }

    func prepare(from root:UIViewController) {
        guard !consentStarted, !consentInProgress, completion==nil, placements.contains(where:{unit(for:$0) != nil}) else {return}
        consentStarted = true
        consentInProgress = true
        RewardedAds.shared.provider = self
        ConsentInformation.shared.requestConsentInfoUpdate(with:RequestParameters()){ [weak self,weak root] error in
            Task { @MainActor in
                guard let self else {return}
                if error==nil, let root {
                    do {
                        try await ConsentForm.loadAndPresentIfRequired(from:self.topController(root))
                    } catch {
                        self.consentStarted = false
                    }
                } else {
                    self.consentStarted = false
                }
                self.consentInProgress = false
                if self.isTestMode {
                    print("Sand Tide test ads consent: \(ConsentInformation.shared.canRequestAds)")
                }
                self.startIfPermitted()
            }
        }
    }

    func presentPrivacyOptions(from controller:UIViewController) async {
        guard requiresPrivacyOptions, !consentInProgress, completion==nil else {return}
        consentInProgress = true
        generation += 1
        loaded.removeAll()
        loading.removeAll()
        notify()
        do {
            try await ConsentForm.presentPrivacyOptionsForm(from:topController(controller))
        } catch {
            if isTestMode {print("AdMob privacy options unavailable")}
        }
        consentInProgress = false
        startIfPermitted()
    }

    private func startIfPermitted() {
        guard ConsentInformation.shared.canRequestAds, !consentInProgress else {notify();return}
        if initialized {
            for placement in placements {preload(placement)}
            notify()
            return
        }
        guard !initializing else {return}
        initializing = true
        MobileAds.shared.start { [weak self] _ in
            Task { @MainActor in
                guard let self else {return}
                self.initializing = false
                self.initialized = true
                self.startIfPermitted()
            }
        }
    }

    private func notify() {
        NotificationCenter.default.post(name:RewardedAds.didChange,object:nil)
    }

    private func preload(_ placement:RewardedAds.Placement) {
        guard initialized, !consentInProgress, ConsentInformation.shared.canRequestAds,
              loaded[placement]==nil, !loading.contains(placement),
              let unit = unit(for:placement) else {return}
        loading.insert(placement)
        let requestGeneration = generation
        Task { @MainActor [weak self] in
            guard let self else {return}
            defer {
                if self.generation==requestGeneration {self.loading.remove(placement)}
            }
            while !Task.isCancelled, self.generation==requestGeneration,
                  !self.consentInProgress, ConsentInformation.shared.canRequestAds {
                do {
                    let ad = try await RewardedAd.load(with:unit,request:Request())
                    guard self.generation==requestGeneration, ConsentInformation.shared.canRequestAds else {return}
                    ad.fullScreenContentDelegate = self
                    self.loaded[placement] = CachedAd(ad:ad,loadedAt:Date())
                    if self.isTestMode {print("Sand Tide test ad ready: \(placement.rawValue)")}
                    self.notify()
                    return
                } catch {
                    if self.isTestMode {print("Rewarded ad load failed (\(placement.rawValue))")}
                    try? await Task.sleep(for:.seconds(30))
                }
            }
        }
    }

    func isReady(_ placement:RewardedAds.Placement)->Bool {
        guard initialized, !consentInProgress, ConsentInformation.shared.canRequestAds else {return false}
        if let cached = loaded[placement], Date().timeIntervalSince(cached.loadedAt)<55*60 {
            return completion==nil
        }
        loaded.removeValue(forKey:placement)
        preload(placement)
        return false
    }

    func show(_ placement:RewardedAds.Placement,from controller:UIViewController) async -> Bool {
        guard isReady(placement), let cached = loaded.removeValue(forKey:placement) else {return false}
        let presenter = topController(controller)
        do {try cached.ad.canPresent(from:presenter)}
        catch {preload(placement);return false}
        currentAd = cached.ad
        currentPlacement = placement
        earned = false
        return await withCheckedContinuation { continuation in
            completion = continuation
            cached.ad.present(from:presenter){ [weak self,weak ad=cached.ad] in
                guard let self, let ad, self.currentAd === ad else {return}
                self.earned = true
            }
        }
    }

    func adDidDismissFullScreenContent(_ ad:FullScreenPresentingAd) {
        guard (ad as AnyObject) === currentAd else {return}
        finish(success:earned)
    }

    func ad(_ ad:FullScreenPresentingAd,didFailToPresentFullScreenContentWithError error:Error) {
        guard (ad as AnyObject) === currentAd else {return}
        finish(success:false)
    }

    private func finish(success:Bool) {
        let continuation = completion
        let placement = currentPlacement
        completion = nil
        currentPlacement = nil
        currentAd = nil
        earned = false
        continuation?.resume(returning:success)
        if let placement {preload(placement)}
        notify()
    }
}
