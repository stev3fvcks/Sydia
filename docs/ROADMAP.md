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

## Longer term

- Repository health dashboard (last refresh, response time, index age).
- Package reviews/purchases integrations only where they can be done without
  embedding untrusted web content.
- Public, versioned `SydiaCore` API documentation (DocC) and semantic release
  automation.
