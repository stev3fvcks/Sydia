import Foundation
import SydiaCore

/// Deep links understood by Sydia (`sydia://` URL scheme).
///
/// - `sydia://tab/<store|sources|changes|installed|search|queue>`
/// - `sydia://search?q=<query>` — opens Search with the query filled in
/// - `sydia://package?name=<package>` — opens a package's detail page
/// - `sydia://store` / `sydia://store?product=<package>` — opens the Store tab,
///   optionally on a paid product's detail page
/// - `sydia://queue?install=<package>&remove=<package>` — queues actions and
///   shows the Queue tab for confirmation (nothing is applied without the user
///   pressing Confirm)
/// - `sydia://source?url=<repo-base>&suite=<suite>&components=<a,b>&label=<label>`
///   — asks to add a repository; Sydia shows an explicit confirmation sheet and
///   never adds or refreshes anything until the user accepts.
///
/// Only HTTPS repositories are accepted (plain HTTP is limited to loopback by
/// `RepositorySource.normalizeURI`). Suite and component values are validated
/// against the same identifier grammar the APT client accepts.
enum SydiaDeepLink: Equatable {
    case tab(AppTab)
    case search(query: String)
    case package(name: String)
    case queue(install: [String], remove: [String])
    case source(RepositorySource)
    case store(product: String?)

    init?(url: URL) {
        guard url.scheme?.lowercased() == "sydia" else { return nil }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let host = (components?.host ?? url.host ?? "").lowercased()
        let items = components?.queryItems ?? []

        func values(_ name: String) -> [String] {
            items.compactMap { item in
                guard item.name == name, let value = item.value?
                    .trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty
                else { return nil }
                return value
            }
        }

        switch host {
        case "tab":
            let name = url.pathComponents.dropFirst().first?.lowercased() ?? ""
            switch name {
            case "store": self = .tab(.store)
            case "sources": self = .tab(.sources)
            case "changes": self = .tab(.changes)
            case "installed": self = .tab(.installed)
            case "search": self = .tab(.search)
            case "queue": self = .tab(.queue)
            default: return nil
            }
        case "search":
            self = .search(query: values("q").first ?? "")
        case "store":
            let rawProduct = values("product").first
            if let rawProduct {
                guard rawProduct.count <= 128, Self.isValidPackageName(rawProduct) else { return nil }
            }
            self = .store(product: rawProduct)
        case "package":
            guard let name = values("name").first else { return nil }
            self = .package(name: name)
        case "queue":
            let install = values("install")
            let remove = values("remove")
            guard !install.isEmpty || !remove.isEmpty else { return nil }
            self = .queue(install: install, remove: remove)
        case "source", "add-source", "repo":
            guard let rawURL = values("url").first,
                  let normalized = RepositorySource.normalizeURI(rawURL)
            else { return nil }

            // Suite: default to a flat repository; otherwise must be a safe identifier.
            let suiteRaw = values("suite").first ?? "./"
            let isFlat = suiteRaw == "./" || suiteRaw == "."
            guard isFlat || Self.isValidIdentifier(suiteRaw) else { return nil }
            let suite = isFlat ? "./" : suiteRaw

            // Components: `components=main,testing` and/or repeated `component=` values.
            let rawComponents = (values("components") + values("component"))
                .flatMap { $0.split(whereSeparator: { $0 == "," || $0 == " " }).map(String.init) }
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if !rawComponents.isEmpty {
                guard rawComponents.allSatisfy(Self.isValidIdentifier) else { return nil }
            }
            var seen = Set<String>()
            let components = rawComponents.filter { seen.insert($0).inserted }
            // A flat repository has no components; a dists repository needs at least one.
            guard isFlat || !components.isEmpty else { return nil }

            let label = values("label").first.map { String($0.prefix(100)) }
            self = .source(RepositorySource(
                uri: normalized,
                suite: suite,
                components: components,
                label: label
            ))
        default:
            return nil
        }
    }

    /// `^[A-Za-z0-9][A-Za-z0-9.+_-]*$`, max 128 characters (Debian package grammar).
    static func isValidPackageName(_ value: String) -> Bool {
        guard let first = value.unicodeScalars.first, value.count <= 128,
              first.isASCII, CharacterSet.alphanumerics.contains(first)
        else { return false }
        return value.unicodeScalars.allSatisfy { scalar in
            scalar.isASCII && (CharacterSet.alphanumerics.contains(scalar) || ".+_-".unicodeScalars.contains(scalar))
        }
    }

    /// `^[A-Za-z0-9][A-Za-z0-9._-]*$`, max 64 characters (suite/component grammar).
    static func isValidIdentifier(_ value: String) -> Bool {
        guard let first = value.unicodeScalars.first, value.count <= 64,
              first.isASCII, CharacterSet.alphanumerics.contains(first)
        else { return false }
        return value.unicodeScalars.allSatisfy { scalar in
            scalar.isASCII && (CharacterSet.alphanumerics.contains(scalar) || "._-".unicodeScalars.contains(scalar))
        }
    }
}
