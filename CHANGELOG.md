# Changelog

All notable changes to Sydia are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and this project
adheres to [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Ecosystem

- Documented the paid-package store, in-house push service and
  [sydia-sdk](https://github.com/stev3fvcks/sydia-sdk) (Objective-C + Swift in-app
  purchase / push client) added in `sydia-server` 0.3.0; app store/push UI and
  the legacy-iOS app port are tracked in `docs/ROADMAP.md`.

### Added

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
