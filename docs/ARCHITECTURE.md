# Architecture

Sydia is split into a pure Swift package (`SydiaCore`) and a thin SwiftUI app.
Everything that can be tested without a screen lives in the package; the app
owns presentation, persistence paths and the `@Observable` store.

## Layers

```
┌──────────────────────────── Sydia app (SwiftUI, iOS 18+) ────────────────────────────┐
│ SydiaApp → RootView (TabView + per-tab NavigationStack paths)                        │
│   features: Sources · Changes · Installed · Search · PackageDetail · Queue · Settings │
│ SydiaStore (@MainActor @Observable) — single source of truth                          │
│   persisted: sources, installed, changeLog, refreshOnLaunch, lastRefresh              │
│   derived:   catalog, releases, recordCounts, refreshErrors, queue, plan              │
│ AppServices — RepositoryClient, StatePersistence, PackageInstaller, ClientProfile     │
└──────────────────────────────────────────┬────────────────────────────────────────────┘
                                           │
┌──────────────────────────── SydiaCore (Swift package) ────────────────────────────────┐
│ Model      ControlStanza, DebianVersion, Dependency/VersionConstraint,                │
│            PackageRecord, RepositorySource, ReleaseFile, Platform, ClientProfile     │
│ Index      PackagesIndex, PackageCatalog, ChangeLog                                    │
│ Planning   InstalledPackages, TransactionPlanner, TransactionPlan, PlannedOperation   │
│ Networking RepositoryClient, SourceIndexCache (actor), IndexDecompressor, HTTPClient   │
│ Install    PackageInstaller protocol, SimulatedInstaller, SystemInstaller (dpkg)       │
└────────────────────────────────────────────────────────────────────────────────────────┘
```

`SydiaCore` has no SwiftUI/UIKit imports and no third-party dependencies. It
imports Foundation, CryptoKit, Compression, zlib and Darwin (for `posix_spawn`).

## Repository refresh pipeline

`SydiaStore.refresh(_:)` delegates to `RepositoryClient.refresh(_:architectures:now:)`, a
nonisolated async function so parsing and decompression run off the main actor.

1. **Release metadata.** Try `InRelease`, then `Release` (flat: at the repo base;
   dists: `dists/<suite>/`). The `If-None-Match` header carries the cached ETag;
   a `304 Not Modified` returns cached records immediately. `InRelease` armor is
   unwrapped; the signature is not yet verified (see Roadmap).
2. **Choose the index.** When a `Release` file exists it is authoritative: only
   entries listed there are considered, and the first supported format is picked
   in preference order `Packages.gz`, `Packages.xz`, `Packages`. Without a
   `Release` file the same candidates are probed with GET until one answers 200.
   - Flat repositories (`suite == "./"`): `Packages*` at the base.
   - dists repositories: for each configured component, the first configured
     architecture listed in `Release.Architectures`
     (`{component}/binary-{arch}/Packages*`).
3. **Verify.** Downloaded bytes are checked against the `Release` entry's size
   and strongest hash (SHA-256 → SHA-1 → MD5). A mismatch throws
   `RepositoryError.checksumMismatch` and nothing is cached.
4. **Decompress.** gzip via zlib (`windowBits 15 + 16`), xz via Apple's
   Compression framework (`COMPRESSION_LZMA`), otherwise identity. bzip2 and
   zstd indexes are skipped in favour of gzip/xz/plain which every APT repo
   publishes.
5. **Parse.** `ControlStanza.parse` splits deb822 stanzas (folding continuation
   lines and ` .` blank lines), `PackageRecord` validates mandatory fields and
   normalizes dependency fields, URLs and hashes. Records are filtered to the
   client's allowed architectures.
6. **Cache and diff.** A `SourceIndexCache.CachedSource` JSON is written
   atomically per source: `Release`, ETag, refresh date, records and the
   name→version snapshot. `ChangeLog.diff(previous:current:)` produces the
   added/updated/removed change set; the first import for a source produces no
   changes.
7. **Apply on the main actor.** The store replaces that source's records,
   rebuilds the merged `PackageCatalog`, prepends `ChangeLogEntry` rows to the
   Changes feed, recomputes the transaction plan and persists state.

`RepositorySource.normalizeURI` requires HTTPS for remote hosts; HTTP is only
accepted for loopback hosts, which keeps local `sydia-server` development
working without weakening remote transport.

## Catalog

`PackageCatalog` groups records by lowercased package name. Each name's list is
ordered:

1. architecture preference (`iphoneos-arm64`, then `all`, then `iphoneos-arm`),
2. version descending (dpkg ordering),
3. source order (first source wins for identical architecture+version).

Lookups: `best(named:)`, `versions(of:)`, `search(_:)` (tokenized, case
insensitive across name/title/synopsis/description/section/tags, ranked exact →
prefix → contains), `sections`, `packages(inSection:)` and
`bestCandidate(matching:)` which also searches virtual `Provides` (real name
matches win ties).

## Debian version comparison

`DebianVersion` implements dpkg's `verrevcmp`: epochs compare numerically;
upstream and revision compare bytewise with `~` sorting before everything,
letters before other characters, and digit runs numerically (leading zeros
ignored). Equality and hashing follow the same ordering, so `1.0`, `1.0-0` and
`1.00` are equal and hash identically while `description` preserves the
original spelling.

## Transaction planner

