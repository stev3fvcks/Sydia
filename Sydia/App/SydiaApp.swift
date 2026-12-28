import SwiftUI

@main
struct SydiaApp: App {
    @State private var store = SydiaStore(services: .live())

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
        }
    }
}
