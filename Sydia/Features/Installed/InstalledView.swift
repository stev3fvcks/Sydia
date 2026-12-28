import SwiftUI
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

    var body: some View {
        Group {
            if store.installed.isEmpty {
                ContentUnavailableView(
                    "Nothing Installed",
                    systemImage: "square.stack.3d.up",
                    description: Text("Packages you install from Search or Sources are listed here.")
                )
            } else {
                List {
                    Section {
                        ForEach(filtered) { package in
                            NavigationLink(value: AppRoute.package(name: package.record.name)) {
                                InstalledRow(package: package)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                if store.queuedAction(for: package.record.name) == .remove {
                                    Button("Unqueue") {
                                        store.toggleQueue(name: package.record.name, action: .remove)
                                    }
                                    .tint(.gray)
                                } else {
                                    Button(role: .destructive) {
                                        store.toggleQueue(name: package.record.name, action: .remove)
                                    } label: {
                                        Label("Queue Removal", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    } footer: {
                        Text(store.installerIsSimulated
                            ? "Installed state is tracked by Sydia's simulation backend on this device. Swipe left on a package to queue its removal."
                            : "Installed state is tracked by the \(store.installerName) backend. Swipe left on a package to queue its removal.")
                    }
                }
                .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search installed packages")
            }
        }
        .navigationTitle("Installed")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Text("\(store.installed.count)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("\(store.installed.count) installed packages")
            }
        }
    }
}

struct InstalledRow: View {
    @Environment(SydiaStore.self) private var store
    let package: InstalledPackage

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            PackageIcon(record: package.record)
            VStack(alignment: .leading, spacing: 3) {
                Text(package.record.title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text("\(package.record.name) · \(package.record.versionString)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if let queued = store.queuedAction(for: package.record.name) {
                    Label(queued == .remove ? "Queued for removal" : "Queued: \(queued.rawValue)", systemImage: "arrow.down.circle.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(queued == .remove ? .red : .accentColor)
                } else if store.catalog.best(named: package.record.name).map({ $0.version > package.record.version }) == true {
                    Label("Update available", systemImage: "arrow.up.circle.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.blue)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }
}
