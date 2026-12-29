import UIKit

final class LegacySettingsViewController: UITableViewController {
    private let store = LegacyStore.shared
    private let commerce = LegacyCommerce.shared
    private let push = LegacyPush.shared
    private var pushSwitches: [UISwitch] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Settings"
        tableView.register(LegacyCell.self, forCellReuseIdentifier: "cell")
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 58
        for name in [Notification.Name.legacyStoreChanged, .legacyPushChanged, .legacyCommerceChanged] {
            NotificationCenter.default.addObserver(self, selector: #selector(reload), name: name, object: nil)
        }
        commerce.refresh()
        reload()
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload()
    }

    @objc private func reload() {
        tableView.reloadData()
    }

    private enum Row {
        case pushSwitch
        case pushStatus
        case pushTopics
        case refreshSwitch
        case resetSources
        case storeAccount
        case storeStatus
        case version
        case link(title: String, url: String)
    }

    private var sections: [(title: String?, rows: [Row])] {
        let version = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.1.0"
        return [
            ("Notifications", [.pushSwitch, .pushStatus, .pushTopics]),
            ("Repositories", [.refreshSwitch, .resetSources]),
            ("Store", [.storeAccount, .storeStatus]),
            ("About", [
                .version,
                .link(title: "Sydia on GitHub", url: "https://github.com/stev3fvcks/Sydia"),
                .link(title: "sydia.dev", url: "https://sydia.dev"),
                .link(title: "sydia-sdk", url: "https://github.com/stev3fvcks/sydia-sdk"),
                .link(title: "sydia-server", url: "https://github.com/stev3fvcks/sydia-server"),
            ]),
        ]
    }

