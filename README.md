# Sydia

*Making the jailbreak community AI and modern open-source software development ready.*

[![CI](https://github.com/stev3fvcks/Sydia/actions/workflows/ci.yml/badge.svg)](https://github.com/stev3fvcks/Sydia/actions/workflows/ci.yml)
[![License: GPL-3.0-or-later](https://img.shields.io/badge/license-GPL--3.0--or--later-blue.svg)](LICENSE)
![Platform: iOS 18+](https://img.shields.io/badge/platform-iOS%2018%2B-black.svg)
![Swift 6](https://img.shields.io/badge/Swift-6-orange.svg)

Sydia is Cydia, reinvented: a native **SwiftUI package manager for modern iOS**
with a clean, dependency-free Swift core. It speaks the APT repository protocol
used by the Cydia / Sileo / Zebra / PurePKG ecosystem — flat and dists
repositories, `InRelease`/`Release` files, `Packages` indexes, Debian version
and dependency semantics — and wraps it in a focused, secure and maintainable
open-source codebase.

| Sources | Search | Package | Queue |
| --- | --- | --- | --- |
| ![Sources](docs/screenshots/01-sources.png) | ![Search results](docs/screenshots/03-search-results.png) | ![Package detail](docs/screenshots/04-package.png) | ![Queue](docs/screenshots/05-queue.png) |

*Screenshots are from Sydia running on iOS 18.6 with the built-in Chariz,
Havoc, ElleKit and Procursus sources.*

**Changes, end to end.** Publishing a new package version to a local
`sydia-server` and refreshing in Sydia produces a real update entry in the
Changes feed:

<img src="docs/screenshots/06-changes.png" alt="Changes feed showing 1.0.1 to 1.0.2 update" width="280">

## Highlights

- **Real repositories, no mocks.** Chariz, Havoc, ElleKit and Procursus work out
  of the box (flat and dists layouts, gzip/xz/plain indexes, ETag caching).
- **Integrity checked.** Each index is verified against the size and strongest
  checksum in `Release` / `InRelease` before it is parsed.
- **Proper resolver.** A pure `TransactionPlanner` handles `Depends`,
  `Pre-Depends`, alternatives, versioned/unversioned `Provides`, `Conflicts`,
  `Breaks`, `Essential`, reverse-dependency protection and dependency-ordered
  install/removal sequences. Conflicts are explained, never silently “fixed” by
  removing your packages.
- **Queue before action.** Nothing is applied until you review the resolved plan
  in the Queue tab and press **Confirm**.
- **Changes feed.** Repository snapshots are diffed on every refresh, so newly
  added, updated and removed packages show up — no server-side changelog format
  required.
- **Works on stock iOS.** A transparent simulation backend lets you browse,
  search, plan and “install” packages anywhere, including the Simulator. An
  experimental `dpkg` backend is used on jailbroken devices when a `dpkg` binary
  is reachable.
- **Search, sections, installed registry, deep links**, repository enable/disable
  and removal, add-source from URL / `sources.list` line / deb822 stanza.
- **Zero third-party dependencies.** Only Apple frameworks (SwiftUI,
  Observation, CryptoKit, Compression, SafariServices, zlib).
- **Swift 6 strict concurrency**, 108 unit tests and a `sydia-probe` CLI for
  checking repository parsing from the terminal.

## What works where

| Capability | Stock iOS / Simulator | Jailbroken device |
| --- | --- | --- |
| Browse/search real repositories, Changes feed | Yes | Yes |
| Dependency + conflict planning, Queue | Yes | Yes |
| Install / remove / upgrade | Simulation (Sydia's own registry only) | Experimental via `dpkg` backend |
| OpenPGP signature verification | Not yet — integrity via HTTPS + `Release` checksums | Same |

Read [SECURITY.md](SECURITY.md) for the full trust model. Sydia never renders
repository HTML inside the app; depictions and homepages open in
`SFSafariViewController` or the system browser, and remote sources must use
HTTPS (plain HTTP is allowed only for loopback development).

## Getting started

```sh
git clone https://github.com/stev3fvcks/Sydia.git
cd Sydia
xcodegen generate        # generate Sydia.xcodeproj (XcodeGen required)
open Sydia.xcodeproj     # select the Sydia scheme and run on an iOS 18+ simulator
```

Command line:

```sh
swift test --package-path Packages/SydiaCore   # 108 core tests
make build                                     # iOS Simulator build
swift run --package-path Packages/SydiaCore sydia-probe https://repo.chariz.com/
swift run --package-path Packages/SydiaCore sydia-probe "deb https://apt.procurs.us/ 3000 main"
```

`SydiaCore` is a plain Swift package (`iOS 18+`, `macOS 15+`) and can be used
from scripts, tests or other apps:

```swift
import SydiaCore

let client = RepositoryClient(cacheDirectory: cacheURL)
let source = RepositorySource(uri: "https://apt.procurs.us/", suite: "3000", components: ["main"])
let result = try await client.refresh(source)
let catalog = PackageCatalog(records: result.records)
let plan = TransactionPlanner(catalog: catalog).plan(
    queue: [QueueItem(name: "ellekit", action: .install)],
    installed: InstalledPackages()
)
```

### Deep links

Sydia registers the `sydia://` URL scheme for repository pages and automation:

| Link | Effect |
| --- | --- |
| `sydia://tab/sources` (also `changes`, `installed`, `search`, `queue`) | Switches tab |
| `sydia://search?q=tweak` | Opens Search with the query |
| `sydia://package?name=com.amywhile.aemulo` | Opens a package detail page |
| `sydia://queue?install=ellekit&remove=com.example.old` | Pre-fills the queue and shows Queue for confirmation |

Deep links never install, remove or refresh anything on their own.

## Architecture

```
Sydia (SwiftUI app, iOS 18+)
 ├─ App/        SydiaStore (@MainActor @Observable), AppServices, RootView, SydiaDeepLink
 ├─ Features/   Sources · Changes · Installed · Search · PackageDetail · Queue · Settings
 └─ Shared/     PackageIcon, PackageRow, formatting helpers
        │
        ▼
SydiaCore (Swift package, zero dependencies)
 ├─ Model/      ControlStanza · DebianVersion · Dependency · PackageRecord
 │              RepositorySource · ReleaseFile · Platform
 ├─ Index/      PackagesIndex · PackageCatalog · ChangeLog
 ├─ Planning/   InstalledPackages · TransactionPlanner · TransactionPlan
 ├─ Networking/ RepositoryClient · SourceIndexCache · IndexDecompressor · HTTPClient
 └─ Install/    PackageInstaller · SimulatedInstaller · SystemInstaller (dpkg)
```

More detail — refresh pipeline, planner rules, caching and installer boundary —
is in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). Planned work is tracked in
[docs/ROADMAP.md](docs/ROADMAP.md).

## The Sydia ecosystem

Sydia is the client. The rest of the toolchain lives in sibling repositories
under the same umbrella and shares the slogan above:

| Repository | What it is |
| --- | --- |
| [Sydia](https://github.com/stev3fvcks/Sydia) | This app and `SydiaCore` (SwiftUI, Swift 6) |
| [sydia-server](https://github.com/stev3fvcks/sydia-server) | Secure Rust APT repository server: publish/delete `.deb` packages, rebuild indexes, hardened HTTP surface, JSON management API |
| [sydia-server-mcp](https://github.com/stev3fvcks/sydia-server-mcp) | MCP stdio server that lets AI agents operate `sydia-server` |
| [sydia-package-mcp](https://github.com/stev3fvcks/sydia-package-mcp) | MCP stdio server for validating, creating, building and inspecting `.deb` packages |
| [sydia-package-template](https://github.com/stev3fvcks/sydia-package-template) | GitHub template repo for building and releasing Cydia-style packages |
| [sydia-skills](https://github.com/stev3fvcks/sydia-skills) | Agent Skills for repository operations, package authoring and end-to-end publishing |

## Contributing

Issues and pull requests are welcome — see [CONTRIBUTING.md](CONTRIBUTING.md)
and the [Code of Conduct](CODE_OF_CONDUCT.md). For security reports use
[SECURITY.md](SECURITY.md).

## License

Sydia is free software: you can redistribute it and/or modify it under the
terms of the **GNU General Public License v3.0 or later** (see [LICENSE](LICENSE)).
