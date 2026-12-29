# Changelog

All notable changes to Sydia are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and this project
adheres to [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- **SydiaLegacy app target (iOS 12.0 minimum, UIKit)**:
  - New `SydiaLegacy` scheme/app (`dev.sydia.app.legacy`, "Sydia Legacy") written
    in programmatic UIKit with no SwiftUI, Observation or stev3ui dependency.
  - Sources (official Sydia + Chariz/Havoc/ElleKit/Procursus defaults, add via
    URL or APT line, enable/disable, delete, pull-to-refresh, cache size),
    package browser with search and Changes feed, detailed package pages,
    dependency/conflict-queued transactions with simulated or `dpkg` backend,
    Store (paid catalog, Buy via Stripe Checkout/SFSafariViewController or
    simulated payments, Restore Purchases, licensed download + SHA-256 check +
    install), Store Account (account ID, reveal/copy recovery key, recover
    account, bound devices + revoke), and Settings including in-house push
    notifications (topic `dev.sydia.welcome`, long-poll while active, local
    notifications). `sydia://source?...` links add repositories.
  - Legacy verification: built for generic iOS Simulator and generic iOS device
    with `LC_BUILD_VERSION minos 12.0`; live-tested against a local 0.4 store
    (account → device → order → simulated pay → entitlement → download → install).
    Unsigned `CODE_SIGNING_ALLOWED=NO` builds are compile/CI checks only; signed
    builds get normal Keychain access.
- **`SydiaCore` lowered to iOS 12+**:
  - Removed Swift concurrency and CryptoKit from the required API surface.
    `HTTPClient` is callback based with a synchronous `getSync` bridge and an
    iOS 13+ async extension; `RepositoryClient` gains `refreshSync` plus sync
    cache helpers and CommonCrypto SHA-256/SHA-1/MD5 verification (CryptoKit
    needs iOS 13); `SourceIndexCache` is a lock-protected class instead of an
    actor; `PackageInstaller` requirements are callback based with iOS 13+
    async wrappers preserving event order; `SystemInstaller` adds
    `executeSync`/`installLocalArchiveSync`. Modern API/tests are unchanged.
  - `SydiaCore` now builds for generic iOS device with deployment target 12.0;
    109 core tests still pass on macOS.
- CI gains a `Legacy iOS 12 build` job (Simulator + device builds and `minos 12.0`
  check). Legacy screenshots `docs/screenshots/09-legacy-sources.png` and
  `10-legacy-store.png`.
- **Host-installed legacy payload for iPhone 5s/rootful iOS 12**:
  `scripts/package-legacy-deb.py` packages a built `SydiaLegacy.app` as a
  reproducible rootful `iphoneos-arm` deb (`/Applications/SydiaLegacy.app`,
  `Depends: firmware (>= 12.0)`, postinst runs `/usr/bin/uicache -a`), or
  `--rootless` for Procursus `/var/jb` (`iphoneos-arm64`). Verified payload:
  `dev.sydia.app.legacy_0.1.0_iphoneos-arm.deb` 12,787,200 bytes (sha256
  `305d0262b10a55970b29ac606181455282a65b8f193b94fa05daa1a6bb32f551`).
  Handoff posted to the fvcki0S board (T40); the host checkm8 A7 chain itself
  lives in fvcki0S and is still pending there.

### Changed

- `Sydia.xcodeproj` project generated with the new `SydiaLegacy` target; legacy
  Info.plist, launch storyboard and app icon assets added.
- Modern `Sydia` target remains iOS 18+ SwiftUI/stev3ui; legacy is a separate
  target sharing `SydiaCore`, `sydia-sdk` and `sydia-server`.

## [0.3.0] - 2026-12-29

### Added

- **Store tab (paid packages & in-app purchases)** built on
  [sydia-sdk](https://github.com/stev3fvcks/sydia-sdk) 0.2: paid catalog from
  every enabled Sydia storefront (`GET /store/v1/products`), price badges and
  product metadata; product detail with server-priced **Buy** through Stripe
  Checkout (`checkout_url` in an in-app Safari sheet + payment status polling),
  development simulated payments, **Restore Purchases**, **Store Account**
  sheet (anonymous account ID, reveal/copy single-use recovery key, bound
  devices with revocation, recover account with a recovery key). Purchases
  are stored in the Keychain (account token, recovery key, device token).
- **Offline receipt verification**: each owned product shows whether its
  Ed25519 receipt verifies with the store's `receipt_public_key` and matches
  its entitlement.
- **Licensed downloads & installs**: owned packages download through the
  entitlement/device-gated endpoint, are verified against the catalog size and
  SHA-256, then installed through the active installer (`SimulatedInstaller` on
  stock iOS/Simulator; `SystemInstaller` adds `dpkg --install` for local
  archives on jailbroken devices). `PackageInstaller` gained
  `installLocalArchive(_:archiveURL:installed:progress:)`.
- **In-house push notifications** (no APNs): Settings → Notifications
  subscribes the device to `repo.sydia.dev` topic `dev.sydia.welcome`,
  registers/updates/unregisters through `SydiaPushClient`, long-polls
  `GET /store/v1/push/messages` while Sydia is open and presents local
  notifications (foreground banners via `UNUserNotificationCenter`). The push
  token is kept in the Keychain; the last seen sequence number is persisted.
- **Store account in Settings** (owned count, accounts, recovery key sheet).
- Default sources now include the official Sydia repository
  (`https://repo.sydia.dev/`, suite `stable`, component `main`).
- `sydia://store[?product=<package>]` deep links and `sydia://tab/store`;
  `sydia://tab/changes` now opens the Changes sheet. Changes moved from a tab
  to a sheet launched from the Sources header so Store, Sources, Installed,
  Search and Queue all stay visible in the tab bar.
- Debug-only `-sydia-debug-buy <package>` QA hook (not in release builds).
- Store screenshots in `docs/screenshots/07-store.png` and
  `08-store-product.png` (local test store with simulated payments).

### Changed

- App version 0.3.0 (build 3); project.yml depends on sibling `sydia-sdk`
  (`../sydia-sdk`). CI checks out `stev3ui` and `sydia-sdk`.
- Queue tab badge / ordering unchanged; Changes sheet keeps Clear/Done actions.

### Ecosystem

- Documented the paid-package store, in-house push service and
  [sydia-sdk](https://github.com/stev3fvcks/sydia-sdk) (Objective-C + Swift
  in-app purchase / push client). Legacy-iOS app port status remains tracked in
  `docs/ROADMAP.md` (the SDK core builds for iOS 12; the Sydia app target is
  still iOS 18+).

- `sydia://source?url=…&suite=…&components=…&label=…` deep links (aliases
  `add-source`, `repo`): Sydia opens a **Confirm Source** sheet showing the
  parsed repository and only adds/refreshes it after an explicit tap. URLs must
  be HTTPS (loopback HTTP only) and suite/component identifiers are validated.
  `sydia://package` and `sydia://queue` links are emitted by the repository
  website (`repo.sydia.dev`) and landing page (`sydia.dev`).
- Deep-link documentation, including the `sydia://source` row and the official
  signed repository at `https://repo.sydia.dev/` (no `/main/` path segment).

### Changed

- Official repository moved to the host root: `https://repo.sydia.dev/`
  (keyring at `/sydia-archive-keyring.gpg`), GPG-signed; screenshots refreshed
  with the root source.

## [0.2.0] - 2026-12-29

### Changed

- **Overhauled UI on [stev3ui](https://github.com/stev3fvcks/stev3ui) 0.1.0**: forced dark
  appearance, ink background with a subtle accent haze, flat hairline panels, monospaced
  micro labels, rounded display type, a brand-gradient primary action and a new open-box
  app icon echoing Cydia's package box in the indigo → violet brand palette.
- Rewrote every screen (Sources, Changes, Installed, Search, Browse, Package detail, Queue,
  Settings, Add Source) as custom card/panel layouts instead of default grouped lists.
- Queue now shows stat tiles (install / remove / download), issue panels and a live
  progress ring while a transaction runs.
- Repository detail screens gained explicit Refresh / Enable / Remove actions.
- Bundle identifier is now `dev.sydia.app` under the `dev.sydia` prefix; the project's
  bundle id prefix is `dev.sydia`.
- App target depends on the shared `stev3ui` Swift package (sibling checkout) and the
  project version is 0.2.0 (build 2).

### Added

- `Brand` imageset + regenerated `scripts/make-icon.py` (open package box in brand colors).
- `sydia://` deep links documented in the README; debug-only `-sydia-deeplink` launch
  argument for screenshot automation.

## [0.1.0] - 2026-12-29

### Added

- SwiftUI app for iOS 18+ with Sources, Changes, Installed, Search and Queue tabs.
- `SydiaCore` package (zero third-party dependencies):
  - deb822 control stanza parser with folded-field handling.
  - dpkg-compatible `DebianVersion` comparison and hashing.
  - Dependency parser and resolver support (`Depends`, `Pre-Depends`,
    `Provides`, `Conflicts`, `Breaks`, `Replaces`, `Essential`, versioned
    virtual provides, alternative dependencies).
  - APT source parsing for one-line `sources.list` entries and deb822
    `.sources` documents.
  - `Release` / clearsigned `InRelease` parsing with checksum tables.
  - `Packages` index parsing and repository client for flat and dists
    repositories (gzip, xz and plain indexes, SHA-256/SHA-1/MD5 verification,
    ETag-aware disk cache).
  - Pure `TransactionPlanner` producing ordered, validated plans with conflict,
    essential-package and reverse-dependency reporting.
  - `SimulatedInstaller` backend and experimental `SystemInstaller` (`dpkg`)
    backend.
  - 108 unit tests plus the `sydia-probe` developer CLI.
- Built-in sources: Chariz, Havoc, ElleKit and Procursus.
- Changes feed computed by diffing repository snapshots across refreshes.
- Deep links (`sydia://tab/…`, `sydia://search?q=…`, `sydia://package?name=…`,
  `sydia://queue?install=…&remove=…`).
- Simulated package installs on stock iOS and the iOS Simulator.

[Unreleased]: https://github.com/stev3fvcks/Sydia/compare/v0.2.0...HEAD
[0.2.0]: https://github.com/stev3fvcks/Sydia/releases/tag/v0.2.0
[0.1.0]: https://github.com/stev3fvcks/Sydia/releases/tag/v0.1.0
