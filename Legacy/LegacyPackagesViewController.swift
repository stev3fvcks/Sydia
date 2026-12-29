import UIKit
import SydiaCore

final class LegacyPackagesViewController: UITableViewController, UISearchResultsUpdating {
    private let store = LegacyStore.shared
    private let searchController = UISearchController(searchResultsController: nil)
    private var query = ""

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Packages"
        tableView.register(LegacyCell.self, forCellReuseIdentifier: "package")
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 72
        searchController.searchResultsUpdater = self
        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchBar.placeholder = "Packages, descriptions, sections"
        searchController.searchBar.barStyle = .black
        searchController.searchBar.keyboardAppearance = .dark
        if #available(iOS 11.0, *) {
            navigationItem.searchController = searchController
            navigationItem.hidesSearchBarWhenScrolling = false
        } else {
            tableView.tableHeaderView = searchController.searchBar
        }
        definesPresentationContext = true
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .bookmarks,
            target: self,
            action: #selector(showChanges)
        )
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: .legacyStoreChanged, object: nil)
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    @objc private func reload() {
        tableView.reloadData()
    }

    @objc private func showChanges() {
        let controller = LegacyChangesViewController(style: .grouped)
        let nav = UINavigationController(rootViewController: controller)
        present(nav, animated: true)
    }

    func updateSearchResults(for searchController: UISearchController) {
        query = searchController.searchBar.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        tableView.reloadData()
    }

    private var results: [PackageRecord] {
        if query.isEmpty { return store.catalog.allPackages }
        return store.catalog.search(query)
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 1 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        results.count
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        let count = results.count
        if store.isRefreshingAll && store.catalog.uniquePackageCount == 0 { return "Refreshing repositories…" }
        if query.isEmpty { return "\(count) packages in \(store.sources.filter(\.isEnabled).count) enabled sources" }
        return "\(count) match\(count == 1 ? "" : "es") for “\(query)”"
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "package", for: indexPath) as! LegacyCell
        let record = results[indexPath.row]
        cell.textLabel?.text = record.title
        var detail = "\(record.name) · v\(record.versionString)"
        if let source = store.sourceName(for: record) { detail += " · \(source)" }
        if !record.synopsis.isEmpty { detail += "\n\(record.synopsis)" }
        cell.detailTextLabel?.text = detail
        cell.accessoryType = store.installed[record.name] != nil ? .checkmark : .disclosureIndicator
        cell.tintColor = LegacyTheme.success
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let record = results[indexPath.row]
        navigationController?.pushViewController(
            LegacyPackageDetailViewController(packageName: record.name),
            animated: true
        )
    }
}

final class LegacyPackageDetailViewController: UIViewController {
    private let store = LegacyStore.shared
    private let packageName: String
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let titleLabel = UILabel()
    private let metaLabel = UILabel()
    private let bodyLabel = UILabel()
    private let depsLabel = UILabel()
    private let queueButton = UIButton(type: .system)
    private let removeButton = UIButton(type: .system)

