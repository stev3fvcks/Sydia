import SwiftUI
import SydiaCore
import SafariServices

struct PackageDetailView: View {
    @Environment(SydiaStore.self) private var store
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

    var body: some View {
        Group {
            if let record {
                List {
                    Section {
                        header(record)
                    }
                    if installed != nil {
                        installedSection
                    }
                    actionsSection(record)
                    dependenciesSection(record)
                    detailsSection(record)
                    if let longDescription = record.longDescription {
                        Section("Description") {
                            Text(longDescription)
                                .font(.subheadline)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if depictionURL != nil || record.homepage != nil {
                        linksSection(record)
                    }
                    if let source = store.sourceName(for: record) {
                        Section("Source") {
                            LabeledContent("Repository", value: source)
                        }
                    }
                }
            } else {
                ContentUnavailableView(
                    "Package Unavailable",
                    systemImage: "shippingbox",
                    description: Text("No enabled source publishes this package anymore.")
                )
            }
        }
        .navigationTitle(record?.title ?? packageName)
        .navigationBarTitleDisplayMode(.inline)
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
                PackageIcon(record: record, size: 64)
                VStack(alignment: .leading, spacing: 3) {
                    Text(record.title)
                        .font(.title3.bold())
                    Text(record.name)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    HStack(spacing: 5) {
                        Text("Version \(record.versionString)")
                        Text("·")
                        Text(record.sectionName)
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            if !record.synopsis.isEmpty {
                Text(record.synopsis)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: - Installed state

    @ViewBuilder
    private var installedSection: some View {
        if let installed {
            Section {
                LabeledContent("Installed Version", value: installed.record.versionString)
                LabeledContent("Installed On", value: installed.installedAt.formatted(date: .abbreviated, time: .omitted))
                if let candidate, candidate.version > installed.record.version {
                    Label("Version \(candidate.versionString) is available.", systemImage: "arrow.up.circle.fill")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.blue)
                } else if let candidate, candidate.version < installed.record.version {
                    Label("The catalog offers an older version (\(candidate.versionString)).", systemImage: "arrow.down.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                } else if candidate == nil {
                    Label("No longer published by any enabled source.", systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            } header: {
                Text("Installed")
            }
        }
    }

    // MARK: - Actions

    @ViewBuilder
    private func actionsSection(_ record: PackageRecord) -> some View {
        Section {
            if let queued = store.queuedAction(for: record.name) {
                Button {
                    store.toggleQueue(name: record.name, action: queued)
                } label: {
                    Label("Queued: \(queueTitle(queued)) — Tap to Remove", systemImage: "checkmark.circle.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            } else if let candidate {
                if let installed {
                    if candidate.version > installed.record.version {
                        prominentButton("Upgrade to \(candidate.versionString)", systemImage: "arrow.up.circle.fill") {
                            store.toggleQueue(name: record.name, action: .upgrade)
                        }
                    } else if candidate.version < installed.record.version {
                        prominentButton("Downgrade to \(candidate.versionString)", systemImage: "arrow.down.circle.fill") {
                            store.toggleQueue(name: record.name, action: .install)
                        }
                    } else {
                        prominentButton("Reinstall", systemImage: "arrow.clockwise") {
                            store.toggleQueue(name: record.name, action: .reinstall)
                        }
                    }
                } else {
                    prominentButton("Get", systemImage: "arrow.down.circle.fill") {
                        store.toggleQueue(name: record.name, action: .install)
                    }
                }
            } else {
                Text("This package cannot be installed because no enabled source publishes it.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if installed != nil, store.queuedAction(for: record.name) != .remove {
                Button(role: .destructive) {
                    store.toggleQueue(name: record.name, action: .remove)
                } label: {
                    Label("Queue Removal", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 2)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
        } footer: {
            if let queued = store.queuedAction(for: record.name) {
                Text("\(queueTitle(queued)) is waiting in the Queue tab. Dependencies and conflicts are resolved when you confirm.")
            }
        }
    }

    private func prominentButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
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
            Section("Dependencies") {
                ForEach(record.requiredDependencies, id: \.self) { dependency in
                    dependencyRow(dependency)
                }
            }
        }
        if !record.recommends.isEmpty {
            Section("Recommended") {
                ForEach(record.recommends, id: \.self) { dependency in
                    dependencyRow(dependency)
                }
            }
        }
    }

    @ViewBuilder
    private func dependencyRow(_ dependency: Dependency) -> some View {
        let status = status(for: dependency)
        let row = HStack(spacing: 8) {
            Image(systemName: status.symbol)
                .foregroundStyle(status.color)
            Text(dependency.description)
                .font(.subheadline)
            Spacer(minLength: 0)
        }
        if let destination = destinationName(for: dependency) {
            NavigationLink(value: AppRoute.package(name: destination)) {
                row
            }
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
        Section("Details") {
            LabeledContent("Version", value: record.versionString)
            LabeledContent("Package", value: record.name)
            LabeledContent("Architecture", value: record.architecture)
            LabeledContent("Section", value: record.sectionName)
            if let maintainer = record.maintainer {
                LabeledContent("Maintainer", value: maintainer)
            }
            if let author = record.author {
                LabeledContent("Author", value: author)
            }
            LabeledContent("Download Size", value: formattedByteCount(record.downloadSize))
            LabeledContent("Installed Size", value: formattedInstalledSize(kib: record.installedSizeKiB))
            if !record.provides.isEmpty {
                LabeledContent("Provides", value: record.provides.map(\.description).joined(separator: ", "))
            }
            if !record.conflicts.isEmpty {
                LabeledContent("Conflicts", value: record.conflicts.map(\.description).joined(separator: ", "))
            }
            if !record.replaces.isEmpty {
                LabeledContent("Replaces", value: record.replaces.map(\.description).joined(separator: ", "))
            }
            if !record.tags.isEmpty {
                LabeledContent("Tags", value: record.tags.joined(separator: " · "))
            }
        }
    }

    @ViewBuilder
    private func linksSection(_ record: PackageRecord) -> some View {
        Section("Links") {
            if depictionURL != nil {
                Button {
                    showingDepiction = true
                } label: {
                    Label("Open Depiction", systemImage: "safari")
                }
            }
            if let homepage = record.homepage, let url = URL(string: homepage),
               let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" {
                Link(destination: url) {
                    Label("Homepage", systemImage: "globe")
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
        controller.preferredControlTintColor = .systemIndigo
        return controller
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
