# Sand Tide analytics

Firebase Analytics (GA4) is the first analytics provider, with the Analytics Core SDK to avoid IDFA collection. When configured with the app's GoogleService-Info.plist, the game offers an optional analytics choice before the first gameplay interaction, and a switch in Settings. Analytics and ad-personalization consent are distinct. No game events are sent until analytics is allowed. The current build uses AdMob test units. No personally supplied identity or payment credentials are attached to analytics events.

## Dashboards

| Product question | Events and measurements |
| --- | --- |
| Are new players returning? | Firebase's first_open, session_start, and daily cohorts at days 1, 7, and 30 |
| Where does the onboarding lose players? | level_start and level_end, segmented by level; outcome, duration, remaining sand |
| Which levels are too difficult? | level_overflow per start, completion rate, attempt number, peak staging, remaining sand, difficulty |
| Do rescues improve completion? | level_rescue, level_end, source (coins or rewarded ad) |
| Is the coin economy balanced? | earn_virtual_currency and spend_virtual_currency, source, coin balance |
| Does the shop convert? | coin_shop_view, coin_pack_select, coin_pack_result, verified coin_pack_delivered |
| Which ads are useful? | rewarded_ad_start, rewarded_ad_result, placement, completion and test-ad flag |
| What is player LTV? | Verified production in-app purchase revenue and AdMob impression revenue after linking the apps in the Google dashboard |

## Event definitions

Level attempts begin at the player's first gameplay interaction. Overflow is logged immediately; a rescue continues the same attempt. The final outcome is logged once when a level is won, a non-rescuable failure occurs, or the player chooses another run. Background/exit is logged separately because players may resume an unfinished run. The attempt includes only aggregate counts and measures rather than an event per sand grain or frame.

The store logs purchase intent and the StoreKit result, then a separate verified delivery event only when the persistent wallet credits a new transaction. Sandbox deliveries are marked as test purchases; only verified production transactions are submitted via Firebase's StoreKit 2 revenue API. AdMob revenue is measured automatically once the AdMob app and Firebase project are linked, avoiding duplicate manual impressions. Test-ad completion events carry a test flag.

## Setup and validation

1. Create or select a Firebase project with Google Analytics enabled. Register the iOS app bundle identifier com.muratmenevse.sandtide.native and download the actual GoogleService-Info.plist into Native/Game locally. The file is ignored by Git and must be supplied separately for each developer or build environment.
2. Link the AdMob app to the same Firebase project. Verify analytics and attribution settings, consent and privacy disclosures before live release.
3. Install a test build and enable analytics in the optional consent panel or Settings. Launch with the Firebase debug argument -FIRDebugEnabled and watch GA4 DebugView while playing, purchasing a sandbox coin pack, and watching a test ad.
4. Register custom event dimensions in GA4 including level_number, level_tier, attempt_number, difficulty, outcome, placement, source, completed and test_ad. Register numeric custom metrics for duration_seconds, sand_remaining_pct, elephants_sent, staging_replays, peak_staging, overflows, rescues and coin_amount. Keep test traffic out of production reporting.
5. Build funnels for onboarding and purchase conversion, and a level-difficulty dashboard grouped by level and difficulty. Review retention and revenue cohorts before spending on acquisition.

Firebase references: [Apple SDK setup](https://firebase.google.com/docs/ios/setup), [consent and collection controls](https://firebase.google.com/docs/analytics/ios/configure-data-collection), [StoreKit purchase measurement](https://firebase.google.com/docs/analytics/ios/measure-in-app-purchases), [AdMob revenue](https://firebase.google.com/docs/analytics/measure-ad-revenue).
