import SafariServices
import SydiaCore
import SydiaSDK
import UIKit

final class LegacyStoreProductViewController: UIViewController, SFSafariViewControllerDelegate {
    private let commerce = LegacyCommerce.shared
    private let store = LegacyStore.shared
    private let product: SydiaProduct
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private let titleLabel = UILabel()
    private let metaLabel = UILabel()
    private let bodyLabel = UILabel()
    private let statusLabel = UILabel()
    private let detailsLabel = UILabel()
    private let buyButton = UIButton(type: .system)
    private let checkButton = UIButton(type: .system)
    private let installButton = UIButton(type: .system)
    private let restoreButton = UIButton(type: .system)
    private var pendingOrderID: String?
    private var busy = false
    #if DEBUG
    var debugAutoBuy = false
    #endif

    init(product: SydiaProduct) {
        self.product = product
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = LegacyTheme.background
        title = product.title
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: scrollView.topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: -24),
            stack.widthAnchor.constraint(equalTo: scrollView.widthAnchor, constant: -32),
        ])
        for label in [titleLabel, metaLabel, bodyLabel, statusLabel, detailsLabel] {
            label.numberOfLines = 0
        }
        titleLabel.text = product.title
        titleLabel.font = LegacyTheme.font(22, weight: .heavy)
        titleLabel.textColor = LegacyTheme.white
        metaLabel.text = "\(product.name) · v\(product.version) · \(product.formattedPrice)"
        metaLabel.font = LegacyTheme.mono(11)
        metaLabel.textColor = LegacyTheme.steel
        bodyLabel.text = product.synopsis
        bodyLabel.font = LegacyTheme.font(14)
        bodyLabel.textColor = LegacyTheme.silver
        statusLabel.font = LegacyTheme.font(13, weight: .bold)
        statusLabel.textColor = LegacyTheme.silver
        detailsLabel.font = LegacyTheme.mono(11)
        detailsLabel.textColor = LegacyTheme.steel
        let headerPanel = UIStackView(arrangedSubviews: [titleLabel, metaLabel, bodyLabel])
        headerPanel.axis = .vertical
        headerPanel.spacing = 6
        headerPanel.isLayoutMarginsRelativeArrangement = true
        headerPanel.layoutMargins = UIEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
        headerPanel.legacyPanel(cornerRadius: 18)
        stack.addArrangedSubview(headerPanel)
        stack.addArrangedSubview(statusLabel)
        configure(buyButton, filled: true)
        configure(checkButton, filled: false)
        configure(installButton, filled: true)
        configure(restoreButton, filled: false)
        buyButton.addTarget(self, action: #selector(buyTapped), for: .touchUpInside)
        checkButton.addTarget(self, action: #selector(checkTapped), for: .touchUpInside)
        installButton.addTarget(self, action: #selector(installTapped), for: .touchUpInside)
        restoreButton.addTarget(self, action: #selector(restoreTapped), for: .touchUpInside)
        restoreButton.setTitle("Restore Purchases", for: .normal)
        stack.addArrangedSubview(buyButton)
        stack.addArrangedSubview(checkButton)
        stack.addArrangedSubview(installButton)
        stack.addArrangedSubview(restoreButton)
        let detailPanel = UIStackView(arrangedSubviews: [detailsLabel])
        detailPanel.isLayoutMarginsRelativeArrangement = true
        detailPanel.layoutMargins = UIEdgeInsets(top: 12, left: 14, bottom: 12, right: 14)
        detailPanel.legacyPanel()
        stack.addArrangedSubview(detailPanel)
        NotificationCenter.default.addObserver(self, selector: #selector(updateState), name: .legacyCommerceChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(updateState), name: .legacyStoreChanged, object: nil)
        updateState()
        #if DEBUG
        if debugAutoBuy {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self else { return }
                if self.commerce.isOwned(self.product) {
                    self.startInstall(announceCompletion: false)
                } else {
                    self.startPurchase(announceCompletion: false)
                }
            }
        }
        #endif
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    private func configure(_ button: UIButton, filled: Bool) {
        button.titleLabel?.font = LegacyTheme.font(15, weight: .bold)
        button.layer.cornerRadius = 12
        button.contentEdgeInsets = UIEdgeInsets(top: 13, left: 16, bottom: 13, right: 16)
        button.setTitleColor(LegacyTheme.white, for: .normal)
        button.setTitleColor(LegacyTheme.steel, for: .disabled)
        button.backgroundColor = filled ? LegacyTheme.accent : LegacyTheme.panelElevated
        button.layer.borderWidth = filled ? 0 : 1
        button.layer.borderColor = LegacyTheme.hairline.cgColor
    }

    @objc private func updateState() {
        let owned = commerce.isOwned(product)
        let installed = store.installed[product.name]
        let meta = commerce.meta
        if owned {
            statusLabel.text = "Owned — entitlement verified by the store"
            statusLabel.textColor = LegacyTheme.success
            buyButton.isHidden = true
            installButton.isHidden = false
            let title = installed == nil ? "Download & Install \(product.version)" : "Reinstall \(product.version)"
            installButton.setTitle(busy ? "Working…" : title, for: .normal)
        } else {
            statusLabel.text = "Not owned"
            statusLabel.textColor = LegacyTheme.steel
            installButton.isHidden = true
            buyButton.isHidden = false
            if meta?.simulatedPayments == true {
                buyButton.setTitle("Buy with test payment — \(product.formattedPrice)", for: .normal)
                buyButton.isEnabled = !busy
            } else if meta?.checkoutConfigured == true {
                buyButton.setTitle("Buy — \(product.formattedPrice)", for: .normal)
                buyButton.isEnabled = !busy
            } else {
                buyButton.setTitle("Checkout unavailable", for: .normal)
                buyButton.isEnabled = false
            }
            buyButton.alpha = buyButton.isEnabled ? 1 : 0.55
        }
        checkButton.isHidden = pendingOrderID == nil || owned
        checkButton.setTitle(busy ? "Checking payment…" : "Check Payment Status", for: .normal)
        checkButton.isEnabled = !busy
        installButton.isEnabled = !busy
        restoreButton.isEnabled = !busy
        var details = "Store\n\(product.repo) · \(product.section.isEmpty ? "Uncategorized" : product.section)\n"
        details += "Architecture: \(product.architecture)\nDownload size: \(legacyFormattedBytes(product.sizeBytes))\n"
        if let installedKiB = product.installedSizeKiB {
            details += "Installed size: \(legacyFormattedBytes(Int64(installedKiB.intValue) * 1024))\n"
        }
        if let depends = product.depends, !depends.isEmpty { details += "Depends: \(depends)\n" }
        if let entitlement = commerce.entitlement(for: product) {
            details += "Order: \(entitlement.orderID)\nReceipt issued: \(entitlement.receipt.issuedAt)\n"
        }
        if let installed {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeStyle = .none
            details += "Installed: \(installed.record.versionString) on \(formatter.string(from: installed.installedAt))\n"
        }
        details += "Backend: \(store.installerName)\(store.installerIsSimulated ? " (simulation)" : "")"
        detailsLabel.text = details
    }

    private func setBusy(_ value: Bool) {
        busy = value
        updateState()
    }

    // MARK: - Actions

    @objc private func buyTapped() {
        startPurchase(announceCompletion: true)
    }

    private func startPurchase(announceCompletion: Bool) {
        guard !busy else { return }
        setBusy(true)
        commerce.purchase(product) { [weak self] result in
            guard let self else { return }
            self.setBusy(false)
            switch result {
            case .success(.completed):
                self.updateState()
                if announceCompletion {
                    self.showMessage("Payment Complete", "Your purchase is verified and the package is ready to download and install.")
                } else {
                    self.startInstall(announceCompletion: false)
                }
            case .success(.checkout(let url, let orderID)):
                self.pendingOrderID = orderID
                self.updateState()
                let safari = SFSafariViewController(url: url)
                safari.delegate = self
                self.present(safari, animated: true)
            case .failure(let error):
                self.showMessage("Purchase Unavailable", error.localizedDescription)
            }
        }
    }

    func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
        guard let orderID = pendingOrderID else { return }
        setBusy(true)
        commerce.checkOrder(orderID: orderID) { [weak self] paid in
            guard let self else { return }
            self.setBusy(false)
            if paid {
                self.pendingOrderID = nil
                self.updateState()
                self.showMessage("Payment Confirmed", "Your signed receipt is stored and the package is ready to install.")
            } else {
                self.updateState()
                LegacyToast.show("Payment not confirmed yet — tap Check Payment Status", in: self.view)
            }
        }
    }

    @objc private func checkTapped() {
        guard let orderID = pendingOrderID, !busy else { return }
        setBusy(true)
        commerce.checkOrder(orderID: orderID, attempts: 4) { [weak self] paid in
            guard let self else { return }
            self.setBusy(false)
            if paid {
                self.pendingOrderID = nil
                self.showMessage("Payment Confirmed", "Your purchase is now available to download and install.")
            } else {
                LegacyToast.show("Still waiting for payment confirmation", in: self.view)
            }
        }
    }

    @objc private func restoreTapped() {
        guard !busy else { return }
        setBusy(true)
        commerce.restorePurchases { [weak self] result in
            guard let self else { return }
            self.setBusy(false)
            switch result {
            case .success(let count):
                self.showMessage("Restore Complete", count > 0 ? "Restored \(count) purchase\(count == 1 ? "" : "s")." : "No purchases were found for the account on this device.")
            case .failure(let error):
                self.showMessage("Restore Failed", error.localizedDescription)
            }
        }
    }

    @objc private func installTapped() {
        startInstall(announceCompletion: true)
    }

    private func startInstall(announceCompletion: Bool) {
        guard !busy else { return }
        setBusy(true)
        commerce.download(product) { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure(let error):
                self.setBusy(false)
                if announceCompletion { self.showMessage("Download Failed", error.localizedDescription) }
            case .success(let data):
                if self.product.sizeBytes > 0, Int64(data.count) != self.product.sizeBytes {
                    self.setBusy(false)
                    if announceCompletion { self.showMessage("Download Failed", "Downloaded package failed its size check.") }
                    return
                }
                if let expected = self.product.sha256?.lowercased(), !expected.isEmpty {
                    let actual = RepositoryClient.sha256Hex(data)
                    guard actual == expected else {
                        self.setBusy(false)
                        if announceCompletion { self.showMessage("Download Failed", "Downloaded package failed its SHA-256 checksum.") }
                        return
                    }
                }
                let storeBase = LegacyCommerce.shared.baseURL
                let matching = self.store.sources.first { $0.baseURL?.host?.lowercased() == storeBase.host?.lowercased() }
                guard let record = LegacyCommerce.packageRecord(
                    from: self.product,
                    sourceID: matching?.id,
                    baseURL: matching?.baseURL ?? storeBase
                ) else {
                    self.setBusy(false)
                    if announceCompletion { self.showMessage("Install Failed", "The store catalog did not contain valid package metadata.") }
                    return
                }
                self.store.installPaidArchive(record: record, archiveData: data) { installResult in
                    self.setBusy(false)
                    switch installResult {
                    case .success:
                        self.updateState()
                        if announceCompletion {
                            self.showMessage(
                                "Installed",
                                self.store.installerIsSimulated
                                    ? "Installed \(self.product.title) \(self.product.version) in Sydia's simulated registry. No system files were modified."
                                    : "Installed \(self.product.title) \(self.product.version) with \(self.store.installerName)."
                            )
                        }
                    case .failure(let error):
                        if announceCompletion { self.showMessage("Install Failed", error.localizedDescription) }
                    }
                }
            }
        }
    }
}
