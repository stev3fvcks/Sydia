import UIKit
import SydiaCore

final class LegacyQueueViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private let store = LegacyStore.shared
    private let tableView = UITableView(frame: .zero, style: .grouped)
    private let confirmButton = UIButton(type: .system)
    private let statusLabel = UILabel()
    private let emptyLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Queue"
        view.backgroundColor = LegacyTheme.background
        navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Clear", style: .plain, target: self, action: #selector(clearTapped))

        statusLabel.font = LegacyTheme.font(12, weight: .medium)
        statusLabel.textColor = LegacyTheme.steel
        statusLabel.numberOfLines = 0
        statusLabel.textAlignment = .center
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(statusLabel)

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(LegacyCell.self, forCellReuseIdentifier: "row")
        tableView.backgroundColor = LegacyTheme.background
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 56
        view.addSubview(tableView)

        confirmButton.translatesAutoresizingMaskIntoConstraints = false
        confirmButton.setTitleColor(LegacyTheme.white, for: .normal)
        confirmButton.setTitleColor(LegacyTheme.steel, for: .disabled)
        confirmButton.titleLabel?.font = LegacyTheme.font(16, weight: .bold)
        confirmButton.backgroundColor = LegacyTheme.accent
        confirmButton.layer.cornerRadius = 14
        confirmButton.contentEdgeInsets = UIEdgeInsets(top: 14, left: 16, bottom: 14, right: 16)
        confirmButton.addTarget(self, action: #selector(confirmTapped), for: .touchUpInside)
        view.addSubview(confirmButton)

        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        emptyLabel.text = "Queue is empty.\n\nOpen a package from Packages and queue Install or Removal. Sydia resolves dependencies and conflicts into an ordered plan before anything is applied."
        emptyLabel.textColor = LegacyTheme.smoke
        emptyLabel.font = LegacyTheme.font(14)
        emptyLabel.numberOfLines = 0
        emptyLabel.textAlignment = .center
        view.addSubview(emptyLabel)

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.topAnchor.constraint(equalTo: guide.topAnchor),
            tableView.bottomAnchor.constraint(equalTo: statusLabel.topAnchor, constant: -8),
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            statusLabel.bottomAnchor.constraint(equalTo: confirmButton.topAnchor, constant: -8),
            confirmButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            confirmButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            confirmButton.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -10),
            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 32),
            emptyLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -32),
        ])
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: .legacyStoreChanged, object: nil)
        reload()
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload()
    }

    @objc private func reload() {
        let isEmpty = store.plan.operations.isEmpty && store.plan.issues.isEmpty && store.executionMessage == nil && store.executionError == nil
        emptyLabel.isHidden = !isEmpty
        tableView.isHidden = isEmpty && !store.isExecuting
        navigationItem.leftBarButtonItem?.isEnabled = !store.queue.isEmpty && !store.isExecuting
        if store.isExecuting {
            statusLabel.text = store.executionMessage ?? "Working…"
            statusLabel.textColor = LegacyTheme.silver
        } else if let error = store.executionError {
            statusLabel.text = "Error: \(error)"
            statusLabel.textColor = LegacyTheme.danger
        } else if let message = store.executionMessage {
            statusLabel.text = message
            statusLabel.textColor = LegacyTheme.success
        } else {
            let bytes = legacyFormattedBytes(Int64(store.plan.totalDownloadBytes))
            statusLabel.text = "\(store.plan.operations.count) operations · \(bytes) download"
            statusLabel.textColor = LegacyTheme.steel
        }
        confirmButton.isEnabled = store.plan.isExecutable && !store.isExecuting
        confirmButton.alpha = confirmButton.isEnabled ? 1 : 0.55
        confirmButton.setTitle(confirmButtonTitle, for: .normal)
        tableView.reloadData()
    }

    private var confirmButtonTitle: String {
        if store.isExecuting { return "Working…" }
        guard store.plan.isExecutable else { return "Cannot Confirm" }
        var parts: [String] = []
        if !store.plan.installations.isEmpty { parts.append("Install \(store.plan.installations.count)") }
        if !store.plan.removals.isEmpty { parts.append("Remove \(store.plan.removals.count)") }
        return "Confirm — \(parts.joined(separator: ", "))"
    }

    @objc private func clearTapped() {
        store.clearQueue()
    }

    @objc private func confirmTapped() {
        store.confirmQueue { [weak self] in
            guard let self else { return }
            if let error = self.store.executionError {
                self.showMessage("Transaction Failed", error)
            } else if let message = self.store.executionMessage {
                self.showMessage("Complete", message)
            }
        }
    }

    // MARK: - Table

    private enum Section: Int, CaseIterable {
        case removals, installations, issues, summary
    }

    private func sectionRows(_ section: Section) -> Int {
        switch section {
        case .removals: return store.plan.removals.count
        case .installations: return store.plan.installations.count
        case .issues: return store.plan.issues.count
        case .summary: return store.plan.operations.isEmpty ? 0 : 1
        }
    }

    func numberOfSections(in tableView: UITableView) -> Int { Section.allCases.count }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        sectionRows(Section(rawValue: section) ?? .summary)
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch Section(rawValue: section) ?? .summary {
        case .removals: return store.plan.removals.isEmpty ? nil : "Remove (\(store.plan.removals.count))"
        case .installations: return store.plan.installations.isEmpty ? nil : "Install & Update (\(store.plan.installations.count))"
        case .issues: return store.plan.issues.isEmpty ? nil : "Issues (\(store.plan.issues.count))"
        case .summary: return store.plan.operations.isEmpty ? nil : "Summary"
        }
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "row", for: indexPath) as! LegacyCell
        cell.accessoryView = nil
        cell.accessoryType = .none
        cell.selectionStyle = .none
        switch Section(rawValue: indexPath.section) ?? .summary {
        case .removals, .installations:
            let operations = indexPath.section == Section.removals.rawValue ? store.plan.removals : store.plan.installations
            let op = operations[indexPath.row]
            cell.textLabel?.text = "\(op.action.rawValue.capitalized)  \(op.package.title)"
            cell.textLabel?.textColor = LegacyTheme.white
            cell.detailTextLabel?.text = "\(op.package.name) · \(op.installedVersion?.description ?? "—") → \(op.package.versionString)"
            cell.detailTextLabel?.textColor = LegacyTheme.steel
        case .issues:
            let issue = store.plan.issues[indexPath.row]
            cell.textLabel?.text = issue.severity == .error ? "Error" : "Warning"
            cell.textLabel?.textColor = issue.severity == .error ? LegacyTheme.danger : LegacyTheme.warning
            cell.detailTextLabel?.text = issue.message
            cell.detailTextLabel?.textColor = issue.severity == .error ? LegacyTheme.danger : LegacyTheme.warning
        case .summary:
            cell.textLabel?.text = store.installerIsSimulated
                ? "Simulation backend — only Sydia's own registry is modified."
                : "Backend: \(store.installerName)"
            cell.textLabel?.font = LegacyTheme.font(13, weight: .medium)
            cell.textLabel?.textColor = LegacyTheme.steel
            cell.detailTextLabel?.text = "Estimated download: \(legacyFormattedBytes(Int64(store.plan.totalDownloadBytes)))"
        }
        return cell
    }
}
