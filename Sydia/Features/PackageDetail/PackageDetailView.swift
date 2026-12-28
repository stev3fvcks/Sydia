import SwiftUI
import Stev3UI
import SydiaCore
import SafariServices

struct PackageDetailView: View {
    @Environment(SydiaStore.self) private var store
    @Environment(\.openURL) private var openURL
    let packageName: String
    @State private var showingDepiction = false

    private var installed: InstalledPackage? { store.installedRecord(named: packageName) }
    private var candidate: PackageRecord? { store.catalog.best(named: packageName) }
    private var record: PackageRecord? { candidate ?? installed?.record }

    private var depictionURL: URL? {
        guard let string = record?.depiction ?? record?.sileoDepiction,
              let url = URL(string: string),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http"
        else { return nil }
        return url
    }

    private var homepageURL: URL? {
        guard let homepage = record?.homepage,
              let url = URL(string: homepage),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http"
        else { return nil }
        return url
    }

    var body: some View {
        ZStack {
            Stev3Background()
            if let record {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        header(record)
                        if installed != nil {
                            installedSection
                        }
                        actionsSection(record)
                        dependenciesSection(record)
                        detailsSection(record)
                        if let longDescription = record.longDescription {
                            SectionHeading("Description")
                            SydiaInfoPanel {
                                Text(longDescription)
                                    .font(.system(size: 14, weight: .regular, design: .rounded))
                                    .foregroundStyle(Palette.silver)
                                    .lineSpacing(3)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        linksSection(record)
                        if let source = store.sourceName(for: record) {
                            SectionHeading("Source")
                            SydiaInfoPanel {
                                Stev3LabeledRow("Repository", value: source)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 36)
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                }
            } else {
                Stev3EmptyState(
                    systemImage: "shippingbox",
                    title: "Package Unavailable",
                    message: "No enabled source publishes this package anymore."
                )
                .padding(16)
            }
        }
        .navigationTitle(record?.title ?? packageName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Palette.ink, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .sheet(isPresented: $showingDepiction) {
            if let depictionURL {
                SafariView(url: depictionURL).ignoresSafeArea()
            }
        }
    }

    // MARK: - Header

    private func header(_ record: PackageRecord) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 14) {
                PackageIcon(record: record, size: 66)
                VStack(alignment: .leading, spacing: 4) {
                    Text(record.title)
                        .font(.system(size: 21, weight: .heavy, design: .rounded))
                        .foregroundStyle(Palette.white)
                        .lineLimit(2)
                    Text(record.name)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(Palette.steel)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    HStack(spacing: 6) {
                        Stev3Tag("v\(record.versionString)", color: SydiaBrand.accent)
                        Stev3Tag(record.sectionName, color: Palette.silver)
                        if record.isEssential {
                            Stev3Tag("Essential", color: Palette.warning)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            if !record.synopsis.isEmpty {
                Text(record.synopsis)
                    .font(.system(size: 14.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.silver)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .stev3Panel(cornerRadius: 20)
    }

    // MARK: - Installed state

    @ViewBuilder
    private var installedSection: some View {
        if let installed {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeading("Installed")
                SydiaInfoPanel {
                    Stev3LabeledRow("Installed Version", value: installed.record.versionString, monospaced: true)
                    PanelDivider()
                    Stev3LabeledRow("Installed On", value: installed.installedAt.formatted(date: .abbreviated, time: .omitted))
                    if let candidate, candidate.version > installed.record.version {
                        PanelDivider()
                        statusNote("Version \(candidate.versionString) is available.", color: SydiaBrand.accent, symbol: "arrow.up.circle.fill")
                    } else if let candidate, candidate.version < installed.record.version {
                        PanelDivider()
                        statusNote("The catalog offers an older version (\(candidate.versionString)).", color: Palette.warning, symbol: "arrow.down.circle.fill")
                    } else if candidate == nil {
                        PanelDivider()
                        statusNote("No longer published by any enabled source.", color: Palette.warning, symbol: "exclamationmark.triangle.fill")
                    }
                }
            }
        }
    }

    private func statusNote(_ text: String, color: Color, symbol: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
            Text(text)
                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(color)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Actions

    @ViewBuilder
    private func actionsSection(_ record: PackageRecord) -> some View {
        VStack(spacing: 10) {
            if let queued = store.queuedAction(for: record.name) {
                Button {
                    Haptic.tap()
                    store.toggleQueue(name: record.name, action: queued)
                } label: {
                    Label("Queued: \(queueTitle(queued)) — Tap to Remove", systemImage: "checkmark.circle.fill")
                }
                .buttonStyle(Stev3SecondaryButtonStyle(height: 50))
            } else if let candidate {
                if let installed {
                    if candidate.version > installed.record.version {
                        primaryButton("Upgrade to \(candidate.versionString)", systemImage: "arrow.up.circle.fill") {
                            store.toggleQueue(name: record.name, action: .upgrade)
                        }
                    } else if candidate.version < installed.record.version {
                        primaryButton("Downgrade to \(candidate.versionString)", systemImage: "arrow.down.circle.fill") {
                            store.toggleQueue(name: record.name, action: .install)
                        }
                    } else {
                        primaryButton("Reinstall", systemImage: "arrow.clockwise") {
                            store.toggleQueue(name: record.name, action: .reinstall)
                        }
                    }
                } else {
                    primaryButton("Get", systemImage: "arrow.down.circle.fill") {
                        store.toggleQueue(name: record.name, action: .install)
                    }
                }
            } else {
                Text("This package cannot be installed because no enabled source publishes it.")
                    .font(.system(size: 12.5, weight: .regular, design: .rounded))
                    .foregroundStyle(Palette.steel)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if installed != nil, store.queuedAction(for: record.name) != .remove {
                Button(role: .destructive) {
                    Haptic.tap()
                    store.toggleQueue(name: record.name, action: .remove)
                } label: {
                    Label("Queue Removal", systemImage: "trash")
                }
                .buttonStyle(Stev3SecondaryButtonStyle(height: 46, isDestructive: true))
            }

            if let queued = store.queuedAction(for: record.name) {
                Text("\(queueTitle(queued)) is waiting in the Queue tab. Dependencies and conflicts are resolved when you confirm.")
                    .font(.system(size: 12, weight: .regular, design: .rounded))
                    .foregroundStyle(Palette.smoke)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            }
        }
    }

    private func primaryButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptic.tap()
            action()
        } label: {
            Label(title, systemImage: systemImage)
        }
        .buttonStyle(Stev3PrimaryButtonStyle())
    }

    private func queueTitle(_ action: QueueAction) -> String {
        switch action {
        case .install: return "Install"
        case .remove: return "Removal"
        case .upgrade: return "Upgrade"
        case .reinstall: return "Reinstall"
        }
    }

    // MARK: - Dependencies

    @ViewBuilder
    private func dependenciesSection(_ record: PackageRecord) -> some View {
        if !record.requiredDependencies.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeading("Dependencies", trailing: "\(record.requiredDependencies.count)")
                SydiaInfoPanel {
                    ForEach(Array(record.requiredDependencies.enumerated()), id: \.offset) { index, dependency in
                        if index > 0 { PanelDivider() }
                        dependencyRow(dependency)
                    }
                }
            }
        }
        if !record.recommends.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeading("Recommended")
                SydiaInfoPanel {
                    ForEach(Array(record.recommends.enumerated()), id: \.offset) { index, dependency in
                        if index > 0 { PanelDivider() }
                        dependencyRow(dependency)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func dependencyRow(_ dependency: Dependency) -> some View {
        let status = status(for: dependency)
        let row = HStack(spacing: 9) {
            Image(systemName: status.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(status.color)
            Text(dependency.description)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(Palette.white)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        if let destination = destinationName(for: dependency) {
            NavigationLink(value: AppRoute.package(name: destination)) {
                HStack(spacing: 8) {
                    row
                    Stev3Chevron()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            row
        }
    }

    private func status(for dependency: Dependency) -> DependencyStatus {
        var available = false
        for alternative in dependency.alternatives {
            let single = Dependency(alternatives: [alternative])
            if store.installed.satisfies(single) { return .installed }
            if store.catalog.bestCandidate(matching: alternative) != nil { available = true }
        }
        return available ? .available : .missing
    }

    private func destinationName(for dependency: Dependency) -> String? {
        for alternative in dependency.alternatives {
            let single = Dependency(alternatives: [alternative])
            if let installedMatch = store.installed.satisfying(single).first {
                return installedMatch.name
            }
            if let match = store.catalog.bestCandidate(matching: alternative) {
                return match.name
            }
        }
        return nil
    }

    // MARK: - Details

    @ViewBuilder
    private func detailsSection(_ record: PackageRecord) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading("Details")
            SydiaInfoPanel {
                Stev3LabeledRow("Version", value: record.versionString, monospaced: true)
                PanelDivider()
                Stev3LabeledRow("Package", value: record.name, monospaced: true)
                PanelDivider()
                Stev3LabeledRow("Architecture", value: record.architecture, monospaced: true)
                PanelDivider()
                Stev3LabeledRow("Section", value: record.sectionName)
                if let maintainer = record.maintainer {
                    PanelDivider()
                    Stev3LabeledRow("Maintainer", value: maintainer)
                }
                if let author = record.author {
                    PanelDivider()
                    Stev3LabeledRow("Author", value: author)
                }
                PanelDivider()
                Stev3LabeledRow("Download Size", value: formattedByteCount(record.downloadSize))
                PanelDivider()
                Stev3LabeledRow("Installed Size", value: formattedInstalledSize(kib: record.installedSizeKiB))
                if !record.provides.isEmpty {
                    PanelDivider()
                    Stev3LabeledRow("Provides", value: record.provides.map(\.description).joined(separator: ", "), monospaced: true)
                }
                if !record.conflicts.isEmpty {
                    PanelDivider()
                    Stev3LabeledRow("Conflicts", value: record.conflicts.map(\.description).joined(separator: ", "), monospaced: true, valueColor: Palette.warning)
                }
                if !record.replaces.isEmpty {
                    PanelDivider()
                    Stev3LabeledRow("Replaces", value: record.replaces.map(\.description).joined(separator: ", "), monospaced: true)
                }
                if !record.tags.isEmpty {
                    PanelDivider()
                    Stev3LabeledRow("Tags", value: record.tags.joined(separator: " · "), monospaced: true)
                }
            }
        }
    }

    // MARK: - Links

    @ViewBuilder
    private func linksSection(_ record: PackageRecord) -> some View {
        if depictionURL != nil || homepageURL != nil {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeading("Links")
                HStack(spacing: 10) {
                    if depictionURL != nil {
                        Stev3SmallButton(title: "Open Depiction", systemImage: "safari") {
                            showingDepiction = true
                        }
                    }
                    if let homepageURL {
                        Stev3SmallButton(title: "Homepage", systemImage: "globe") {
                            openURL(homepageURL)
                        }
                    }
                }
            }
        }
    }
}

/// Presents a web page inside the app for package depictions.
struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = SFSafariViewController(url: url)
        controller.preferredControlTintColor = UIColor(red: 0.50, green: 0.38, blue: 0.98, alpha: 1)
        return controller
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
