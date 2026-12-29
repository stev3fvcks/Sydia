import UIKit
import UserNotifications

@UIApplicationMain
final class LegacyAppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    var window: UIWindow?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        LegacyAppearance.apply()
        UNUserNotificationCenter.current().delegate = self
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.backgroundColor = LegacyTheme.background
        window.rootViewController = LegacyRootController()
        window.makeKeyAndVisible()
        self.window = window
        LegacyStore.shared.bootstrap()
        return true
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        LegacyPush.shared.resumeIfNeeded()
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        LegacyPush.shared.suspend()
    }

    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        guard url.scheme?.lowercased() == "sydia" else { return false }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let items = components?.queryItems ?? []
        func value(_ name: String) -> String? {
            items.first { $0.name == name }?.value?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if (url.host ?? "").lowercased() == "source", let raw = value("url"), !raw.isEmpty {
            let suite = value("suite") ?? "./"
            let componentsList = (value("components") ?? value("component") ?? "")
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            let label = value("label").map { "x-repolib-name=\($0)" }
            var options: [String] = []
            if let label { options.append(label) }
            let optionsText = options.isEmpty ? "" : "[\(options.joined(separator: " "))] "
            let line = "deb \(optionsText)\(raw) \(suite)\(componentsList.isEmpty ? "" : " " + componentsList.joined(separator: " "))"
            let added = LegacyStore.shared.addSource(from: line)
            if added.isEmpty {
                LegacyToast.show("Repository already present or invalid")
            }
        }
        return true
    }

    // MARK: - UNUserNotificationCenterDelegate (iOS 10+ signature)

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.alert, .sound])
    }
}

enum LegacyAppearance {
    static func apply() {
        let nav = UINavigationBar.appearance()
        nav.barTintColor = LegacyTheme.background
        nav.tintColor = LegacyTheme.accent
        nav.titleTextAttributes = [.foregroundColor: LegacyTheme.white]
        nav.isTranslucent = false

        let tab = UITabBar.appearance()
        tab.barTintColor = LegacyTheme.background
        tab.tintColor = LegacyTheme.accent
        tab.unselectedItemTintColor = LegacyTheme.steel
        tab.isTranslucent = false

        let table = UITableView.appearance()
        table.backgroundColor = LegacyTheme.background
        table.separatorColor = LegacyTheme.hairline
        table.sectionHeaderHeight = 36
    }
}

/// Small transient toast for legacy screens (iOS 12 has no system toast API).
enum LegacyToast {
    static func show(_ message: String, in view: UIView? = nil) {
        DispatchQueue.main.async {
            guard let host = view ?? UIApplication.shared.keyWindow?.rootViewController?.view else { return }
            let label = UILabel()
            label.text = message
            label.textColor = LegacyTheme.white
            label.font = LegacyTheme.font(13, weight: .semibold)
            label.textAlignment = .center
            label.numberOfLines = 0
            label.backgroundColor = LegacyTheme.panelElevated
            label.layer.cornerRadius = 12
            label.layer.masksToBounds = true
            label.translatesAutoresizingMaskIntoConstraints = false
            host.addSubview(label)
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(greaterThanOrEqualTo: host.leadingAnchor, constant: 24),
                label.trailingAnchor.constraint(lessThanOrEqualTo: host.trailingAnchor, constant: -24),
                label.centerXAnchor.constraint(equalTo: host.centerXAnchor),
                label.bottomAnchor.constraint(equalTo: host.bottomAnchor, constant: -90),
            ])
            label.layoutMargins = UIEdgeInsets(top: 10, left: 14, bottom: 10, right: 14)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { label.removeFromSuperview() }
        }
    }
}
