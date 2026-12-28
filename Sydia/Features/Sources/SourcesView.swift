import SwiftUI
import Stev3UI
import SydiaCore

struct SourcesView: View {
    @Environment(SydiaStore.self) private var store
    var onShowChanges: (() -> Void)? = nil
    @State private var showingAdd = false
    @State private var showingSettings = false

    private var subtitle: String {
        let packages = store.catalog.uniquePackageCount
        return "\(store.sources.count) sources · \(packages) packages"
    }

    var body: some View {
        @Bindable var store = store
        SydiaScreen(onRefresh: { await store.refreshAll() }) {
            SydiaRootHeader(title: "Sources", subtitle: subtitle) {
                HStack(spacing: 8) {
                    if let onShowChanges {
                        Stev3IconButton(systemImage: "clock.arrow.circlepath", accessibilityLabel: "Changes") {
                            onShowChanges()
                        }
                    }
                    Stev3IconButton(systemImage: "gearshape.fill", accessibilityLabel: "Settings") {
                        showingSettings = true
                    }
                    Stev3IconButton(systemImage: "plus", accessibilityLabel: "Add Source", tint: Palette.white) {
                        showingAdd = true
                    }
                }
            }

            if store.isRefreshingAll {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(SydiaBrand.accent)
                    Text("REFRESHING REPOSITORIES")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .tracking(1.2)
                        .foregroundStyle(Palette.silver)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .frame(height: 40)
                .stev3Panel(cornerRadius: 12)
            }

            SectionHeading("Repositories", trailing: "\(store.sources.count)")

            if store.sources.isEmpty {
                Stev3EmptyState(
                    systemImage: "shippingbox",
                    title: "No Sources",
                    message: "Add an APT repository with the + button, or restore the built-in sources from Settings."
                )
            } else {
                VStack(spacing: 10) {
                    ForEach(store.sources) { source in
                        NavigationLink(value: AppRoute.source(source.id)) {
                            SourceCard(source: source)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                Task { await store.setSourceEnabled(id: source.id, enabled: !source.isEnabled) }
                            } label: {
                                Label(source.isEnabled ? "Disable Source" : "Enable Source", systemImage: source.isEnabled ? "pause.circle" : "play.circle")
                            }
                            Button(role: .destructive) {
                                Task { await store.removeSource(id: source.id) }
                            } label: {
                                Label("Delete Source", systemImage: "trash")
                            }
                        }
                    }
                }
            }

            Text("Pull down to refresh every enabled repository. When a repository publishes a Release file, Sydia verifies each index against its checksum before using it. Remote repositories must use HTTPS.")
                .font(.system(size: 12, weight: .regular, design: .rounded))
                .foregroundStyle(Palette.smoke)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
                .padding(.top, 2)
        }
        .sheet(item: $store.pendingSourceAddition, onDismiss: {
            store.cancelPendingSourceAddition()
        }) { source in
            AddSourceConfirmView(source: source)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showingAdd) {
            AddSourceView()
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
    }
}

struct SourceCard: View {
    @Environment(SydiaStore.self) private var store
    let source: RepositorySource

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            SourceAvatar(source: source, size: 46)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(store.displayName(for: source))
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.white)
                        .lineLimit(1)
                    if !source.isEnabled {
                        Stev3Tag("Disabled", color: Palette.steel)
                    }
                }
                Text(subtitleLine)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(Palette.steel)
                    .lineLimit(1)
                statusLine
            }
            Spacer(minLength: 0)
            if store.refreshingSourceIDs.contains(source.id) {
                Stev3ProgressRing(progress: nil, size: 20, lineWidth: 2, showsGlow: false)
            } else if store.refreshErrors[source.id] != nil {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.warning)
                    .accessibilityLabel("Refresh failed")
            } else {
                Stev3Chevron()
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .stev3Panel(cornerRadius: 16)
        .opacity(source.isEnabled ? 1 : 0.62)
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var subtitleLine: String {
        if source.isFlat { return "\(source.displayURI)/" }
        return "\(source.displayURI)/ \(source.suite) · \(source.components.joined(separator: " "))"
    }

    @ViewBuilder
    private var statusLine: some View {
        if let error = store.refreshErrors[source.id] {
            Text(error)
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.danger)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
        } else if !source.isEnabled {
            Text("Not loaded")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.smoke)
        } else if let count = store.recordCounts[source.id] {
            Text("\(count) \(count == 1 ? "package" : "packages")")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.silver)
        } else {
            Text("Not refreshed yet")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.smoke)
        }
    }
}
