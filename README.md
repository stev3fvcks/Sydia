# Sydia

*Making the jailbreak community ready for AI and modern open-source software development.*

[![CI](https://github.com/stev3fvcks/Sydia/actions/workflows/ci.yml/badge.svg)](https://github.com/stev3fvcks/Sydia/actions/workflows/ci.yml)
[![License: GPL-3.0-or-later](https://img.shields.io/badge/license-GPL--3.0--or--later-blue.svg)](LICENSE)
![Platform: iOS 12+ legacy](https://img.shields.io/badge/platform-iOS%2012%2B%20legacy-black.svg)
![Modern app: iOS 18+](https://img.shields.io/badge/modern%20app-iOS%2018%2B%20SwiftUI-black.svg)
![Swift 6](https://img.shields.io/badge/Swift-6-orange.svg)

**Sydia is Cydia, reinvented for modern iOS — with a real legacy client for old iOS.** A native
**SwiftUI package manager** built on Swift 6 and a dependency-free Swift core, speaking the APT
repository protocol used by the Cydia / Sileo / Zebra / PurePKG ecosystem — flat and dists
repositories, `InRelease`/`Release` files, `Packages` indexes, Debian version and dependency
semantics — wrapped in a dark, calm interface built on [stev3ui](https://github.com/stev3fvcks/stev3ui).

Two app targets share the same core, SDK and server:

| Target | UI | Minimum | Scheme |
| --- | --- | --- | --- |
| **Sydia** (modern) | SwiftUI + stev3ui | iOS 18.0 | `Sydia` |
| **SydiaLegacy** | UIKit (no SwiftUI, no stev3ui) | **iOS 12.0** — the lowest deployment target accepted by the current Xcode 26 toolchain | `SydiaLegacy` |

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

| Store | Store product (owned, receipt verified offline) |
| --- | --- |
| ![Store](docs/screenshots/07-store.png) | ![Owned paid product with verified receipt](docs/screenshots/08-store-product.png) |

| Legacy iOS 12 sources | Legacy iOS 12 store (owned + installed) |
| --- | --- |
| ![Legacy sources](docs/screenshots/09-legacy-sources.png) | ![Legacy store product](docs/screenshots/10-legacy-store.png) |

*Screenshots are from Sydia 0.2/0.3 and SydiaLegacy 0.1 on iOS 18.6 simulators
(the legacy target builds with `minos 12.0`). The Store screenshots were
captured against a local Sydia store with simulated test payments and a paid
template package ($4.99).*

**Changes, end to end.** Publishing `dev.sydia.welcome` 1.0.1 to
`repo.sydia.dev` with `sydia-server-mcp` and refreshing in Sydia produces a
real update entry in the Changes feed:

<img src="docs/screenshots/06-changes.png" alt="Changes feed showing dev.sydia.welcome updated from 1.0.0 to 1.0.1 in the Sydia repository" width="280">

## Highlights

- **Real repositories, no mocks.** Sydia (official `repo.sydia.dev`), Chariz,
  Havoc, ElleKit and Procursus work out of the box (flat and dists layouts,
  gzip/xz/plain indexes, ETag caching).
- **Legacy iOS 12+ client.** `SydiaLegacy` is a UIKit app target (programmatic
  UIKit, no SwiftUI/Observation/stev3ui) that compiles with
  `IPHONEOS_DEPLOYMENT_TARGET=12.0` and runs on iOS 12–18+: sources
  add/remove/refresh, 2,000+ package browsing/search, detailed package pages,
  dependency/conflict-queued install/remove/upgrade, licensed paid downloads,
  Store account with recovery key + bound devices, and in-house push
  notifications. `SydiaCore` and `sydia-sdk` both build for iOS 12.
- **Paid packages & in-app purchases without StoreKit.** A **Store** tab lists
  server-priced paid packages from enabled Sydia repositories, handles anonymous
  accounts with a Keychain-stored recovery key, starts Stripe Checkout (or
  simulated test payments in development), verifies Ed25519 receipts offline,
  binds devices with server-enforced limits/revocation, downloads licensed
  `.deb`s with checksum verification and installs them through the active
  installer (simulation or `dpkg`). Built on [sydia-sdk](https://github.com/stev3fvcks/sydia-sdk).
- **In-house push notifications.** Settings → Notifications subscribes this
  device to Sydia's own push service (`repo.sydia.dev`, topic
  `dev.sydia.welcome`) with no APNs and no Apple developer account; while Sydia
  is open, notifications arrive as local notifications. Packages can use
  `sydia-sdk` to subscribe to their own topics and send through a plugin push
  API.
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
- **Only first-party code.** Apple frameworks plus `SydiaCore`, `stev3ui` and
  `sydia-sdk` — no third-party dependencies.
- **Swift 6 strict concurrency**, 109 core unit tests and a `sydia-probe` CLI for
  checking repository parsing from the terminal.

## What works where

| Capability | Stock iOS / Simulator | Jailbroken device |
| --- | --- | --- |
| Browse/search real repositories, Changes feed | Yes | Yes |
| Dependency + conflict planning, Queue | Yes | Yes |
| Install / remove / upgrade | Simulation (Sydia's own registry only) | Experimental via `dpkg` backend |
| Legacy app (`SydiaLegacy`) | Yes — iOS 12+ UIKit target | Same (paid installs run `dpkg --install`) |
| OpenPGP signature verification | Not yet — integrity via HTTPS + `Release` checksums | Same |
| Store purchases, licensed downloads, restore and recovery key (via [sydia-sdk](https://github.com/stev3fvcks/sydia-sdk)) | Yes — purchase, receipt verification, licensed download/install (simulation) and restore | Same (paid installs run `dpkg --install`) |
| Push notifications (in-house, no APNs) | Yes while Sydia is open (local notifications from long-poll) | Same |

Read [SECURITY.md](SECURITY.md) for the full trust model. Sydia never renders
repository HTML inside the app; depictions and homepages open in
`SFSafariViewController` or the system browser, and remote sources must use
HTTPS (plain HTTP is allowed only for loopback development).

## Getting started

Sydia's app target uses the `stev3ui` and `sydia-sdk` Swift packages from
sibling checkouts:

```
repositories/
├── stev3ui/            # https://github.com/stev3fvcks/stev3ui   (project.yml → ../../stev3ui)
└── Sydia/
    ├── Sydia/          # this repository
    └── sydia-sdk/      # https://github.com/stev3fvcks/sydia-sdk (project.yml → ../sydia-sdk)
```

```sh
git clone https://github.com/stev3fvcks/stev3ui.git stev3ui
git clone https://github.com/stev3fvcks/sydia-sdk.git Sydia/sydia-sdk
git clone https://github.com/stev3fvcks/Sydia.git Sydia/Sydia
cd Sydia/Sydia
xcodegen generate        # generate Sydia.xcodeproj (XcodeGen required)
open Sydia.xcodeproj     # select the Sydia (iOS 18+) or SydiaLegacy (iOS 12+) scheme
```

Legacy build from the command line (both compile the iOS 12 deployment target):

```sh
xcodebuild -project Sydia.xcodeproj -scheme SydiaLegacy \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/LegacySimulator build CODE_SIGNING_ALLOWED=NO
xcodebuild -project Sydia.xcodeproj -scheme SydiaLegacy \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build/LegacyDevice build CODE_SIGNING_ALLOWED=NO
otool -l build/LegacyDevice/Build/Products/Debug-iphoneos/SydiaLegacy.app/SydiaLegacy | grep -A3 LC_BUILD_VERSION
# minos 12.0
```

The lowest deployment target Xcode 26 accepts is **iOS 12.0** (`ValidDeploymentTargets`
in `SDKSettings.json` starts at 12.0 and the only arm64 slices are built; 32-bit
iOS 10 devices cannot be targeted by the current toolchain). The legacy UI uses
only iOS 12-safe UIKit APIs and is compiled in Swift 5 language mode; the
sandbox/keychain requires a signed build (`xcodebuild` simulator default signing
or a device team), while `CODE_SIGNING_ALLOWED=NO` builds are compile/CI checks.

### Host-installed legacy payload (iPhone 5s / checkm8 / rootful iOS 12)

On an iPhone 5s (`iPhone6,1`/`iPhone6,2`, A7, iOS 12.0–12.5.7) the jailbreak and
installation are done from the **host** (`fvcki0S` host CLI/GUI, like checkra1n
installs Cydia) — the modern on-device app cannot run on iOS 12. The host
installs `SydiaLegacy` into `Applications` from its ramdisk/bootstrap stage. Build
the rootful payload for that flow:

```sh
# after building SydiaLegacy Release for generic iOS device (see above):
python3 scripts/package-legacy-deb.py \
  build/LegacyRelease/Build/Products/Release-iphoneos/SydiaLegacy.app \
  build/payload/dev.sydia.app.legacy_0.1.0_iphoneos-arm.deb 0.1.0
# Package: dev.sydia.app.legacy · Architecture: iphoneos-arm · Depends: firmware (>= 12.0)
# installs /Applications/SydiaLegacy.app · postinst runs /usr/bin/uicache -a
# (use --rootless for Procursus /var/jb on iOS 15+; that uses iphoneos-arm64)
```

`fvcki0S` host chain work for iPhone 5s (DFU → checkm8 → PongoOS → ramdisk →
bootstrap → SydiaLegacy install) is tracked on the `fvcki0S` board (T40) and is
not part of this repository. See `fvcki0S/docs/DEVICE_MATRIX.md` and
`docs/research/IPHONE5S_CHECKM8_PROTOCOL.md`.

> Note: if the host installs an unsigned `.app` into `/Applications` on a
> jailbroken device, re-sign it (ad-hoc / `ldid`) so the Keychain is accessible
> for Store accounts.

Command line:

```sh
swift test --package-path Packages/SydiaCore   # 109 core tests
swift test --package-path ../../stev3ui        # stev3ui package tests
make build                                     # iOS Simulator build
swift run --package-path Packages/SydiaCore sydia-probe https://repo.chariz.com/
swift run --package-path Packages/SydiaCore sydia-probe "deb https://apt.procurs.us/ 3000 main"
```

`SydiaCore` is a plain Swift package with an **iOS 12+** deployment target
(macOS tests use 15+) and can be used from scripts, tests or other apps. Legacy
callers use the synchronous/callback APIs (`refreshSync`, `HTTPClient.get`,
`PackageInstaller.execute(progress:completion:)`); modern callers can use the
`async` wrappers (`refresh`, `loadCached`, installer `execute`):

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
| `sydia://tab/store` (also `sources`, `installed`, `search`, `queue`) | Switches tab (`changes` opens the Changes sheet from Sources) |
| `sydia://store` / `sydia://store?product=com.example.paid` | Opens the Store tab, optionally on a paid product once the catalog loads |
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