    override func numberOfSections(in tableView: UITableView) -> Int { sections.count }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        sections[section].rows.count
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        sections[section].title
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        switch section {
        case 0:
            return "Delivered by Sydia's own push service at repo.sydia.dev using an HTTPS long-poll — no APNs and no Apple developer account. While Sydia Legacy is open, new notifications appear as local notifications (iOS 12+)."
        case 1:
            return "Default sources: Sydia (repo.sydia.dev), Chariz, Havoc, ElleKit and Procursus. Reset restores them and drops custom sources; installed packages and the history are kept."
        case 2:
            if let meta = commerce.meta, meta.enabled {
                return "Store \(commerce.baseURL.host ?? "") · \(meta.paymentProvider == "stripe" && meta.checkoutConfigured ? "Stripe Checkout" : (meta.simulatedPayments ? "simulated test payments" : "checkout not configured")) · device binding \(meta.deviceBindingRequired ? "required" : "optional") (max \(meta.maxDevicesPerAccount))."
            }
            return "Point the legacy store client at another repository with the SydiaLegacyStoreBaseURL user default (loopback HTTP allowed for testing)."
        default:
            return "Legacy UIKit client for iOS 12–18+, sharing SydiaCore and sydia-sdk with the modern app. Making the jailbreak community ready for AI and modern open-source software development."
        }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath) as! LegacyCell
        cell.accessoryView = nil
        cell.accessoryType = .none
        cell.selectionStyle = .default
        cell.textLabel?.textColor = LegacyTheme.white
        cell.textLabel?.font = LegacyTheme.font(15, weight: .semibold)
        cell.detailTextLabel?.font = LegacyTheme.font(12)
        cell.detailTextLabel?.textColor = LegacyTheme.steel
        let row = sections[indexPath.section].rows[indexPath.row]
        switch row {
        case .pushSwitch:
            cell.textLabel?.text = "Welcome & Announcements"
            cell.detailTextLabel?.text = "Topic \(LegacyPush.topics.joined(separator: ", "))"
            cell.selectionStyle = .none
            let toggle = UISwitch()
            toggle.isOn = push.isEnabled
            toggle.onTintColor = LegacyTheme.accent
            toggle.addTarget(self, action: #selector(pushToggled(_:)), for: .valueChanged)
            cell.accessoryView = toggle
        case .pushStatus:
            cell.textLabel?.text = "Status"
            cell.detailTextLabel?.text = push.lastError ?? push.statusMessage
            cell.detailTextLabel?.textColor = push.lastError == nil ? LegacyTheme.steel : LegacyTheme.warning
            cell.selectionStyle = .none
        case .pushTopics:
            cell.textLabel?.text = "Service"
            cell.detailTextLabel?.text = push.baseURLDisplay
            cell.textLabel?.font = LegacyTheme.font(14, weight: .medium)
            cell.selectionStyle = .none
        case .refreshSwitch:
            cell.textLabel?.text = "Refresh on Launch"
            cell.detailTextLabel?.text = "Check enabled sources when Sydia Legacy opens"
            cell.selectionStyle = .none
            let toggle = UISwitch()
            toggle.isOn = store.refreshOnLaunch
            toggle.onTintColor = LegacyTheme.accent
            toggle.addTarget(self, action: #selector(refreshToggled(_:)), for: .valueChanged)
            cell.accessoryView = toggle
        case .resetSources:
            cell.textLabel?.text = "Reset Default Sources"
            cell.textLabel?.textColor = LegacyTheme.danger
        case .storeAccount:
            cell.textLabel?.text = "Store Account & Recovery Key"
            cell.detailTextLabel?.text = commerce.hasAccount ? "\(commerce.entitlements.count) owned" : "No account yet"
            cell.accessoryType = .disclosureIndicator
        case .storeStatus:
            cell.textLabel?.text = "Store Status"
            cell.detailTextLabel?.text = storeStatusText
            cell.textLabel?.font = LegacyTheme.font(14, weight: .medium)
            cell.selectionStyle = .none
        case .version:
            cell.textLabel?.text = "Version"
            cell.detailTextLabel?.text = "Legacy \(appVersion()) · iOS 12+"
            cell.selectionStyle = .none
        case .link(let title, _):
            cell.textLabel?.text = title
            cell.textLabel?.textColor = LegacyTheme.accent
            cell.accessoryType = .disclosureIndicator
        }
        return cell
    }

    private var storeStatusText: String {
        if let error = commerce.lastError { return error }
        guard let meta = commerce.meta else { return commerce.isLoading ? "Loading…" : "Not checked" }
        guard meta.enabled else { return "Store disabled on this server" }
        return "\(commerce.products.count) paid · \(commerce.entitlements.count) owned"
    }

    private func appVersion() -> String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "0.1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    @objc private func pushToggled(_ sender: UISwitch) {
        sender.isEnabled = false
        let requested = sender.isOn
        push.setEnabled(requested) { [weak self] ok, message in
            DispatchQueue.main.async {
                sender.isEnabled = true
                if !ok {
                    sender.isOn = !requested
                    self?.showMessage("Notifications", message ?? "Could not update push notifications.")
                }
                self?.reload()
            }
        }
    }

    @objc private func refreshToggled(_ sender: UISwitch) {
        store.setRefreshOnLaunch(sender.isOn)
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let row = sections[indexPath.section].rows[indexPath.row]
        switch row {
        case .resetSources:
            let alert = UIAlertController(title: "Reset Default Sources?", message: "This replaces your source list with the built-in repositories. Installed packages and the changes history are kept.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            alert.addAction(UIAlertAction(title: "Reset", style: .destructive) { [weak self] _ in
                self?.store.resetDefaultSources()
            })
            present(alert, animated: true)
        case .storeAccount:
            navigationController?.pushViewController(LegacyAccountViewController(style: .grouped), animated: true)
        case .link(_, let raw):
            if let url = URL(string: raw) {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
            }
        default:
            break
        }
    }
}

extension LegacyPush {
    var baseURLDisplay: String {
        let host = LegacyCommerce.shared.baseURL.host ?? "repo.sydia.dev"
        return "repo.sydia.dev · no APNs".replacingOccurrences(of: "repo.sydia.dev", with: host)
    }
}
