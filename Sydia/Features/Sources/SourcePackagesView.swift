import SwiftUI
import Stev3UI
import SydiaCore

/// Detail screen for one repository: release metadata, actions and its packages.
struct SourcePackagesView: View {
    @Environment(SydiaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let sourceID: UUID
    @State private var showRemoveConfirmation = false

    private var source: RepositorySource? {
        store.sources.first { $0.id == sourceID }
    }

    var body: some View {
        ZStack {
            Stev3Background()
            if let source {
                content(for: source)
            } else {
                Stev3EmptyState(
                    systemImage: "shippingbox",
                    title: "Source Removed",
                    message: "This repository is no longer in your source list."
                )
                .padding(16)
            }
        }
        .navigationTitle(source.map { store.displayName(for: $0) } ?? "Source")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.ink, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .alert("Remove Source?", isPresented: $showRemoveConfirmation) {
            Button("Remove", role: .destructive) {
                Task {
                    await store.removeSource(id: sourceID)
                    dismiss()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the repository and its cached index from Sydia. Installed packages are kept.")
        }
    }

    @ViewBuilder
    private func content(for source: RepositorySource) -> some View {
        let packages = store.packages(in: sourceID)
        let release = store.releases[sourceID]
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                // Identity panel
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        SourceAvatar(source: source, size: 52)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(store.displayName(for: source))
                                .font(.system(size: 20, weight: .heavy, design: .rounded))
                                .foregroundStyle(Palette.white)
                                .lineLimit(1)
                            Text(source.uri)
                                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(Palette.steel)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .textSelection(.enabled)
                        }
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 6) {
                        Stev3Tag(source.isFlat ? "Flat" : "Dists", color: SydiaBrand.accent)
                        if !source.isFlat {
                            Stev3Tag(source.suite, color: Palette.silver)
                        }
                        if !source.isEnabled {
                            Stev3Tag("Disabled", color: Palette.steel)
                        }
                        if let count = store.recordCounts[source.id] {
                            Stev3Tag("\(count) pkgs", color: Palette.steel)
                        }
                    }
                    if let error = store.refreshErrors[source.id] {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(Palette.danger)
                            Text(error)
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(Palette.danger)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    HStack(spacing: 10) {
                        Stev3SmallButton(title: store.refreshingSourceIDs.contains(source.id) ? "Refreshing" : "Refresh", systemImage: "arrow.clockwise") {
                            Task { await store.refresh(source) }
                        }
                        Stev3SmallButton(title: source.isEnabled ? "Disable" : "Enable", systemImage: source.isEnabled ? "pause.circle" : "play.circle") {
                            Task { await store.setSourceEnabled(id: source.id, enabled: !source.isEnabled) }
                        }
                        Stev3SmallButton(title: "Remove", systemImage: "trash") {
                            showRemoveConfirmation = true
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .stev3Panel(cornerRadius: 18)

                SectionHeading("Release")
                SydiaInfoPanel {
                    if let release {
                        panelRow("Origin", release.origin ?? "—")
                        PanelDivider()
                        if let suite = release.suite {
                            panelRow("Suite", suite)
                            PanelDivider()
                        }
                        if let codename = release.codename {
                            panelRow("Codename", codename)
                            PanelDivider()
                        }
                        if !release.architectures.isEmpty {
                            panelRow("Architectures", release.architectures.joined(separator: ", "), monospaced: true, wraps: true)
                            PanelDivider()
                        }
                        if !release.components.isEmpty {
                            panelRow("Components", release.components.joined(separator: ", "), monospaced: true, wraps: true)
                            PanelDivider()
                        }
                        if let date = release.date {
                            panelRow("Released", date.formatted(date: .abbreviated, time: .shortened))
                        } else {
                            panelRow("Format", source.isFlat ? "Flat repository" : "Distribution repository")
                        }
                    } else {
                        panelRow("Format", source.isFlat ? "Flat repository" : "Distribution repository")
                        if !source.isFlat {
                            PanelDivider()
                            panelRow("Suite", source.suite)
                            PanelDivider()
                            panelRow("Components", source.components.isEmpty ? "main" : source.components.joined(separator: " "))
                        }
                        PanelDivider()
                        panelRow("Release file", "Not published")
                    }
                }

                SectionHeading("Packages", trailing: "\(packages.count)")
                if packages.isEmpty {
                    Stev3EmptyState(
                        systemImage: "shippingbox",
                        title: "No Packages",
                        message: source.isEnabled
                            ? "No packages are available yet. Pull to refresh."
                            : "This source is disabled. Enable it to load its packages."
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
        .refreshable {
            await store.refresh(source)
        }
    }

    private func panelRow(_ label: String, _ value: String, monospaced: Bool = false, wraps: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .font(.system(size: 13.5, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.steel)
            Spacer(minLength: 8)
            Text(value)
                .font(monospaced ? .system(size: 11, weight: .medium, design: .monospaced) : .system(size: 13.5, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.white)
                .multilineTextAlignment(.trailing)
                .lineLimit(wraps ? 3 : 1)
        }
    }
}
