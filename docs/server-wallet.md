# Sand Tide paid coin wallet

The server integration is disabled when the Boolean Info.plist key `SandTideServerWallet` is absent or false. This branch does not deploy Firebase services. Local mode continues to handle purchases locally. Do not ship that mode for real-money sales.

## Money and identity

- Firebase Auth creates an anonymous identity when server mode starts. Anonymous credentials can be lost. Before selling coins, link players to recoverable accounts, handle account changes and deletion, and keep anonymous account auto-cleanup off.
- Firestore stores purchased coins by environment and player. The server generates a UUID for StoreKit's app account token. The Apple library verifies signed transactions with online checks against Apple's public G3 root. No App Store Connect signing key is needed for this verification.
- The server checks product, environment, bundle, quantity, revocation and account ownership. It records each transaction ID once across all players in that environment. The app acknowledges StoreKit after server success. Interrupted deliveries are retried at startup.
- Starter, gameplay, ad rewards and pre-existing balances stay local. Local balances are never imported into Firestore. Resolve outstanding legacy purchases before switching modes. Old transactions without an account token cannot be automatically assigned.
- A rescue spends 75 local coins if available. Otherwise it uses up to 75 purchased coins and covers any shortfall locally. The app saves the request ID before debiting. An interrupted debit can be retried with that ID and recovered as local rescue credit. Paid coins require connectivity. The server cannot prevent cheating on local rewards or gameplay.
- Verification checks revocation at delivery. Later refunds need a separate App Store Server Notifications V2 flow and a policy for spent coins. No refund webhook is deployed.

## Local checks

Run `npm ci --prefix functions --ignore-scripts` and `npm test --prefix functions` with Node 24. Tests use an in-memory transaction double and signed-payload fixtures represented by a mock verifier. The invalid signature test invokes Apple's verifier. Run the Swift ledger checks in the root README as well.

## Sandbox rollout

1. Select an isolated sandbox Firebase project explicitly. Cloud Functions deployment requires a billing account and Blaze. Review budget alerts, quotas and container retention before deployment. The function instance limit does not cap spending.
2. Register the iOS bundle, configure Firebase Auth anonymous sign-in and App Check with DeviceCheck, and create the default Firestore database. Keep all signing credentials outside this repository. Install the matching project plist locally.
3. Review Firestore rules first. The included file denies all client reads and writes database-wide. Merge with any existing rules instead of overwriting them. No overlapping rule may allow access to `coinStores`.
4. Set `APPLE_ENVIRONMENT=Sandbox` in the ignored project-specific functions environment file. Deploy only the reviewed rules and `coinWallet` using the Firebase CLI with an explicit project ID. The callable uses us-central1.
5. Set `SandTideServerWallet` to Boolean true in the sandbox build's Info.plist. Test on a physical device using Apple sandbox purchases and DeviceCheck. Local Xcode StoreKit signatures are not accepted.
6. Verify App Check and unsigned requests fail, simultaneous duplicate deliveries create one credit, an interrupted rescue debits once, and a player cannot read another wallet. Test network outages, reinstall recovery and sandbox isolation. Check the privacy disclosure for account identifiers and purchase records.
7. Use a separate production deployment with `APPLE_ENVIRONMENT=Production` and the production Firebase configuration. Plan sandbox routing for App Review before shipping. Keep test traffic separate from real balances. Do not switch an existing paid installation back to local mode.

Public trust anchor from [Apple PKI](https://www.apple.com/certificateauthority/AppleRootCA-G3.cer). The DER file's SHA-256 fingerprint is `63343ABFB89A6A03EBB57E9B3F5FA7BE7C4F5C756F3017B3A8C488C3653E9179`.
