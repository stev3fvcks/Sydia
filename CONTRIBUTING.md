# Contributing to Sydia

Thanks for helping make the jailbreak community ready for AI and modern
open-source software development! Sydia is a SwiftUI app plus a dependency-free Swift
package (`SydiaCore`). Issues and pull requests are welcome.

## Getting started

Requirements:

- macOS with Xcode 16 or newer (Swift 6, iOS 18 SDK)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- Python 3 + Pillow only if you regenerate the app icon

```sh
# stev3ui is the shared SwiftUI design system and lives next to the Sydia
# umbrella: the app's project.yml references it as ../../stev3ui.
git clone https://github.com/stev3fvcks/stev3ui.git stev3ui
git clone https://github.com/stev3fvcks/Sydia.git Sydia/Sydia
cd Sydia/Sydia
xcodegen generate
open Sydia.xcodeproj
```

Command-line checks:

```sh
swift test --package-path Packages/SydiaCore   # core unit tests
make build                                     # iOS Simulator build
swift run --package-path Packages/SydiaCore sydia-probe https://repo.chariz.com/
```

## Project layout

- `Packages/SydiaCore` — pure Swift models, parsers, repository client,
  planner, installers. No SwiftUI, no UIKit; fully unit-tested.
- `Sydia/` — the iOS app: `App/` (store, services, routing, deep links,
  `SydiaTheme`), `Features/` (one folder per tab/feature), `Shared/` (reusable
  views). Visual primitives come from the sibling `stev3ui` package — extend
  stev3ui there rather than re-implementing panels, pills or buttons in the app.
- `stev3ui/` — shared SwiftUI design system used by Sydia and fvcki0S.
- `docs/` — architecture and roadmap; `docs/screenshots/` for README images.

Read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) before larger changes.

## Ground rules

- **Keep `SydiaCore` UI-free and dependency-free.** New behaviour that can be
  expressed as pure logic belongs in the package, behind unit tests.
- **Swift 6 strict concurrency.** Models are `Sendable` value types; UI state
  lives on a `@MainActor @Observable` store. Network and parsing work must not
  block the main actor.
- **Security first.** Never render repository HTML inside the app, never relax
  HTTPS enforcement for remote sources, and never let planning touch the
  device. Queue changes are applied only after an explicit Confirm.
- **Tests for behaviour.** Add or update tests in
  `Packages/SydiaCore/Tests/SydiaCoreTests` for parser, planner, repository
  client or installer changes. Fixtures live in `Fixtures/`.
- **UI changes** should keep Dynamic Type, VoiceOver labels and dark mode
  usable, and include a screenshot in the PR when relevant.
- **Formatting** matches the surrounding code: 4-space indentation, trailing
  commas in multi-line literals, 140-column soft limit.

## Commit and PR style

- Use short imperative commit subjects (`Add xz index support`, `Fix removal
  ordering for dependent packages`).
- Keep pull requests focused; one logical change per PR.
- Fill in the PR checklist and link related issues.
- By contributing you agree that your contributions are licensed under the
  GNU GPL v3.0 or later (see [LICENSE](LICENSE)).

## Reporting security issues

Please follow [SECURITY.md](SECURITY.md) instead of opening a public issue.

## Code of Conduct

Participation is governed by the [Code of Conduct](CODE_OF_CONDUCT.md).
