# Sand Tide

Open **Sand Tide.html** in a browser. Tap a delivery bottle to send it directly to one of five slots on the rotating vacuum belt. Each bottle shows its remaining suction count. When that count reaches zero, it disappears after its last grains land. Each sector receives two matching bottles in the built-in levels. Staging holds five bottles that could not find matching sand during one lap. Tap one to send it back to the belt. If a bottle returns while staging is full, the level ends. A bottle with no available matching color returns after one lap. The belt is thinner and its bottles point inward toward the wheel.

Drag a bottle to choose a free belt slot. Keys 1–3 send deliveries and Q, W, E, R, T send staged bottles. The outer ring must clear before inner sand opens. Settings includes a level picker and a temporary layout editor. There is no timer.

## Design choices

Suction lasts 50 grains per bottle by default. A spent bottle disappears, and the next bottle of that color can finish the sector. Bottles that return to staging still have their full suction count. The delivery sequence and ring colors come from [src/levels.ts](src/levels.ts), and the quota, belt speed and feel values are in [src/feel/tuning.ts](src/feel/tuning.ts). The level editor verifies color counts. Built in levels were authored for the five slot staging and belt limits.

## Game Feel

The UI and Art Engineer owns Game Feel across sand simulation, impacts, motion, sound and haptics. Treat regressions in those systems as gameplay issues during milestone review.

Open Settings → Game Feel · Debug. Changing a value and leaving the field applies it during play. Reset tuning restores defaults. Reload resets temporary adjustments. Sound and haptics preferences persist separately.

Edit [the tuning file](src/feel/tuning.ts) for defaults. A future remote config client can call configure with a partial numeric object or dispatch a sand-config event. Unknown keys and nonfinite values are ignored. No server is required.

```js
window.dispatchEvent(new CustomEvent('sand-config', {detail:{shake:1.5, freeze:0.07}}))
```

## Milestone review

QA records a short pour, completion and win sequence after each milestone. The Chief of Staff shares the recording and its matching tuning snapshot with the reviewer and tracks requests by effect name and direction.

| Milestone | Capture | Values |
|---|---|---|
| 1 • Playable loop, silent | [Watch](qa/milestone1.mp4) | [Snapshot](qa/milestone1.json) |
| 2 • Sound and haptic integration | [Watch](qa/milestone2.mp4) | [Snapshot](qa/milestone2.json) |
| 3 • Untimed vacuum pipe | [Watch](qa/pipe.mp4) | [Snapshot](qa/pipe.json) |
| 4 • Circular conveyor | [Watch](qa/orbit.mp4) | [Snapshot](qa/orbit.json) |

The clips use the game canvas in Chrome at 30 fps with scripted rotation. The second includes the game audio graph rendered offline. Compare the opening stream, the first pop around 2.5 seconds and the final pop and card around 9–10 seconds. Haptics require hands-on review. On iPhone use the native build. The browser path skips unsupported vibration. Native impacts use platform styles, while the millisecond pattern controls apply to browser vibration.

## Development

Use Node 24 and npm ci. Run npm run dev for Vite, npm run build for the standalone HTML and dist, and npx cap sync ios before building ios/App/App.xcodeproj. Use npm test with Chrome installed. To capture a new review with FFmpeg installed, run node qa/check.mjs review3. Choose a fresh name to preserve previous recordings.

Tests exercise all six winning routes, jam and recovery, locked rings, touch and drag, custom layout validation, sound and haptics. Check physical feedback on a device.

Vacuum collects only actual matching grains within 25 game units of the wall beside the nozzle, in a 24-unit wall depth. Turn the wheel to bring sand within reach. The default flow is 42 units per second, with a 0.58 second grain flight and 2.4 suction pulses per second. All are adjustable in the feel panel.

Bottles queue at the mint IN gate on the lower right and board a passing slot. Unfinished bottles make a full circuit and return through the amber OUT gate on the lower left. Belt speed is 20 degrees per second. Vacuum pulses run at 1.44 cycles per second, flow is 25.2 units per second, and grain flights last 0.966667 seconds. These settings reduce the prior vacuum animation speed by 40 percent. Empty bottles still disappear where their count reaches zero.

The IN and OUT junctions are curved extensions of the circular conveyor rails. Direction markers travel along each short channel. Bottles and sand are identified by color alone. Belt speed is 23 degrees per second.

Selected bottles now hop directly onto an open belt slot in 0.38 seconds. There is no IN wait or entry channel. Unfinished bottles leave at the next OUT pass and follow the exact drawn channel into staging, with a gradual change in orientation.

Bottles now land downstream of the stationary OUT flag. Rapidly selected bottles spread downstream to leave space between them. The animated exit branch has been removed. Returns move directly from the OUT flag to staging in 0.7 seconds.

Vacuum pickup now reaches 52 game units around the nearby wall point and 48 units into the pile. A bottle can collect from any matching active-ring sector in that area, and keeps collecting until its capacity is exhausted. Sparse final groups are supported.

