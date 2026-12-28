import SwiftUI
import Stev3UI
import SydiaCore

struct InstalledView: View {
    @Environment(SydiaStore.self) private var store
    @State private var searchText = ""

    private var filtered: [InstalledPackage] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return store.installed.all }
        return store.installed.all.filter { package in
            package.record.title.lowercased().contains(query)
                || package.record.name.lowercased().contains(query)
                || package.record.synopsis.lowercased().contains(query)
        }
    }

    private var subtitle: String {
        let backend = store.installerIsSimulated ? "Simulation backend" : store.installerName
        return "\(store.installed.count) installed · \(backend)"
    }

    var body: some View {
        SydiaScreen {
            SydiaRootHeader(title: "Installed", subtitle: subtitle) {
                if !store.installed.isEmpty {
                    Stev3StatusPill("\(store.installed.count)", color: Palette.silver, showsDot: false)
                }
            }

            if store.installed.isEmpty {
                Stev3EmptyState(
                    systemImage: "square.stack.3d.up",
                    title: "Nothing Installed",
                    message: "Packages you install from Search or Sources are listed here, together with queued removals and available updates."
                )
                .padding(.top, 6)
                backendNote
            } else {
                SydiaSearchField(text: $searchText, prompt: "Search installed packages")
                if filtered.isEmpty {
                    Stev3EmptyState(
                        systemImage: "magnifyingglass",
                        title: "No Matches",
                        message: "No installed package matches “\(searchText.trimmingCharacters(in: .whitespacesAndNewlines))”."
                    )
                } else {
                    SectionHeading("Packages", trailing: "\(filtered.count)")
                    VStack(spacing: 10) {
                        ForEach(filtered) { package in
                            NavigationLink(value: AppRoute.package(name: package.record.name)) {
                                InstalledCard(package: package)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(role: store.queuedAction(for: package.record.name) == .remove ? nil : .destructive) {
                                    store.toggleQueue(name: package.record.name, action: .remove)
                                } label: {
                                    Label(
                                        store.queuedAction(for: package.record.name) == .remove ? "Unqueue Removal" : "Queue Removal",
                                        systemImage: "trash"
                                    )
                                }
                            }
                        }
                    }
                }
                backendNote
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var backendNote: some View {
        Text(store.installerIsSimulated
            ? "Simulation backend: installing and removing updates Sydia's own package registry without modifying iOS system files. Remove a package from its detail page or long-press its card."
            : "Backend: \(store.installerName). Remove a package from its detail page or long-press its card.")
            .font(.system(size: 12, weight: .regular, design: .rounded))
            .foregroundStyle(Palette.smoke)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }
}

struct InstalledCard: View {
    @Environment(SydiaStore.self) private var store
    let package: InstalledPackage

    private var updateAvailable: Bool {
        store.catalog.best(named: package.record.name).map { $0.version > package.record.version } == true
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            PackageIcon(record: package.record, size: 46)
            VStack(alignment: .leading, spacing: 3) {
                Text(package.record.title)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.white)
                    .lineLimit(1)
                Text("\(package.record.name) · \(package.record.versionString)")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(Palette.steel)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let queued = store.queuedAction(for: package.record.name) {
                    statusLine(
                        queued == .remove ? "Queued for removal" : "Queued: \(queued.rawValue)",
                        color: queued == .remove ? Palette.danger : SydiaBrand.accent,
                        symbol: "arrow.down.circle.fill"
                    )
                } else if updateAvailable {
                    statusLine("Update available", color: SydiaBrand.accent, symbol: "arrow.up.circle.fill")
                }
            }
            Spacer(minLength: 0)
            Stev3Chevron()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .stev3Panel(cornerRadius: 16)
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func statusLine(_ text: String, color: Color, symbol: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
            Text(text.uppercased())
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .tracking(0.7)
        }
        .foregroundStyle(color)
    }
}
