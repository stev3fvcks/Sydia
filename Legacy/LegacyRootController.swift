import UIKit

final class LegacyRootController: UITabBarController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = LegacyTheme.background
        viewControllers = [
            nav(LegacySourcesViewController(), title: "Sources"),
            nav(LegacyPackagesViewController(), title: "Packages"),
            nav(LegacyQueueViewController(), title: "Queue"),
            nav(LegacyStoreViewController(), title: "Store"),
            nav(LegacySettingsViewController(), title: "Settings"),
        ]
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let flag = arguments.firstIndex(of: "-SydiaLegacyTab"), flag + 1 < arguments.count,
           let tab = Int(arguments[flag + 1]), tab >= 0, tab < (viewControllers?.count ?? 0) {
            selectedIndex = tab
        }
        #endif
    }

    private func nav(_ root: UIViewController, title: String) -> UINavigationController {
        root.title = title
        let controller = UINavigationController(rootViewController: root)
        controller.tabBarItem = UITabBarItem(title: title, image: nil, tag: 0)
        controller.tabBarItem.setTitleTextAttributes([.font: LegacyTheme.font(11, weight: .semibold)], for: .normal)
        controller.tabBarItem.setTitleTextAttributes([.font: LegacyTheme.font(11, weight: .semibold)], for: .selected)
        return controller
    }
}
