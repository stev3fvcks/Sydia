# Security Policy

Sydia is a package manager for jailbroken iOS devices. It downloads repository
indexes, resolves dependency plans and hands `.deb` archives to an installer
backend. We take the security of that pipeline seriously.

## Supported versions

Only the latest commit on `main` receives security fixes until 1.0 is
released.

## Reporting a vulnerability

Please **do not open a public issue** for security problems. Use GitHub's
private vulnerability reporting on this repository (**Security → Report a
vulnerability**) or contact `@stev3fvcks` directly. Include reproduction steps,
affected versions and the impact you believe the issue has. We aim to
acknowledge reports within 72 hours.

## Security model and current guarantees

| Area | Guarantee |
| --- | --- |
| Transport | Remote repositories must use HTTPS — including the official repository at `https://repo.sydia.dev/`. Plain HTTP is accepted only for loopback hosts (`localhost`, `127.0.0.1`, `::1`) so local development against `sydia-server` works. App Transport Security only relaxes local networking. |
| Index integrity | When a repository publishes `Release` / `InRelease`, Sydia verifies the downloaded index file's size and the strongest checksum it lists (SHA-256, otherwise SHA-1, otherwise MD5) before parsing. A mismatch rejects the refresh. |
| Signature verification | **Not yet implemented.** `InRelease` armor is unwrapped and its `Release` payload is used, but the OpenPGP signature is not cryptographically verified. Index integrity currently relies on HTTPS plus `Release` checksums. See the roadmap. |
| Parsing | All repository data is treated as untrusted input. Parsers are pure Swift value transformers with no dynamic code execution, no HTML rendering of package metadata and bounded work. Depictions open in `SFSafariViewController`; no remote content is rendered inside SwiftUI. |
| Install boundary | Planning is pure and cannot modify the device. Nothing executes until the user reviews the Queue tab and presses Confirm. Removing an `Essential` package or a package another installed package depends on is rejected; conflicts are reported, never silently resolved by removing packages. |
| Installer backend | Stock iOS and the Simulator use `SimulatedInstaller`, which only updates Sydia's own installed registry. The experimental `SystemInstaller` downloads archives, verifies SHA-256/1/MD5 before invoking `dpkg`, and is only selected when a `dpkg` executable is found on the device. |
| Deep links | `sydia://` links can navigate, pre-fill the queue or search, and propose a repository (`sydia://source`), but never install, remove, add a source or refresh without explicit user action: queue entries wait for Confirm and source links open a confirmation sheet. Repository URLs must be HTTPS (loopback HTTP only) with validated suite/component identifiers. Only `http(s)` depiction/homepage URLs are opened. |
| Data at rest | Application Support stores repository sources, the simulated installed registry, the Changes feed and cached indexes. No credentials or tokens are stored by the app. |

## Paid packages and push

The Sydia app integrates the store and push services through `sydia-sdk`:

- Prices are set server-side only; paid archives are excluded from public
  indexes and pool routes and download only with an entitlement-bearing account
  token plus a bound device token when the server requires device binding.
- Payment uses hosted Stripe Checkout (or a generic HMAC adapter); the app
  never sees payment card data or provider secrets. Stripe webhooks verify the
  timestamped signature, amount and currency.
- Receipts are Ed25519-signed and verified offline in the app against the
  store's published `receipt_public_key`; payload fields are checked against
  the entitlement. Downloaded archives are verified against catalog size and
  SHA-256 before installation.
- Account token, single-use recovery key and device token are stored in the
  Keychain (`AfterFirstUnlockThisDeviceOnly`, not synced) and never logged;
  the server stores only SHA-256 digests. The Store Account sheet reveals the
  recovery key only on request.
- Push uses outbound long-polling over HTTPS (no inbound device connections,
  no APNs) while the app is open; the push token is stored in the Keychain.
- The iOS 12+ `SydiaLegacy` target uses the same Keychain-backed credentials and
  server APIs via `sydia-sdk`; its Keychain access requires a normally signed
  app (unsigned CI builds can compile but not persist Keychain items). Offline
  Ed25519 receipt verification is not available on iOS 12 (CryptoKit requires
  iOS 13); the legacy client relies on the authenticated online entitlement
  response and verifies download size + SHA-256 before installing.

## Out of scope / known limitations

- A jailbroken device's `dpkg` and package maintainer scripts run with the
  privileges of the installer helper. Sydia does not sandbox maintainer
  scripts; only install packages from repositories you trust.
- Package icons and depictions are fetched from third-party origins over the
  network. Sydia sends no cookies or app data with those requests.
- Checksum verification protects against corrupted or truncated indexes, not
  against a malicious repository operator. Use signed repositories (once
  supported) or a server you control.
