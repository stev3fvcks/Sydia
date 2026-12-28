import SwiftUI
import SydiaCore

struct SettingsView: View {
    @Environment(SydiaStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var showResetConfirmation = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Refresh on Launch", isOn: Binding(
                        get: { store.refreshOnLaunch },
                        set: { store.setRefreshOnLaunch($0) }
                    ))
                    Button("Reset Default Sources") {
                        showResetConfirmation = true
                    }
                } header: {
                    Text("Repositories")
                } footer: {
                    Text("Default sources: Chariz, Havoc, ElleKit and Procursus. Reset restores them and drops custom sources; installed packages and changes history are kept.")
                }

                Section {
                    LabeledContent("Backend", value: store.installerName)
                    LabeledContent("Mode", value: store.installerIsSimulated ? "Simulation" : "System (dpkg)")
                    Text(backendExplanation)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Installation")
                }

                Section("Storage") {
                    LabeledContent("Sources", value: "\(store.sources.count)")
                    LabeledContent("Known Packages", value: "\(store.catalog.uniquePackageCount)")
                    LabeledContent("Installed", value: "\(store.installed.count)")
                    LabeledContent("Index Cache", value: formattedByteCount(store.cacheBytes))
                    LabeledContent("Change Entries", value: "\(store.changeLog.count)")
                }

                Section {
                    LabeledContent("Version", value: appVersionString())
                    Link(destination: URL(string: "https://github.com/stev3fvcks/Sydia")!) {
                        Label("Sydia on GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    Link(destination: URL(string: "https://github.com/stev3fvcks/sydia-server")!) {
                        Label("sydia-server on GitHub", systemImage: "server.rack")
                    }
                    Link(destination: URL(string: "https://github.com/stev3fvcks/sydia-package-template")!) {
                        Label("sydia-package-template on GitHub", systemImage: "shippingbox.and.arrow.backward")
                    }
                } header: {
                    Text("About")
                } footer: {
                    Text("Sydia is free software, licensed under the GNU GPL v3 or later. Making the jailbreak community AI and modern open-source software development ready.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Reset Default Sources?", isPresented: $showResetConfirmation) {
                Button("Reset", role: .destructive) {
                    Task { await store.resetDefaultSources() }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This replaces your source list with the built-in repositories. Installed packages and the changes history are kept.")
            }
        }
    }

    private var backendExplanation: String {
        if store.installerIsSimulated {
            return "No dpkg binary was found on this device (expected on stock iOS and the Simulator), so Sydia uses its simulation backend. Installing, upgrading and removing packages updates Sydia's own installed registry only; no system files are modified."
        }
        return "A dpkg binary was found on this device. Sydia downloads and verifies each .deb checksum and runs dpkg for every planned operation. This backend is experimental and requires a jailbroken device where dpkg is reachable by the app."
    }
}
