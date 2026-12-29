# Roadmap

Sydia 0.1 is a complete browsing, search, planning and simulation experience
over real APT repositories. The items below close the gap between “modern Cydia
client” and “drop-in daily-driver package manager on jailbroken devices”.

## 0.2 — Trust and correctness

- **OpenPGP signature verification.** Verify clearsigned `InRelease` and
  detached `Release.gpg` against repository keys (pinned `signed-by` keys and a
  trust-on-first-use key store with explicit user approval). Until then Sydia
  verifies `Release` checksums only, over HTTPS.
- **Seed system packages in simulation.** Real repositories depend on virtual
  packages present on a jailbroken device (`firmware`, `mobilesubstrate`,
  `cydia`…). The simulation backend should be able to import a baseline of
  installed hardware/system packages so plans for real tweaks resolve on stock
  iOS too.
- **More tests around real repository quirks** (epoch edge cases, unusual
  `Provides` forms, folded `Depends`, missing `Release` files).

## 0.3 — Real installation on jailbroken devices

- A privileged installation helper (or integration with the platform's package
  manager) so `dpkg`/`apt` operations succeed on rootless (Dopamine/Procursus)
  and legacy rootful setups.
- Download manager with resumable downloads, progress reporting per package,
  retry/backoff and space checks before confirming.
- Conffile and maintainer-script output surfaced after a transaction.

## 0.4 — Parity and polish

- Sileo JSON depictions (`SileoDepiction`) rendered natively alongside web
  depictions; screenshots gallery in package detail.
- Section icons and richer browsing (top packages, recent additions per repo).
- “Upgrade All” and batch queue actions.
- Optional bzip2/zstd index support via system or small vendored decoders.
- iPad-optimised layout (`NavigationSplitView`), Dynamic Type audit, VoiceOver
  labels and localization.
- XCUITest coverage for deep-link driven flows and queue confirmation.

## Payments, push and developer freedom

Shipped in Sydia 0.3 / sydia-server 0.4 / sydia-sdk 0.2:

- **Server**: paid packages with server-side prices, anti-theft delivery (paid
  archives removed from public indexes/pool, entitlement-gated downloads),
  anonymous accounts with single-use recovery keys, account-bound device
  limits/revocation (`X-Sydia-Device-Token`), Stripe Checkout adapter with
  signed webhooks (or generic HMAC payment webhooks), Ed25519-signed receipts,
  an in-house long-poll push service and plugin webhooks/push API.
- **SDK**: Objective-C core verified to build for iOS 12 (and macOS tests) plus
  a Swift overlay with offline receipt verification, account/device/recovery
  APIs, checkout URLs and push polling.
- **App**: Store tab, Buy (Stripe Checkout / simulated dev payments), Restore
  Purchases, offline receipt verification, licensed download + checksum check +
  install, Store Account sheet (recovery key + bound devices) and in-house push
  notifications while open.

Still open:

- **Legacy iOS 12+ app**: shipped as the `SydiaLegacy` UIKit target (iOS 12.0
  minimum; the lowest deployment target Xcode 26 accepts). It shares `SydiaCore`
  (now iOS 12+) and `sydia-sdk` and covers sources, packages, queue/install,
  store purchase/download/install, account recovery/devices and push. The
  modern SwiftUI app remains iOS 18+.
- **Legacy polish**: the legacy client verifies receipts online only (offline
  Ed25519 needs CryptoKit/iOS 13); 32-bit iOS 10 devices cannot be targeted by
  the current Xcode toolchain; legacy screens are English-only and do not yet
  have automated UI tests.
- **Background push on stock iOS**: the in-house push client long-polls while
  Sydia is open. Reliable delivery while suspended/terminated needs either a
  jailbroken background daemon or an iOS background execution strategy; APNs is
  intentionally not used.
- **Payment provider on the official instance**: the server supports Stripe
  Checkout, but `repo.sydia.dev` has no Stripe keys configured yet, so no live
  paid products exist. The app disables Buy with an explanation until the
  operator configures Stripe (or another adapter).
- **Refunds/disputes automation** and tax handling (merchant-side operations in
  Stripe; server-side revocation webhooks are future work).
- **Legacy app accessibility/localization** and XCUITest coverage.

## Longer term
## Longer term

- Repository health dashboard (last refresh, response time, index age).
- Package reviews/purchases integrations only where they can be done without
  embedding untrusted web content.
- Public, versioned `SydiaCore` API documentation (DocC) and semantic release
  automation.
