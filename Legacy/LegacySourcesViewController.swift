import UIKit
import SydiaCore

final class LegacySourcesViewController: UITableViewController {
    private let store = LegacyStore.shared
    private let pullToRefresh = UIRefreshControl()
    private let spinner = UIActivityIndicatorView(style: .gray)

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Sources"
        tableView.register(LegacyCell.self, forCellReuseIdentifier: "source")
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 76
        pullToRefresh.tintColor = LegacyTheme.accent
        pullToRefresh.addTarget(self, action: #selector(refreshPulled), for: .valueChanged)
        pullToRefresh.attributedTitle = NSAttributedString(
            string: "Refresh repositories",
            attributes: [.foregroundColor: LegacyTheme.steel, .font: LegacyTheme.font(12)]
        )
        if #available(iOS 10.0, *) {
            tableView.refreshControl = pullToRefresh
        } else {
            tableView.addSubview(pullToRefresh)
        }
        spinner.color = LegacyTheme.accent
        navigationItem.leftBarButtonItem = UIBarButtonItem(customView: spinner)
        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(addSource)),
            UIBarButtonItem(barButtonSystemItem: .refresh, target: self, action: #selector(refreshTapped)),
        ]
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: .legacyStoreChanged, object: nil)
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload()
    }

    @objc private func reload() {
        if store.isRefreshingAll {
            spinner.startAnimating()
            pullToRefresh.beginRefreshing()
        } else {
            spinner.stopAnimating()
            pullToRefresh.endRefreshing()
        }
        navigationItem.rightBarButtonItem?.isEnabled = !store.isRefreshingAll
        tableView.reloadData()
        updateFooter()
    }

    private func updateFooter() {
        let label = UILabel()
        label.numberOfLines = 0
        label.textColor = LegacyTheme.smoke
        label.font = LegacyTheme.font(12)
        label.textAlignment = .center
        label.text = "Tap a repository to enable or disable it; swipe left to remove. Pull down to refresh every enabled repository. Remote repositories must use HTTPS (plain HTTP only for loopback).\n\nBackend: \(store.installerName)\(store.installerIsSimulated ? " (simulation — no system files are modified)" : "")"
        label.frame = CGRect(x: 0, y: 0, width: tableView.bounds.width, height: 110)
        tableView.tableFooterView = label
    }

    @objc private func refreshPulled() {
        store.refreshAll()
    }

    @objc private func refreshTapped() {
        store.refreshAll()
    }

    @objc private func addSource() {
        promptForText(
            title: "Add Repository",
            message: "Paste a repository URL or an APT one-line entry:\nDeb [options] URI suite [components]",
            placeholder: "deb https://repo.example.com stable main",
            actionTitle: "Add"
        ) { [weak self] text in
            let added = LegacyStore.shared.addSource(from: text)
            if added.isEmpty {
                self?.showMessage("Not Added", "That repository is invalid or already in your list.")
            }
        }
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 1 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        store.sources.count
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        let packages = store.catalog.uniquePackageCount
        return "\(store.sources.count) sources · \(packages) packages"
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "source", for: indexPath) as! LegacyCell
        let source = store.sources[indexPath.row]
        cell.textLabel?.text = store.displayName(for: source) + (source.isEnabled ? "" : " (disabled)")
        cell.textLabel?.textColor = source.isEnabled ? LegacyTheme.white : LegacyTheme.steel
        cell.detailTextLabel?.text = statusText(for: source)
        cell.detailTextLabel?.textColor = store.refreshErrors[source.id] != nil ? LegacyTheme.danger : LegacyTheme.steel
        cell.accessoryView = store.refreshingSourceIDs.contains(source.id)
            ? UIActivityIndicatorView(style: .gray)
            : nil
        if let indicator = cell.accessoryView as? UIActivityIndicatorView {
            indicator.color = LegacyTheme.accent
            indicator.startAnimating()
        }
        return cell
    }

    private func statusText(for source: RepositorySource) -> String {
        if let error = store.refreshErrors[source.id] { return "\(source.uri)\n\(error)" }
        if !source.isEnabled { return "\(source.uri)\nNot loaded" }
        if let count = store.recordCounts[source.id] {
            return "\(source.uri) · \(source.suite)\n\(count) package\(count == 1 ? "" : "s")"
        }
        return "\(source.uri)\nNot refreshed yet"
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let source = store.sources[indexPath.row]
        if store.isRefreshingAll { return }
        store.setSourceEnabled(id: source.id, enabled: !source.isEnabled)
    }

    override func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool { true }

    override func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let source = store.sources[indexPath.row]
        let delete = UIContextualAction(style: .destructive, title: "Delete") { _, _, done in
            LegacyStore.shared.removeSource(id: source.id)
            done(true)
        }
        return UISwipeActionsConfiguration(actions: [delete])
    }
}

/// Changes feed for the legacy app (opened from Packages → clock button).
final class LegacyChangesViewController: UITableViewController {
    private let store = LegacyStore.shared

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Changes"
        tableView.register(LegacyCell.self, forCellReuseIdentifier: "change")
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 60
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .done,
            target: self,
            action: #selector(close)
        )
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: .legacyStoreChanged, object: nil)
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    @objc private func close() {
        dismiss(animated: true)
    }

    @objc private func reload() {
        tableView.reloadData()
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 1 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        store.changeLog.count
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        store.changeLog.isEmpty ? "No changes yet" : "\(store.changeLog.count) changes · latest first"
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "change", for: indexPath) as! LegacyCell
        let entry = store.changeLog[indexPath.row]
        let badge: String
        let line: String
        switch entry.kind {
        case .added:
            badge = "New"
            line = "Added version \(entry.toVersion ?? "unknown")"
        case .updated:
            badge = "Update"
            line = "\(entry.fromVersion ?? "?") → \(entry.toVersion ?? "?")"
        case .removed:
            badge = "Removed"
            line = "Removed (was \(entry.fromVersion ?? "unknown"))"
        }
        cell.textLabel?.text = "\(badge)  \(entry.packageName)"
        cell.textLabel?.textColor = entry.kind == .removed ? LegacyTheme.danger : LegacyTheme.white
        cell.textLabel?.font = LegacyTheme.mono(12.5, weight: .bold)
        cell.detailTextLabel?.text = "\(line) · \(entry.sourceName)"
        cell.detailTextLabel?.font = LegacyTheme.font(12)
        cell.selectionStyle = .none
        return cell
    }
}