`TransactionPlanner.plan(queue:installed:)` is pure and synchronous:

1. **Explicit removals.** A missing package is a warning; an `Essential`
   package is an error. Removed packages leave the working "final state".
2. **Requested installs/upgrades/reinstalls.** The catalog's best candidate is
   compared with the installed version to choose `install`, `upgrade`,
   `downgrade` or `reinstall` (or a no-op). The candidate enters the final
   state and the operation map.
3. **Dependency closure.** For each `Pre-Depends` + `Depends` clause: if any
   package already in the final state satisfies it, continue. Otherwise walk
   the alternatives in order and ask the catalog for the best real or virtual
   provider, then recursively ensure that provider (which may itself be an
   upgrade). A requested removal that is required, or a missing provider, is an
   error. Operations are appended post-order so dependencies precede
   dependents; cycles are handled because the candidate enters the final state
   before recursion.
4. **Conflicts and breaks.** A new package whose `Conflicts`/`Breaks` match any
   other package remaining in the final state is an error. The reverse
   direction (an installed package's `Conflicts`/`Breaks` matching a new
   arrival) is also checked. Sydia never auto-removes to satisfy a conflict.
5. **Removal safety.** Removing package R is an error if a package that stays
   in the final state has a dependency that is no longer satisfied and that R
   used to satisfy.
6. **Ordering.** Removals are emitted dependents-first (a removal is ready only
   when no remaining removal depends on it), followed by installs in
   dependency-first post-order.

`TransactionPlan.isExecutable` requires at least one operation and zero
error-level issues. `totalDownloadBytes` sums `Size` for non-removal
operations.

## Installer boundary

```swift
protocol PackageInstaller: Sendable {
    var displayName: String { get }
    var isSimulated: Bool { get }
    func execute(_ plan: TransactionPlan, installed: InstalledPackages,
                 progress: @escaping @Sendable (InstallerEvent) async -> Void)
        async throws -> InstalledPackages
}
```

- `SimulatedInstaller` applies the plan to Sydia's own `InstalledPackages`
  registry and emits progress events. It is always used in the Simulator and on
  stock iOS.
- `SystemInstaller` is selected only when an executable `dpkg` exists
  (`/var/jb/usr/bin/dpkg`, `/usr/bin/dpkg`, `/opt/procursus/bin/dpkg`). It
  downloads each archive, verifies recorded checksums, writes a temporary file,
  runs `dpkg --install`/`--remove` through `posix_spawn` (no shell, arguments
  only) and treats a non-zero exit status as failure. It is experimental: real
  jailbroken package managers delegate to a privileged helper, which Sydia does
  not ship.

## App state and persistence

`SydiaStore` is the single `@MainActor @Observable` object injected through the
SwiftUI environment.

- **Persisted** (`Application Support/Sydia/state.json`, atomic writes):
  `sources`, `installed`, `changeLog`, `refreshOnLaunch`, `lastRefresh`.
- **Cached** (`Application Support/Sydia/IndexCache/<source-uuid>.json`,
  managed by `SourceIndexCache` actor): last successful records per source.
  Loaded at launch for instant offline browsing before the network refresh.
- **Derived**: `catalog` (merged from enabled sources in order), `releases`,
  `recordCounts`, `refreshErrors`, `refreshingSourceIDs`, `queue`, `plan`
  (recomputed after any catalog/installed/queue mutation), `execution`.

Refreshing all sources runs in a `TaskGroup`; each child awaits the store's
`refresh(_:)` on the main actor while the network and parsing work runs in the
nonisolated client.

Views never mutate core values directly; they call store intents
(`toggleQueue`, `enqueue`, `removeQueueItem`, `clearQueue`, `confirmQueue`,
`refresh`, `addSources`, `removeSource`, `setSourceEnabled`,
`resetDefaultSources`, …).

## Deep links

`SydiaDeepLink` parses `sydia://` URLs in `RootView.onOpenURL`. Links can
switch tabs, fill the search field, push a package detail route or enqueue
actions and open the Queue tab. They cannot execute a transaction; pressing
Confirm in the Queue tab is always required.

## Security notes

- HTTPS for remote sources; loopback-only HTTP exception.
- Index size/hash verification against `Release`; defensive size limits in
  decompression and parsing.
- No HTML rendering: depictions/homepages open in `SFSafariViewController` or
  the system browser. Package icon URLs are limited to http(s).
- Planner rejects dangerous removals instead of guessing.
- Deep links require confirmation; URL handlers only accept `http(s)` web URLs.
- The `dpkg` backend verifies archive checksums before invoking `dpkg`.

## Testing

- `Packages/SydiaCore/Tests/SydiaCoreTests` — 108 tests covering version
  ordering, stanza parsing, dependency parsing/satisfaction, source parsing,
  Release/InRelease parsing, catalog ranking/search/providers, change diffs,
  planner rules and ordering, gzip/xz decompression, the repository client with
  a mock `HTTPClient` (ETag/304, dists/flat, checksum mismatch, errors, cache
  lifecycle), installers and the command runner. Fixtures live in `Fixtures/`.
- `sydia-probe` (`swift run --package-path Packages/SydiaCore sydia-probe …`)
  exercises the full refresh path against a live repository.
- UI flows are verified by building and launching on the iOS Simulator; deep
  links provide deterministic navigation for screenshot automation.
