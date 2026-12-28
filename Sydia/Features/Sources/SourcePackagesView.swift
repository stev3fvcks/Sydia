import SwiftUI
import SydiaCore

/// Detail screen for one repository: release metadata, health and its packages.
struct SourcePackagesView: View {
    @Environment(SydiaStore.self) private var store
    let sourceID: UUID

    private var source: RepositorySource? {
        store.sources.first { $0.id == sourceID }
    }

    var body: some View {
        Group {
            if let source {
                content(for: source)
            } else {
                ContentUnavailableView("Source Removed", systemImage: "shippingbox", description: Text("This repository is no longer in your source list."))
            }
        }
        .navigationTitle(source.map { store.displayName(for: $0) } ?? "Source")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func content(for source: RepositorySource) -> some View {
        let packages = store.packages(in: sourceID)
        let release = store.releases[sourceID]
        List {
            Section {
                HStack(spacing: 12) {
                    SourceAvatar(source: source, size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.displayName(for: source)).font(.headline)
                        Text(source.uri).font(.caption).foregroundStyle(.secondary).lineLimit(1).textSelection(.enabled)
                    }
                    Spacer(minLength: 0)
                    if store.refreshingSourceIDs.contains(source.id) {
                        ProgressView()
                    }
                }
                if let release {
                    LabeledContent("Origin", value: release.origin ?? "—")
                    if let suite = release.suite { LabeledContent("Suite", value: suite) }
                    if let codename = release.codename { LabeledContent("Codename", value: codename) }
                    if !release.architectures.isEmpty {
                        LabeledContent("Architectures", value: release.architectures.joined(separator: ", "))
                    }
                    if !release.components.isEmpty {
                        LabeledContent("Components", value: release.components.joined(separator: ", "))
                    }
                    if let date = release.date {
                        LabeledContent("Released", value: date.formatted(date: .abbreviated, time: .shortened))
                    }
                } else {
                    LabeledContent("Format", value: source.isFlat ? "Flat repository" : "Distribution repository")
                    if !source.isFlat {
                        LabeledContent("Suite", value: source.suite)
                        LabeledContent("Components", value: source.components.joined(separator: " "))
                    }
                }
                if let error = store.refreshErrors[source.id] {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            } header: {
                Text("Repository")
            }

            Section {
                ForEach(packages) { record in
                    NavigationLink(value: AppRoute.package(name: record.name)) {
                        PackageRow(record: record, showSection: true)
                    }
                }
            } header: {
                Text("Packages")
            } footer: {
                if packages.isEmpty {
                    Text(source.isEnabled ? "No packages are available. Pull to refresh." : "This source is disabled. Enable it from the menu to load its packages.")
                }
            }
        }
        .refreshable {
            await store.refresh(source)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        Task { await store.refresh(source) }
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    Button {
                        Task { await store.setSourceEnabled(id: source.id, enabled: !source.isEnabled) }
                    } label: {
                        Label(source.isEnabled ? "Disable Source" : "Enable Source", systemImage: source.isEnabled ? "pause.circle" : "play.circle")
                    }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
            }
        }
    }
}