The fixed radial pickup limit is removed. Facing a matching active section makes its full pile reachable, including grains near the inner edge. Matching still depends on the bottle facing the section, so opposite-side and locked-ring sand cannot be collected. Capacity is accounted by actual grain mass, with sub-grain rounding eliminated at the end of a section.

OUT now uses an opaque conveyor cover with a dark rubber curtain opening. It is drawn over moving belt sections and bottles, masking them as they leave. The belt continues underneath. Empty-slot plus markers have been removed.

The exit now has two narrow fabric edges and a feathered shadow across the belt. Returning bottles fade over 0.9 seconds as they reach OUT, then fade into staging. The metal cover is removed.

Returned bottles now occupy five circular holding docks clustered below the curtain. Empty rings and color-filled occupied rings show storage use without a numeric staging counter. Delivery batch numbering is removed.

The original five-place staging row is restored. Five reusable shallow oval trays now limit belt capacity. Available trays are stacked beside OUT. A tray travels with each boarded bottle and returns to the stack when the bottle is spent or moves to staging. The 0.65-second empty-tray return must finish before reuse.

## First 100 levels

Levels 1–5 use pink and blue. Levels 6–25 add gold. Levels 26–100 add mint green, so the entire opening set uses at most four colors. Two rings begin at level 6 and three rings begin at level 41. Violet and orange remain available only for custom puzzles.

Delivery batches contain one to three bottles. Every active-ring sector receives two matching 50-capacity bottles before the next layer’s delivery sequence starts. Generation is deterministic, so retries use the same colors and deliveries. QA checks a winning route for all 100 levels and runs real grain simulations at levels 1, 5, 6, 25, 26 and 100.

Every wheel now owns a persistent grain grid. Locked inner grains respond to gravity and rotation without being vacuumed. Unlocking activates that same grid. The belt is 18 game units wide, and bottles ride at a 0.72 scale. Tray surfaces use a solid blue-grey fill.

The expanded layout uses a 135-unit sand span, a 160-unit wheel radius and a 190-unit belt radius. Sand sections are about 21 percent larger than the preceding layout. Riding bottles use scale 0.8, stored bottles 0.85 and delivery bottles 1.08. The sand stream source is scaled with the enlarged pile, keeping grains connected to their visible origin.

### Local security checks

Keep the Firebase plist in `Native/Game/GoogleService-Info.plist` and out of Git. Run `install -m 755 qa/pre-push .git/hooks/pre-push` in a fresh clone with no existing push hook. If you use a custom hooks directory or an existing hook, integrate the check there. It checks outgoing commits for common key formats and private filenames without printing values. Review staged changes as well.

Run the wallet regression tests from the repository root on macOS with `swiftc Native/Game/CoinLedger.swift Native/Tests/Wallet/main.swift -o /tmp/sand-wallet-test && /tmp/sand-wallet-test`.

## Native campaign: 250 levels

[Campaign.swift](Native/Game/Campaign.swift) builds 25 chapters of ten deterministic levels. Only elephants whose color has open sand can be tapped. Elephants arrive in shifts of up to three: a tapped spot stays empty until the whole shift is sent, then each column supplies its first unlocked elephant. Locked ones wait in Up Next, so a shift can be two or one. Generated boards start with several colors open. Supply always equals sand. Elephant capacity shrinks in later chapters.

The iOS game has four belt trays and four return spaces (`Level.plates` and `Level.spaces`); a fifth returning elephant ends the run, and a rescue adds one space. Three powers, defined in [Powers.swift](Native/Game/Powers.swift), last for one level each: +1 tray (40 coins, from level 12), +1 space (60, from level 16) and a giant that clears an awake elephant's whole share of open sand (90, from level 20). The first use of each is free. Players have five hearts: starting a level from level 6 on takes one, a win gives it back, and one regrows every 30 minutes; a refill costs 90 coins. From level 21, some inner-layer elephants also arrive before their wall opens. They sleep until their wall opens, wait in the return area once sent, and wake with a hop when their sand opens, so the order and timing of sends matter. [Tuned.swift](Native/Game/Tuned.swift) holds their number and spacing for each level, chosen by playing it.

Run the campaign check for each adaptive setting (-1, 0, 1) after any change to levels, suction or `Level.json`. An optional second argument simulates that many careless players per level to show the difficulty curve.

```bash
swiftc -O Native/Game/{Level,SandArt,Campaign,Tuned}.swift Native/Tests/Campaign/main.swift -o /tmp/sand-campaign && /tmp/sand-campaign 0
```

To try late levels on a device, build with the test-only `LEVEL_JUMP` condition. It adds **Settings → Jump to level (test)**, does not record progress or rewards for levels ahead of yours, and is not set in the project, so normal builds never contain it.

```bash
xcodebuild -project Native/SandTide.xcodeproj -scheme SandTide -configuration Release -destination 'generic/platform=iOS' 'SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) LEVEL_JUMP' build
```
