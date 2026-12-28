import SwiftUI
import SydiaCore

struct SourcesView: View {
    @Environment(SydiaStore.self) private var store
    @State private var showingAdd = false
    @State private var showingSettings = false

    var body: some View {
        List {
            if store.isRefreshingAll {
                Section {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Refreshing repositories…")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                ForEach(store.sources) { source in
                    NavigationLink(value: AppRoute.source(source.id)) {
                        SourceRow(source: source)
                    }
                    .swipeActions(edge: .leading) {
                        Button {
                            Task { await store.setSourceEnabled(id: source.id, enabled: !source.isEnabled) }
                        } label: {
                            Label(source.isEnabled ? "Disable" : "Enable", systemImage: source.isEnabled ? "pause.circle" : "play.circle")
                        }
                        .tint(source.isEnabled ? .orange : .green)
                    }
                }
                .onDelete { offsets in
                    let ids = offsets.map { store.sources[$0].id }
                    Task {
                        for id in ids {
                            await store.removeSource(id: id)
                        }
                    }
                }
            } header: {
                Text("Repositories")
            } footer: {
                Text("Pull down to refresh every enabled repository. When a repository publishes a Release file, Sydia verifies each index against its checksum before using it.")
            }
        }
        .navigationTitle("Sources")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    showingSettings = true
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingAdd = true
                } label: {
                    Label("Add Source", systemImage: "plus")
                }
            }
        }
        .refreshable {
            await store.refreshAll()
        }
        .sheet(isPresented: $showingAdd) {
            AddSourceView()
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
    }
}

struct SourceRow: View {
    @Environment(SydiaStore.self) private var store
    let source: RepositorySource

    var body: some View {
        HStack(spacing: 12) {
            SourceAvatar(source: source)
            VStack(alignment: .leading, spacing: 2) {
                Text(store.displayName(for: source))
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(subtitleLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                statusLine
            }
            Spacer(minLength: 0)
            if store.refreshingSourceIDs.contains(source.id) {
                ProgressView()
            } else if !source.isEnabled {
                Image(systemName: "pause.circle.fill")
                    .foregroundStyle(.tertiary)
                    .accessibilityLabel("Disabled")
            } else if store.refreshErrors[source.id] != nil {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("Refresh failed")
            }
        }
        .padding(.vertical, 2)
    }

    private var subtitleLine: String {
        if source.isFlat { return "\(source.displayURI)/" }
        return "\(source.displayURI)/ \(source.suite) · \(source.components.joined(separator: " "))"
    }

    @ViewBuilder
    private var statusLine: some View {
        if let error = store.refreshErrors[source.id] {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.red)
                .lineLimit(2)
        } else if !source.isEnabled {
            Text("Disabled — enable it to include its packages")
                .font(.caption)
                .foregroundStyle(.tertiary)
        } else if let count = store.recordCounts[source.id] {
            Text("\(count) \(count == 1 ? "package" : "packages")")
                .font(.caption)
                .foregroundStyle(.tertiary)
        } else {
            Text("Not refreshed yet")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }
}
