# Changelog

All notable changes to Sydia are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and this project
adheres to [Semantic Versioning](https://semver.org/).

## [Unreleased]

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

[Unreleased]: https://github.com/stev3fvcks/Sydia/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/stev3fvcks/Sydia/releases/tag/v0.1.0
