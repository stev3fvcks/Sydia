import SwiftUI
import Stev3UI
import SydiaCore

struct SearchView: View {
    @Environment(SydiaStore.self) private var store

    private var trimmedQuery: String {
        store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var subtitle: String {
        "\(store.catalog.uniquePackageCount) packages · \(store.catalog.sections.count) sections"
    }

    var body: some View {
        @Bindable var store = store
        SydiaScreen {
            SydiaRootHeader(title: "Search", subtitle: subtitle)
            SydiaSearchField(text: $store.searchQuery, prompt: "Packages, descriptions, sections, tags")
            if trimmedQuery.isEmpty {
                browseContent
            } else {
                resultsContent
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder
    private var browseContent: some View {
        SectionHeading("Browse")
        NavigationLink(value: AppRoute.allPackages) {
            HStack(spacing: 12) {
                Stev3BrandTile(systemImage: "square.grid.2x2.fill", size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text("All Packages")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.white)
                    Text("\(store.catalog.uniquePackageCount) packages in \(store.sources.filter(\.isEnabled).count) enabled sources")
                        .font(.system(size: 12, weight: .regular, design: .rounded))
                        .foregroundStyle(Palette.steel)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Stev3Chevron()
            }
            .padding(12)
            .stev3Panel(cornerRadius: 16)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)

        SectionHeading("Sections", trailing: "\(store.catalog.sections.count)")
        if store.catalog.sections.isEmpty {
            Stev3EmptyState(
                systemImage: "shippingbox",
                title: store.isRefreshingAll ? "Refreshing…" : "No Packages Yet",
                message: store.isRefreshingAll
                    ? "Sydia is downloading and verifying repository indexes."
                    : "Refresh your sources from the Sources tab to browse packages by section."
            )
        } else {
            VStack(spacing: 8) {
                ForEach(store.catalog.sections) { section in
                    NavigationLink(value: AppRoute.section(section.name)) {
                        HStack(spacing: 10) {
                            Text(section.name)
                                .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(Palette.white)
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            Text("\(section.count)")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(Palette.steel)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Palette.graphite.opacity(0.8)))
                            Stev3Chevron()
                        }
                        .padding(.horizontal, 13)
                        .frame(height: 46)
                        .stev3Panel(cornerRadius: 14)
                        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private var resultsContent: some View {
        let results = store.catalog.search(trimmedQuery)
        if results.isEmpty {
            Stev3EmptyState(
                systemImage: "magnifyingglass",
                title: "No Results",
                message: "Nothing matches “\(trimmedQuery)”. Try a package name, a word from the description, a section or a tag."
            )
        } else {
            SectionHeading("Results", trailing: "\(results.count) \(results.count == 1 ? "match" : "matches")")
            VStack(spacing: 10) {
                ForEach(results) { record in
                    NavigationLink(value: AppRoute.package(name: record.name)) {
                        PackageCard(record: record, showSection: true)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// Pushed list of every package in a section.
struct SectionPackagesView: View {
    @Environment(SydiaStore.self) private var store
    let section: String

    private var packages: [PackageRecord] {
        store.catalog.packages(inSection: section)
    }

    var body: some View {
        ZStack {
            Stev3Background()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeading("Section", trailing: "\(packages.count) packages")
                    if packages.isEmpty {
                        Stev3EmptyState(
                            systemImage: "shippingbox",
                            title: "No Packages",
                            message: "This section has no packages right now."
                        )
                    } else {
                        VStack(spacing: 10) {
                            ForEach(packages) { record in
                                NavigationLink(value: AppRoute.package(name: record.name)) {
                                    PackageCard(record: record)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle(section)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.ink, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }
}

/// Pushed list of every known package with a local name filter.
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
        ZStack {
            Stev3Background()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    SydiaSearchField(text: $query, prompt: "Filter by name")
                    SectionHeading("All Packages", trailing: "\(packages.count)")
                    if packages.isEmpty {
                        Stev3EmptyState(
                            systemImage: "shippingbox",
                            title: "No Packages",
                            message: "No package matches the current filter."
                        )
                    } else {
                        VStack(spacing: 10) {
                            ForEach(packages) { record in
                                NavigationLink(value: AppRoute.package(name: record.name)) {
                                    PackageCard(record: record, showSection: true)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("All Packages")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.ink, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }
}
