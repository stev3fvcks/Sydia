import SwiftUI
import Stev3UI
import SydiaCore

enum AppTab: Hashable {
    case sources
    case changes
    case installed
    case search
    case queue
}

/// Navigation routes shared by every tab.
enum AppRoute: Hashable {
    case package(name: String)
    case section(String)
    case source(UUID)
    case allPackages
}

struct RootView: View {
    @Environment(SydiaStore.self) private var store
    @State private var selectedTab: AppTab = .sources
    @State private var sourcesPath: [AppRoute] = []
    @State private var changesPath: [AppRoute] = []
    @State private var installedPath: [AppRoute] = []
    @State private var searchPath: [AppRoute] = []
    @State private var queuePath: [AppRoute] = []

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Sources", systemImage: "shippingbox.fill", value: AppTab.sources) {
                NavigationStack(path: $sourcesPath) { SourcesView().appDestinations() }
            }
            Tab("Changes", systemImage: "clock.arrow.circlepath", value: AppTab.changes) {
                NavigationStack(path: $changesPath) { ChangesView().appDestinations() }
            }
            Tab("Installed", systemImage: "square.stack.3d.up.fill", value: AppTab.installed) {
                NavigationStack(path: $installedPath) { InstalledView().appDestinations() }
            }
            Tab("Search", systemImage: "magnifyingglass", value: AppTab.search) {
                NavigationStack(path: $searchPath) { SearchView().appDestinations() }
            }
            Tab("Queue", systemImage: "arrow.down.circle.fill", value: AppTab.queue) {
                NavigationStack(path: $queuePath) { QueueView().appDestinations() }
            }
            .badge(store.queue.count)
        }
        .tint(SydiaBrand.accent)
        .stev3Theme(.sydia)
        .preferredColorScheme(.dark)
        .task {
            await store.bootstrap()
            #if DEBUG
            handleLaunchArguments()
            #endif
        }
        .onOpenURL { url in
            handle(url)
        }
    }

    #if DEBUG
    /// Debug-only automation hook: `-sydia-deeplink <url>` opens a deep link on
    /// launch. Used for UI testing and screenshot automation; not compiled into
    /// release builds.
    private func handleLaunchArguments() {
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "-sydia-deeplink"),
              flag + 1 < arguments.count,
              let url = URL(string: arguments[flag + 1])
        else { return }
        handle(url)
    }
    #endif

    private func handle(_ url: URL) {
        guard let link = SydiaDeepLink(url: url) else { return }
        switch link {
        case .tab(let tab):
            selectedTab = tab
        case .search(let query):
            store.searchQuery = query
            selectedTab = .search
            searchPath = []
        case .package(let name):
            selectedTab = .search
            searchPath = [.package(name: name)]
        case .queue(let install, let remove):
            for name in install { store.enqueue(name: name, action: .install) }
            for name in remove { store.enqueue(name: name, action: .remove) }
            selectedTab = .queue
            queuePath = []
        case .source(let source):
            store.pendingSourceAddition = source
            selectedTab = .sources
            sourcesPath = []
        }
    }
}

extension View {
    /// Registers the destinations for `AppRoute` links on this navigation stack.
    func appDestinations() -> some View {
        navigationDestination(for: AppRoute.self) { route in
            switch route {
            case .package(let name):
                PackageDetailView(packageName: name)
            case .section(let section):
                SectionPackagesView(section: section)
            case .source(let id):
                SourcePackagesView(sourceID: id)
            case .allPackages:
                AllPackagesView()
            }
        }
    }
}
