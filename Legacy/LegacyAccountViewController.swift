import UIKit

final class LegacyAccountViewController: UITableViewController {
    private let commerce = LegacyCommerce.shared
    private var revealed = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Store Account"
        tableView.register(LegacyCell.self, forCellReuseIdentifier: "cell")
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 58
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: .legacyCommerceChanged, object: nil)
        commerce.refreshDevices()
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

    override func numberOfSections(in tableView: UITableView) -> Int { 3 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0: return commerce.hasAccount ? 4 : 1
        case 1: return max(1, commerce.devices.count)
        default: return 2
        }
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch section {
        case 0: return "Account"
        case 1: return "Bound devices (\(commerce.devices.count) of \(commerce.meta?.maxDevicesPerAccount ?? 5))"
        default: return "Actions"
        }
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        if section == 0 {
            return "Accounts are anonymous. The server stores only SHA-256 digests of the account token, device token and recovery key; this device keeps them in the Keychain. A recovery key is single-use and rotates the account token — keep a copy somewhere safe. The legacy client verifies receipts online because offline Ed25519 verification needs iOS 13 (CryptoKit)."
        }
        if section == 1 {
            return "Paid downloads require a bound device token. Tap a device to revoke it; this device re-binds automatically next time it downloads."
        }
        return nil
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath) as! LegacyCell
        cell.accessoryType = .none
        cell.selectionStyle = .default
        cell.textLabel?.font = LegacyTheme.font(15, weight: .semibold)
        cell.detailTextLabel?.font = LegacyTheme.font(12)
        if indexPath.section == 0 {
            guard commerce.hasAccount else {
                cell.textLabel?.text = "No account on this device yet"
                cell.textLabel?.font = LegacyTheme.font(14, weight: .medium)
                cell.textLabel?.textColor = LegacyTheme.steel
                cell.detailTextLabel?.text = "Buying a paid package creates one automatically, or recover an account below with its recovery key."
                cell.selectionStyle = .none
                return cell
            }
            switch indexPath.row {
            case 0:
                cell.textLabel?.text = "Account ID"
                cell.detailTextLabel?.text = commerce.accountID ?? "—"
                cell.detailTextLabel?.font = LegacyTheme.mono(11)
                cell.selectionStyle = .none
            case 1:
                cell.textLabel?.text = "Recovery key"
                if revealed, let key = commerce.recoveryKey {
                    cell.detailTextLabel?.text = key
                    cell.detailTextLabel?.font = LegacyTheme.mono(11)
                } else {
                    cell.detailTextLabel?.text = commerce.recoveryKey == nil
                        ? "Not stored on this device"
                        : "Hidden — tap to reveal"
                }
            case 2:
                cell.textLabel?.text = "Copy recovery key"
                cell.textLabel?.textColor = LegacyTheme.accent
                cell.accessoryType = .disclosureIndicator
            default:
                cell.textLabel?.text = "Purchases"
                cell.detailTextLabel?.text = "\(commerce.entitlements.count) owned"
                cell.selectionStyle = .none
            }
        } else if indexPath.section == 1 {
            guard !commerce.devices.isEmpty else {
                cell.textLabel?.text = "No devices listed yet"
                cell.textLabel?.textColor = LegacyTheme.steel
                cell.textLabel?.font = LegacyTheme.font(14, weight: .medium)
                cell.selectionStyle = .none
                return cell
            }
            let device = commerce.devices[indexPath.row]
            cell.textLabel?.text = (device.name?.isEmpty == false ? device.name! : "Device \(device.deviceID.prefix(8))")
            cell.textLabel?.font = LegacyTheme.font(14, weight: .semibold)
            cell.detailTextLabel?.text = "\(device.deviceID)\nAdded \(shortDate(device.createdAt)) · last seen \(shortDate(device.lastSeenAt))"
            cell.detailTextLabel?.font = LegacyTheme.mono(10.5)
            cell.accessoryType = .detailDisclosureButton
        } else {
            cell.textLabel?.font = LegacyTheme.font(15, weight: .semibold)
            if indexPath.row == 0 {
                cell.textLabel?.text = "Restore Purchases"
                cell.textLabel?.textColor = LegacyTheme.accent
                cell.accessoryType = .disclosureIndicator
            } else {
                cell.textLabel?.text = "Recover Account with Recovery Key"
                cell.textLabel?.textColor = LegacyTheme.accent
                cell.accessoryType = .disclosureIndicator
            }
        }
        return cell
    }

    private func shortDate(_ raw: String) -> String {
        guard raw.count >= 16 else { return raw.isEmpty ? "—" : raw }
        return String(raw.prefix(16)).replacingOccurrences(of: "T", with: " ")
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 0 {
            guard commerce.hasAccount else { return }
            if indexPath.row == 1 {
                revealed.toggle()
                reload()
            } else if indexPath.row == 2 {
                guard let key = commerce.recoveryKey else {
                    showMessage("No Recovery Key", "No recovery key is stored on this device.")
                    return
                }
                UIPasteboard.general.string = key
                showMessage("Copied", "Recovery key copied. Store it in a password manager or safe place — the server shows it only once.")
            }
        } else if indexPath.section == 1 {
            guard !commerce.devices.isEmpty else { return }
            let device = commerce.devices[indexPath.row]
            let name = device.name?.isEmpty == false ? device.name! : "this device"
            let alert = UIAlertController(title: "Revoke \(name)?", message: "Its device token stops working for paid downloads and frees a device slot.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            alert.addAction(UIAlertAction(title: "Revoke", style: .destructive) { [weak self] _ in
                self?.commerce.removeDevice(id: device.deviceID) { error in
                    if let error { self?.showMessage("Revoke Failed", error.localizedDescription) }
                }
            })
            present(alert, animated: true)
        } else if indexPath.row == 0 {
            commerce.restorePurchases { [weak self] result in
                switch result {
                case .success(let count):
                    self?.showMessage("Restore Complete", count > 0 ? "Restored \(count) purchase\(count == 1 ? "" : "s")." : "No purchases were found for this account.")
                case .failure(let error):
                    self?.showMessage("Restore Failed", error.localizedDescription)
                }
            }
        } else {
            promptForText(
                title: "Recover Account",
                message: "Enter a recovery key from another device to rotate the account token on this device. The previous token is invalidated and a new recovery key is issued.",
                placeholder: "rec_…",
                actionTitle: "Recover"
            ) { [weak self] key in
                self?.commerce.recoverAccount(recoveryKey: key) { error in
                    DispatchQueue.main.async {
                        if let error {
                            self?.showMessage("Recovery Failed", error.localizedDescription)
                        } else {
                            self?.revealed = false
                            self?.reload()
                            self?.showMessage("Account Restored", "Purchases were refreshed and a new recovery key is stored in the Keychain.")
                        }
                    }
                }
            }
        }
    }
}