    init(packageName: String) {
        self.packageName = packageName
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = LegacyTheme.background
        title = store.record(named: packageName)?.title ?? packageName
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: scrollView.topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: -24),
            stack.widthAnchor.constraint(equalTo: scrollView.widthAnchor, constant: -32),
        ])
        for label in [titleLabel, metaLabel, bodyLabel, depsLabel] {
            label.numberOfLines = 0
            label.textColor = LegacyTheme.silver
        }
        titleLabel.font = LegacyTheme.font(22, weight: .heavy)
        titleLabel.textColor = LegacyTheme.white
        metaLabel.font = LegacyTheme.mono(11)
        metaLabel.textColor = LegacyTheme.steel
        bodyLabel.font = LegacyTheme.font(14)
        depsLabel.font = LegacyTheme.mono(11)
        depsLabel.textColor = LegacyTheme.steel
        configureButton(queueButton, filled: true)
        configureButton(removeButton, filled: false)
        queueButton.addTarget(self, action: #selector(queueTapped), for: .touchUpInside)
        removeButton.addTarget(self, action: #selector(removeTapped), for: .touchUpInside)
        let panel = UIStackView(arrangedSubviews: [titleLabel, metaLabel, bodyLabel])
        panel.axis = .vertical
        panel.spacing = 8
        panel.isLayoutMarginsRelativeArrangement = true
        panel.layoutMargins = UIEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
        panel.legacyPanel(cornerRadius: 18)
        stack.addArrangedSubview(panel)
        stack.addArrangedSubview(queueButton)
        stack.addArrangedSubview(removeButton)
        let depsPanel = UIStackView(arrangedSubviews: [depsLabel])
        depsPanel.isLayoutMarginsRelativeArrangement = true
        depsPanel.layoutMargins = UIEdgeInsets(top: 12, left: 14, bottom: 12, right: 14)
        depsPanel.legacyPanel()
        stack.addArrangedSubview(depsPanel)
        NotificationCenter.default.addObserver(self, selector: #selector(update), name: .legacyStoreChanged, object: nil)
        update()
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    private func configureButton(_ button: UIButton, filled: Bool) {
        button.titleLabel?.font = LegacyTheme.font(15, weight: .bold)
        button.layer.cornerRadius = 12
        button.contentEdgeInsets = UIEdgeInsets(top: 12, left: 16, bottom: 12, right: 16)
        button.setTitleColor(LegacyTheme.white, for: .normal)
        button.setTitleColor(LegacyTheme.steel, for: .disabled)
        button.backgroundColor = filled ? LegacyTheme.accent : LegacyTheme.panelElevated
        button.layer.borderWidth = filled ? 0 : 1
        button.layer.borderColor = LegacyTheme.hairline.cgColor
    }

    @objc private func update() {
        guard let record = store.record(named: packageName) else {
            titleLabel.text = packageName
            metaLabel.text = "No enabled source publishes this package anymore."
            bodyLabel.text = ""
            depsLabel.text = ""
            queueButton.isEnabled = false
            removeButton.isHidden = true
            return
        }
        title = record.title
        titleLabel.text = record.title
        var meta = "\(record.name) · v\(record.versionString) · \(record.architecture)"
        if let source = store.sourceName(for: record) { meta += "\n\(source) · \(record.sectionName)" }
        if let size = record.downloadSize { meta += " · \(legacyFormattedBytes(Int64(size)))" }
        metaLabel.text = meta
        var body = record.synopsis
        if let long = record.longDescription { body += "\n\n\(long)" }
        bodyLabel.text = body.isEmpty ? "No description." : body
        var deps = "Dependencies"
        deps += "\n" + (record.requiredDependencies.isEmpty ? "None" : record.requiredDependencies.map(\.description).joined(separator: ", "))
        depsLabel.text = deps
        let installed = store.installed[record.name]
        let queued = store.queuedAction(for: record.name)
        if let queued {
            queueButton.setTitle("Queued: \(title(for: queued)) — Tap to Remove", for: .normal)
        } else if let installed {
            if record.version > installed.record.version {
                queueButton.setTitle("Queue Upgrade to \(record.versionString)", for: .normal)
            } else if record.version < installed.record.version {
                queueButton.setTitle("Queue Downgrade to \(record.versionString)", for: .normal)
            } else {
                queueButton.setTitle("Queue Reinstall", for: .normal)
            }
        } else {
            queueButton.setTitle("Queue Install", for: .normal)
        }
        queueButton.isEnabled = true
        removeButton.isHidden = installed == nil
        removeButton.setTitle(queued == .remove ? "Queued for Removal — Tap to Remove" : "Queue Removal", for: .normal)
    }

    private func title(for action: QueueAction) -> String {
        switch action {
        case .install: return "Install"
        case .remove: return "Removal"
        case .upgrade: return "Upgrade"
        case .reinstall: return "Reinstall"
        }
    }

    @objc private func queueTapped() {
        guard let record = store.record(named: packageName) else { return }
        let action: QueueAction
        if let installed = store.installed[record.name] {
            if record.version > installed.record.version { action = .upgrade }
            else if record.version < installed.record.version { action = .install }
            else { action = .reinstall }
        } else {
            action = .install
        }
        store.toggleQueue(name: record.name, action: action)
        LegacyToast.show("Updated queue", in: view)
    }

    @objc private func removeTapped() {
        store.toggleQueue(name: packageName, action: .remove)
        LegacyToast.show("Updated removal queue", in: view)
    }
}
