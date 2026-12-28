import Foundation

/// Deep links understood by Sydia (`sydia://` URL scheme).
///
/// - `sydia://tab/<sources|changes|installed|search|queue>`
/// - `sydia://search?q=<query>` — opens Search with the query filled in
/// - `sydia://package?name=<package>` — opens a package's detail page
/// - `sydia://queue?install=<package>&remove=<package>` — queues actions and
///   shows the Queue tab for confirmation (nothing is applied without the user
///   pressing Confirm).
enum SydiaDeepLink: Equatable {
    case tab(AppTab)
    case search(query: String)
    case package(name: String)
    case queue(install: [String], remove: [String])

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
            case "sources": self = .tab(.sources)
            case "changes": self = .tab(.changes)
            case "installed": self = .tab(.installed)
            case "search": self = .tab(.search)
            case "queue": self = .tab(.queue)
            default: return nil
            }
        case "search":
            self = .search(query: values("q").first ?? "")
        case "package":
            guard let name = values("name").first else { return nil }
            self = .package(name: name)
        case "queue":
            let install = values("install")
            let remove = values("remove")
            guard !install.isEmpty || !remove.isEmpty else { return nil }
            self = .queue(install: install, remove: remove)
        default:
            return nil
        }
    }
}
