import SwiftUI
import Stev3UI
import SydiaCore

enum AppTab: Hashable {
    case store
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
    case storeProduct(id: String)
}

struct RootView: View {
    @Environment(SydiaStore.self) private var store
    @Environment(CommerceModel.self) private var commerce
    @Environment(PushModel.self) private var push
    @State private var selectedTab: AppTab = .sources
    @State private var storePath: [AppRoute] = []
    @State private var pendingStoreProduct: String?
    @State private var sourcesPath: [AppRoute] = []
    @State private var showingChanges = false
    @State private var installedPath: [AppRoute] = []
    @State private var searchPath: [AppRoute] = []
    @State private var queuePath: [AppRoute] = []

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Store", systemImage: "bag.fill", value: AppTab.store) {
                NavigationStack(path: $storePath) { StoreView().appDestinations() }
            }
            Tab("Sources", systemImage: "shippingbox.fill", value: AppTab.sources) {
                NavigationStack(path: $sourcesPath) {
                    SourcesView(onShowChanges: { showingChanges = true }).appDestinations()
                }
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
            await push.restore()
            #if DEBUG
            handleLaunchArguments()
            #endif
            resolvePendingStoreProduct()
        }
        .onOpenURL { url in
            handle(url)
        }
        .onChange(of: commerce.products.map(\.id)) { _, _ in
            resolvePendingStoreProduct()
        }
        .sheet(isPresented: $showingChanges) {
            ChangesView(onDismiss: { showingChanges = false })
                .preferredColorScheme(.dark)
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
            if tab == .changes {
                // Changes is presented as a sheet from Sources (keeps the
                // five primary tabs visible with Store included).
                selectedTab = .sources
                sourcesPath = []
                showingChanges = true
            } else {
                selectedTab = tab
            }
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
        case .store(let productName):
            selectedTab = .store
            storePath = []
            guard let productName else {
                pendingStoreProduct = nil
                return
            }
            if let match = commerce.products.first(where: {
                $0.name.caseInsensitiveCompare(productName) == .orderedSame
                    || $0.id.caseInsensitiveCompare(productName) == .orderedSame
            }) {
                pendingStoreProduct = nil
                storePath = [.storeProduct(id: match.id)]
            } else {
                pendingStoreProduct = productName
            }
        }
    }

    /// Opens a `sydia://store?product=…` deep link once the store catalog has
    /// loaded (the product may not be known when the URL arrives).
    private func resolvePendingStoreProduct() {
        guard let name = pendingStoreProduct else { return }
        guard let match = commerce.products.first(where: {
            $0.name.caseInsensitiveCompare(name) == .orderedSame
                || $0.id.caseInsensitiveCompare(name) == .orderedSame
        }) else { return }
        pendingStoreProduct = nil
        selectedTab = .store
        storePath = [.storeProduct(id: match.id)]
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
            case .storeProduct(let id):
                StoreProductView(productID: id)
            }
        }
    }
}
