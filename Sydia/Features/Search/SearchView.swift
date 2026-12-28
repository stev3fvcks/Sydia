import SwiftUI
import SydiaCore

struct SearchView: View {
    @Environment(SydiaStore.self) private var store

    private var trimmedQuery: String {
        store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        @Bindable var store = store
        Group {
            if trimmedQuery.isEmpty {
                browseList
            } else {
                resultsList
            }
        }
        .navigationTitle("Search")
        .searchable(text: $store.searchQuery, placement: .navigationBarDrawer(displayMode: .always), prompt: "Packages, descriptions, sections, tags")
    }

    private var browseList: some View {
        List {
            Section("Browse") {
                NavigationLink(value: AppRoute.allPackages) {
                    Label {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("All Packages")
                            Text("\(store.catalog.uniquePackageCount) packages in \(store.sources.filter(\.isEnabled).count) enabled sources")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "square.grid.2x2.fill")
                    }
                }
            }
            Section("Sections") {
                if store.catalog.sections.isEmpty {
                    Text(store.isRefreshingAll ? "Refreshing repositories…" : "Refresh your sources to browse packages.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.catalog.sections) { section in
                        NavigationLink(value: AppRoute.section(section.name)) {
                            HStack {
                                Text(section.name)
                                Spacer()
                                Text("\(section.count)")
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var resultsList: some View {
        let results = store.catalog.search(trimmedQuery)
        if results.isEmpty {
            ContentUnavailableView.search(text: trimmedQuery)
        } else {
            List {
                Section("\(results.count) \(results.count == 1 ? "Result" : "Results")") {
                    ForEach(results) { record in
                        NavigationLink(value: AppRoute.package(name: record.name)) {
                            PackageRow(record: record, showSection: true)
                        }
                    }
                }
            }
        }
    }
}

struct SectionPackagesView: View {
    @Environment(SydiaStore.self) private var store
    let section: String

    private var packages: [PackageRecord] {
        store.catalog.packages(inSection: section)
    }

    var body: some View {
        List {
            if packages.isEmpty {
                ContentUnavailableView("No Packages", systemImage: "shippingbox", description: Text("This section has no packages right now."))
            } else {
                ForEach(packages) { record in
                    NavigationLink(value: AppRoute.package(name: record.name)) {
                        PackageRow(record: record)
                    }
                }
            }
        }
        .navigationTitle(section)
        .navigationBarTitleDisplayMode(.large)
    }
}

struct AllPackagesView: View {
    @Environment(SydiaStore.self) private var store
    @State private var query = ""

    private var packages: [PackageRecord] {
        let all = store.catalog.allPackages
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return all }
        return all.filter { $0.title.lowercased().contains(needle) || $0.name.lowercased().contains(needle) }
    }

    var body: some View {
        List {
            ForEach(packages) { record in
                NavigationLink(value: AppRoute.package(name: record.name)) {
                    PackageRow(record: record, showSection: true)
                }
            }
        }
        .navigationTitle("All Packages")
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Filter by name")
    }
}
