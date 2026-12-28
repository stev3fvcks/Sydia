import SwiftUI
import UIKit
import UserNotifications

@main
struct SydiaApp: App {
    @UIApplicationDelegateAdaptor(SydiaAppDelegate.self) private var appDelegate
    @State private var store = SydiaStore(services: .live())
    @State private var commerce = CommerceModel()
    @State private var push = PushModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(commerce)
                .environment(push)
        }
    }
}

/// Presents Sydia's in-house push notifications while the app is in the
/// foreground (they are delivered as local notifications by `PushModel`).
final class SydiaAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
