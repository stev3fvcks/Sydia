# Sydia

*Making the jailbreak community ready for AI and modern open-source software development.*

[![CI](https://github.com/stev3fvcks/Sydia/actions/workflows/ci.yml/badge.svg)](https://github.com/stev3fvcks/Sydia/actions/workflows/ci.yml)
[![License: GPL-3.0-or-later](https://img.shields.io/badge/license-GPL--3.0--or--later-blue.svg)](LICENSE)
![Platform: iOS 18+](https://img.shields.io/badge/platform-iOS%2018%2B-black.svg)
![Swift 6](https://img.shields.io/badge/Swift-6-orange.svg)

**Sydia is Cydia, reinvented for modern iOS.** A native **SwiftUI package manager** built on
Swift 6 and a dependency-free Swift core, speaking the APT repository protocol used by the
Cydia / Sileo / Zebra / PurePKG ecosystem — flat and dists repositories,
`InRelease`/`Release` files, `Packages` indexes, Debian version and dependency
semantics — wrapped in a dark, calm interface built on [stev3ui](https://github.com/stev3fvcks/stev3ui).

- **Site:** <https://sydia.dev>
- **Official repository:** <https://repo.sydia.dev/> — GPG-signed, archive keyring at <https://repo.sydia.dev/sydia-archive-keyring.gpg>. In Sydia: **Sources → +** and paste `https://repo.sydia.dev` (suite `stable`, component `main`), or tap **Add to Sydia** on <https://repo.sydia.dev/> / <https://sydia.dev>.
- **Bundle identifier:** `dev.sydia.app`

```sh
# APT / Sileo-style clients: no /main/ path, no trusted=yes needed
curl -fsSL https://repo.sydia.dev/sydia-archive-keyring.gpg -o /etc/apt/keyrings/sydia.gpg
deb [signed-by=/etc/apt/keyrings/sydia.gpg] https://repo.sydia.dev/ stable main
```

| Sources | Search | Package | Queue |
| --- | --- | --- | --- |
| ![Sources](docs/screenshots/01-sources.png) | ![Search results](docs/screenshots/03-search-results.png) | ![Package detail](docs/screenshots/04-package.png) | ![Queue](docs/screenshots/05-queue.png) |

*Screenshots are from Sydia 0.2 on iOS 18.6 with the built-in Chariz, Havoc,
ElleKit and Procursus sources plus the official `repo.sydia.dev` source.*

**Changes, end to end.** Publishing `dev.sydia.welcome` 1.0.1 to
`repo.sydia.dev` with `sydia-server-mcp` and refreshing in Sydia produces a
real update entry in the Changes feed:

<img src="docs/screenshots/06-changes.png" alt="Changes feed showing dev.sydia.welcome updated from 1.0.0 to 1.0.1 in the Sydia repository" width="280">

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
- **stev3ui design.** Ink-dark monochrome base, flat hairline panels,
  monospaced micro labels, rounded display type and one indigo → violet brand
  accent — the same SwiftUI package that powers
  [fvcki0S](https://github.com/stev3fvcks/fvcki0S).
- **Search, sections, installed registry, deep links**, repository enable/disable
  and removal, add-source from URL / `sources.list` line / deb822 stanza.
- **Only first-party code.** Apple frameworks plus `SydiaCore` and `stev3ui` —
  no third-party dependencies.
- **Swift 6 strict concurrency**, 108 core unit tests and a `sydia-probe` CLI for
  checking repository parsing from the terminal.

## What works where

| Capability | Stock iOS / Simulator | Jailbroken device |
| --- | --- | --- |
| Browse/search real repositories, Changes feed | Yes | Yes |
| Dependency + conflict planning, Queue | Yes | Yes |
| Install / remove / upgrade | Simulation (Sydia's own registry only) | Experimental via `dpkg` backend |
| OpenPGP signature verification | Not yet — integrity via HTTPS + `Release` checksums | Same |
| Store purchases, licensed downloads and push (via [sydia-sdk](https://github.com/stev3fvcks/sydia-sdk) / server API) | Server + SDK ready; Sydia app store UI is on the roadmap | Same |

Read [SECURITY.md](SECURITY.md) for the full trust model. Sydia never renders
repository HTML inside the app; depictions and homepages open in
`SFSafariViewController` or the system browser, and remote sources must use
HTTPS (plain HTTP is allowed only for loopback development).

## Getting started

Sydia's app target uses the `stev3ui` Swift package from a sibling checkout two
levels above the app repo root:

```
repositories/
├── stev3ui/            # https://github.com/stev3fvcks/stev3ui
└── Sydia/
    └── Sydia/          # this repository (project.yml → ../../stev3ui)
```

```sh
git clone https://github.com/stev3fvcks/stev3ui.git stev3ui
git clone https://github.com/stev3fvcks/Sydia.git Sydia/Sydia
cd Sydia/Sydia
xcodegen generate        # generate Sydia.xcodeproj (XcodeGen required)
open Sydia.xcodeproj     # select the Sydia scheme and run on an iOS 18+ simulator
```

Command line:

```sh
swift test --package-path Packages/SydiaCore   # 108 core tests
swift test --package-path ../../stev3ui        # stev3ui package tests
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
| `sydia://source?url=https%3A%2F%2Frepo.sydia.dev&suite=stable&components=main&label=Sydia` | Opens Sydia's **Confirm Source** sheet for a repository; nothing is added or refreshed until you accept |

Deep links never install, remove, add a source or refresh anything on their own:
queue entries wait for **Confirm** in the Queue tab, and `sydia://source` links
always go through an explicit confirmation sheet. Only HTTPS repositories are
accepted (plain HTTP is limited to loopback), and suite/component values are
validated before the sheet appears. The repository website at
<https://repo.sydia.dev/> and the landing page use these links for **Add to
Sydia**, **Install with Sydia** and **View in Sydia**.

## Architecture

```
Sydia (SwiftUI app, iOS 18+, bundle id dev.sydia.app)
 ├─ App/        SydiaStore (@MainActor @Observable), AppServices, RootView,
 │              SydiaDeepLink, SydiaTheme (brand accent + screen scaffolding)
 ├─ Features/   Sources · Changes · Installed · Search · PackageDetail · Queue · Settings
 └─ Shared/     PackageIcon, PackageCard, formatting helpers
        │                                   │
        ▼                                   ▼
SydiaCore (Swift package)          Stev3UI (Swift package, sibling repo)
 ├─ Model/      ControlStanza ...   ├─ Palette + Stev3Theme + Haptic
 ├─ Index/      PackagesIndex ...   ├─ Surfaces: Stev3Background, panels, wells
 ├─ Planning/   TransactionPlanner  ├─ Typography: Font.stev3*, section labels
 ├─ Networking/ RepositoryClient    ├─ Buttons, pills, tags, progress ring
 └─ Install/    Simulated/System    └─ Labeled rows, empty states, console
```

More detail — refresh pipeline, planner rules, caching and installer boundary —
is in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). Planned work is tracked in
[docs/ROADMAP.md](docs/ROADMAP.md).

## The Sydia ecosystem

| Repository | What it is |
| --- | --- |
| [Sydia](https://github.com/stev3fvcks/Sydia) | This app and `SydiaCore` (SwiftUI, Swift 6) |
| sydia.dev *(private source)* | Landing page served on Cloudflare Workers at <https://sydia.dev> |
| [sydia-server](https://github.com/stev3fvcks/sydia-server) | Rust APT repository server; official instance at <https://repo.sydia.dev/> (served at the host root with `root_repo = "main"`), GPG-signed, with its own repository website, `sydia://` deep links, a paid-package store (server-side prices, HMAC payment webhooks, Ed25519 receipts, entitlement-gated downloads), an in-house push service and plugin webhooks |
| [sydia-sdk](https://github.com/stev3fvcks/sydia-sdk) | Client SDK for the store and push service: Objective-C core (iOS 12+) + Swift overlay with Ed25519 receipt verification, for apps and tweaks that sell in-app purchases or receive push |
| [sydia-server-mcp](https://github.com/stev3fvcks/sydia-server-mcp) | MCP stdio server that lets AI agents operate `sydia-server` |
| [sydia-package-mcp](https://github.com/stev3fvcks/sydia-package-mcp) | MCP stdio server for validating, creating, building and inspecting `.deb` packages |
| [sydia-package-template](https://github.com/stev3fvcks/sydia-package-template) | GitHub template repo for building and releasing Cydia-style packages |
| [sydia-skills](https://github.com/stev3fvcks/sydia-skills) | Agent Skills for repository operations, package authoring and end-to-end publishing |
| [stev3ui](https://github.com/stev3fvcks/stev3ui) | Shared SwiftUI design system used by Sydia and fvcki0S |

## Contributing

Issues and pull requests are welcome — see [CONTRIBUTING.md](CONTRIBUTING.md)
and the [Code of Conduct](CODE_OF_CONDUCT.md). For security reports use
[SECURITY.md](SECURITY.md).

## License

Sydia is free software: you can redistribute it and/or modify it under the
terms of the **GNU General Public License v3.0 or later** (see [LICENSE](LICENSE)).
