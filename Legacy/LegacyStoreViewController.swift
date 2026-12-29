import UIKit
import SydiaSDK

final class LegacyStoreViewController: UITableViewController {
    private let commerce = LegacyCommerce.shared
    private let pullToRefresh = UIRefreshControl()
    private let statusLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Store"
        tableView.register(LegacyCell.self, forCellReuseIdentifier: "product")
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 76
        pullToRefresh.tintColor = LegacyTheme.accent
        pullToRefresh.addTarget(self, action: #selector(refreshPulled), for: .valueChanged)
        if #available(iOS 10.0, *) {
            tableView.refreshControl = pullToRefresh
        } else {
            tableView.addSubview(pullToRefresh)
        }
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "Account",
            style: .plain,
            target: self,
            action: #selector(showAccount)
        )
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: .legacyCommerceChanged, object: nil)
        reload()
        commerce.refresh { [weak self] _ in
            #if DEBUG
            self?.debugOpenProductIfRequested()
            #endif
        }
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload()
    }

    @objc private func reload() {
        if commerce.isLoading {
            pullToRefresh.beginRefreshing()
        } else {
            pullToRefresh.endRefreshing()
        }
        navigationItem.rightBarButtonItem?.title = commerce.hasAccount ? "Account" : "Sign in"
        tableView.reloadData()
        updateFooter()
    }

    private func updateFooter() {
        let label = UILabel()
        label.numberOfLines = 0
        label.textAlignment = .center
        label.font = LegacyTheme.font(12)
        label.textColor = LegacyTheme.smoke
        if let error = commerce.lastError {
            label.textColor = LegacyTheme.warning
            label.text = error
        } else if let meta = commerce.meta, meta.enabled {
            let owned = commerce.entitlements.count
            label.text = "Paid packages are priced and delivered by the repository server. Prices never come from package files.\n\n\(owned) owned · \(meta.paymentProvider == "stripe" && meta.checkoutConfigured ? "Stripe Checkout" : (meta.simulatedPayments ? "Simulated test payments" : "Checkout not configured")) · up to \(meta.maxDevicesPerAccount) devices\n\nPurchases are tied to an anonymous Sydia account stored in the Keychain. Receipts are verified online on this legacy client."
        } else if commerce.meta == nil && !commerce.isLoading {
            label.text = "No store available. Add a Sydia-enabled repository in Sources or check your connection."
        } else {
            label.text = "Loading store…"
        }
        label.frame = CGRect(x: 0, y: 0, width: tableView.bounds.width, height: 170)
        tableView.tableFooterView = label
    }

    @objc private func refreshPulled() {
        commerce.refresh()
    }

    #if DEBUG
    /// QA automation hook: `-SydiaLegacyDebugProduct <package>` opens a product
    /// once the catalog loads (debug builds only).
    private func debugOpenProductIfRequested() {
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "-SydiaLegacyDebugProduct"), flag + 1 < arguments.count else { return }
        let name = arguments[flag + 1]
        guard let product = commerce.products.first(where: { $0.name == name }) else { return }
        let controller = LegacyStoreProductViewController(product: product)
        controller.debugAutoBuy = arguments.contains("-SydiaLegacyDebugBuy")
        navigationController?.pushViewController(controller, animated: false)
    }
    #endif

    @objc private func showAccount() {
        navigationController?.pushViewController(LegacyAccountViewController(style: .grouped), animated: true)
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 1 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        commerce.products.count
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        guard commerce.meta?.enabled == true else { return nil }
        let count = commerce.products.count
        return count == 0 ? "No paid packages yet" : "\(count) paid package\(count == 1 ? "" : "s")"
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "product", for: indexPath) as! LegacyCell
        let product = commerce.products[indexPath.row]
        cell.textLabel?.text = product.title
        let price = commerce.isOwned(product) ? "OWNED" : product.formattedPrice
        var detail = "\(price) · v\(product.version) · \(product.repo)"
        if !product.synopsis.isEmpty { detail += "\n\(product.synopsis)" }
        cell.detailTextLabel?.text = detail
        cell.detailTextLabel?.textColor = commerce.isOwned(product) ? LegacyTheme.success : LegacyTheme.steel
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let product = commerce.products[indexPath.row]
        navigationController?.pushViewController(
            LegacyStoreProductViewController(product: product),
            animated: true
        )
    }
}
