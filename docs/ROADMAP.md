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

## Payments, push and developer freedom (server + SDK ready, app wiring next)

`sydia-server` 0.3 and [sydia-sdk](https://github.com/stev3fvcks/sydia-sdk) 0.1 already ship the store and push
backend: paid packages with server-side prices, anti-theft delivery (paid
archives removed from public indexes/pool, entitlement-gated downloads),
HMAC-signed payment webhooks, Ed25519-signed receipts, an in-house long-poll
push service, plugin webhooks and a plugin push API. The SDK covers account
creation, catalog, orders, restore, licensed downloads, receipt verification
and push polling in Objective-C (iOS 12+) and Swift.

Next in the app:

- **Store UI in Sydia**: show price badges on paid packages, purchase and
  restore flows through `sydia-sdk`, owned state in package detail and the
  installer downloading paid archives with the account token.
- **Push client in Sydia**: register the device via `SydiaPushClient`, poll in
  the background and present local notifications for subscribed topics.
- **Account management**: view owned packages, link/backup the account token,
  and optional server-side device limits / revocation for anti-sharing.
- **Legacy iOS port**: the SDK core already targets old iOS; the Sydia app
  currently requires iOS 18. A compatibility build (UIKit/ObjC shell for old
  iOS, or lowering the SwiftUI target) is planned so rooted legacy devices get
  the same store and push features.

## Longer term

- Repository health dashboard (last refresh, response time, index age).
- Package reviews/purchases integrations only where they can be done without
  embedding untrusted web content.
- Public, versioned `SydiaCore` API documentation (DocC) and semantic release
  automation.
