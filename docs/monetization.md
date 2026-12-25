# Sand Tide monetization

## Product strategy

The core retention loop is choosing elephants, clearing the sand, and unlocking the next level. Keep the opening levels focused on play and teach the staging and preview mechanics before presenting monetization. Players can retry any level for free, and skilled play continues without purchases. Use coins for optional recovery when a player wants to preserve progress.

Initial test economy:

| Item | Amount |
| --- | ---: |
| Starting balance, once per local player | 150 coins |
| First clear of a regular level | 20 coins |
| First clear of a hard level | 40 coins |
| First clear of a chapter finale | 75 coins |
| Daily gift, days 1–7 | 15, 20, 25, 30, 35, 40, 75 coins |
| Rescue after an overflow | 75 coins |
| Optional rewarded shop view | 25 coins |
| Optional first-clear reward bonus | Same value as the first-clear reward |

A rescue provides temporary relief in the existing run, a meaningful alternative to starting over. A finale or four regular first clears fund one rescue. A full chapter pays 255–295 coins. Missing a day restarts the gift week. Replays do not mint more first-clear or bonus rewards. Currency has no expiry. Adjust the earn and spend rates using playtesting and difficulty data.

### Difficulty cadence

Each ten-level chapter has relief levels (1 and 6), hard levels (5 and 8, from the third chapter) and a finale (10). Hard boards earn more, use more elephants and are labelled before play. **Current limitation:** since only unlocked elephants can be tapped, random tapping wins all 250 levels, so there is no real rescue demand yet. The targets below need a new difficulty mechanic. Rescue demand should come from choices on those boards, never from an unwinnable deal: the campaign test clears all 250 levels at every adaptive setting without spending, turning the wheel or using hidden information. Keep that test passing before tuning revenue.

Compare first-attempt win rate by `level_tier` after launch. Starting targets, to be replaced by real data: relief 90%, normal 65–80%, hard and finale 35–50%.

## In-app purchase shop

App Store Connect record: [Sand Tide: Elephant Puzzle](https://appstoreconnect.apple.com/apps/6850027673/distribution/iaps), app ID `6850027673`, bundle ID `com.muratmenevse.sandtide.native`. As of December 20, 2026, all three consumable products have been created with the US prices below, English display metadata, and availability in the 175 existing storefronts. The app and products remain unpublished and are preparing for submission. The review screenshots and end-to-end sandbox purchase still need to be completed.

Use one currency with three transparent consumable packs. Initial US price hypotheses, subject to storefront testing:

| App Store Connect product identifier | Coins | Proposed US launch price |
| --- | ---: | ---: |
| `com.muratmenevse.sandtide.native.coins.500` | 500 | $1.99 |
| `com.muratmenevse.sandtide.native.coins.1600` | 1,600 | $4.99 |
| `com.muratmenevse.sandtide.native.coins.3600` | 3,600 | $9.99 |

The build uses StoreKit 2 product lookup and displays the actual localized price. It grants coins only after the App Store verifies a transaction. The prototype records the balance and the transaction ID together before finishing the transaction, so redelivery does not double-credit it. Apple documents the [purchase result lifecycle](https://developer.apple.com/documentation/storekit/product/purchaseresult) and [transaction updates](https://developer.apple.com/documentation/storekit/transaction/updates). Configure these IDs as consumables in App Store Connect before charging money. Sandbox validation and an end-to-end refund test are launch prerequisites.

The current local ledger persists through app restarts and updates. Before enabling production purchases, connect a durable account-backed transaction and currency ledger, support App Store refund notifications and cross-device reconciliation, and verify purchases server-side. This keeps purchased balances portable and recoverable without double-spend risk. Follow Apple's [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) for in-game currency and purchases.

Possible future purchases include direct-purchase elephant cosmetics or an ad-free unlock if voluntary rewarded ads alone are insufficient. Cosmetics should preserve gameplay readability and keep the color-matching mechanic accessible. Defer subscriptions, loot boxes and paid level unlocks until there is proven demand.

## Advertising

Start with opt-in rewarded ads only. The placements have a clear exchange of value.

| Placement | Reward | Frequency guardrail |
| --- | --- | --- |
| Overflow screen | One rescue when a player explicitly chooses the ad | At most 3 completed ads per UTC day, only one rescue per eligible run |
| First-clear results | Double that level's first-clear coins | At most 3 completed ads per UTC day, once per level |
| Coin shop | 25 coins | At most 4 completed ads per UTC day |

Keep the retry/continue choice available. Cancelled or unavailable ads grant no reward. The service checks readiness, prevents concurrent ads, and applies the per-placement limits after an earned-reward callback.

The iOS build now integrates Google Mobile Ads through Swift Package Manager with Google's User Messaging Platform for consent. It uses Google's sample app and rewarded-ad IDs in test mode. Sand Tide's own AdMob identifiers must be configured before enabling live ads.

In the [AdMob dashboard](https://admob.google.com/), add Sand Tide: Elephant Puzzle as an iOS app that has not yet been published. Create these three rewarded ad units:

| Ad unit name | Dashboard reward |
| --- | --- |
| Sand Tide - Rescue | 1 rescue |
| Sand Tide - Win Bonus | 1 win bonus |
| Sand Tide - Coin Shop | 25 coins |

Copy the AdMob App ID and the three ad unit IDs into `Native/AdMobInfo.plist`. Leave `SandTideAdMode` set to `test` through device testing. The game grants the appropriate level-specific bonus after the earned-reward callback. Configure consent messages, link the published App Store listing, complete app-ads.txt verification where required, configure age-appropriate advertising and verify privacy disclosures before switching to live mode. See [AdMob iOS setup](https://developers.google.com/admob/ios/quick-start) and [rewarded ads](https://developers.google.com/admob/ios/rewarded).

Avoid ads while the conveyor runs, timed effects finish, an elephant is being chosen, or immediately on app launch. Persistent banners would compete with the next-wave preview and staging layout. If rewarded ads plus purchases are not sustainable, test an interstitial only after a completed level at a natural break and after onboarding. Test a starting cap of one per four completed levels with at least five minutes between appearances and opt-out through an ad-free purchase. Keep this a separate experiment from gameplay changes. Apple details expected ad behavior in [App Review Guidelines § 2.5.18](https://developer.apple.com/app-store/review/guidelines/).

## Testing and LTV measurement

Instrument progression and economy before enabling live revenue. Track level start, retry, overflow, preview-related actions, clear, rescue option shown and chosen, wallet debit/credit, store open, product selection and verified purchase, ad request/show/earned, and ad unavailable. Include level, chapter, attempt number, and difficulty, avoiding personal data in event payloads. Avoid storing unneeded device identifiers.

Compare cohorts across D1/D7/D30 retention, clears per session, progression and retry funnel, offer completion, payer conversion, coin inflation and average revenue per daily active user. Calculate lifetime value from observed retention and net purchase plus ad revenue after platform and network costs. Compare that to campaign acquisition cost. Treat the starting prices, caps and reward values as hypotheses. Maintain a no-monetization control group and avoid adding more revenue prompts if retention materially declines.
