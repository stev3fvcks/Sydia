import UIKit

/// UIKit design tokens for the iOS 12+ legacy app, mirroring the ink-dark
/// indigo/violet look of the modern SwiftUI app without SwiftUI or stev3ui.
enum LegacyTheme {
    static let background = UIColor(red: 0.035, green: 0.035, blue: 0.055, alpha: 1)
    static let panel = UIColor(red: 0.085, green: 0.085, blue: 0.11, alpha: 1)
    static let panelElevated = UIColor(red: 0.12, green: 0.12, blue: 0.15, alpha: 1)
    static let hairline = UIColor(white: 1, alpha: 0.10)
    static let accent = UIColor(red: 0.50, green: 0.38, blue: 0.98, alpha: 1)
    static let accentSecondary = UIColor(red: 0.66, green: 0.36, blue: 0.95, alpha: 1)
    static let white = UIColor.white
    static let silver = UIColor(white: 0.82, alpha: 1)
    static let steel = UIColor(white: 0.62, alpha: 1)
    static let smoke = UIColor(white: 0.46, alpha: 1)
    static let success = UIColor(red: 0.46, green: 0.89, blue: 0.65, alpha: 1)
    static let warning = UIColor(red: 0.96, green: 0.72, blue: 0.35, alpha: 1)
    static let danger = UIColor(red: 0.98, green: 0.42, blue: 0.42, alpha: 1)

    static func font(_ size: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        UIFont.systemFont(ofSize: size, weight: weight)
    }

    static func mono(_ size: CGFloat, weight: UIFont.Weight = .medium) -> UIFont {
        UIFont(name: "Menlo-Regular", size: size) ?? UIFont.systemFont(ofSize: size, weight: weight)
    }
}

extension UIView {
    func legacyPanel(cornerRadius: CGFloat = 14) {
        backgroundColor = LegacyTheme.panel
        layer.cornerRadius = cornerRadius
        layer.borderWidth = 1
        layer.borderColor = LegacyTheme.hairline.cgColor
    }
}

extension UIViewController {
    func showMessage(_ title: String, _ message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    func promptForText(
        title: String,
        message: String?,
        placeholder: String?,
        actionTitle: String,
        completion: @escaping (String) -> Void
    ) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = placeholder
            field.autocapitalizationType = .none
            field.autocorrectionType = .no
            field.clearButtonMode = .whileEditing
            field.textColor = LegacyTheme.white
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: actionTitle, style: .default) { [weak alert] _ in
            let text = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !text.isEmpty { completion(text) }
        })
        present(alert, animated: true)
    }
}

/// A simple padded table cell in the legacy dark style.
final class LegacyCell: UITableViewCell {
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: .subtitle, reuseIdentifier: reuseIdentifier)
        configure()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

    private func configure() {
        backgroundColor = LegacyTheme.panel
        contentView.backgroundColor = LegacyTheme.panel
        textLabel?.textColor = LegacyTheme.white
        textLabel?.font = LegacyTheme.font(15, weight: .semibold)
        detailTextLabel?.textColor = LegacyTheme.steel
        detailTextLabel?.font = LegacyTheme.font(12)
        detailTextLabel?.numberOfLines = 0
        tintColor = LegacyTheme.accent
        let selected = UIView()
        selected.backgroundColor = LegacyTheme.panelElevated
        selectedBackgroundView = selected
    }
}

final class LegacyActionCell: UITableViewCell {
    let button = UIButton(type: .system)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        configure()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

    private func configure() {
        backgroundColor = LegacyTheme.panel
        contentView.backgroundColor = LegacyTheme.panel
        selectionStyle = .none
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setTitleColor(LegacyTheme.white, for: .normal)
        button.setTitleColor(LegacyTheme.steel, for: .disabled)
        button.titleLabel?.font = LegacyTheme.font(15, weight: .bold)
        button.backgroundColor = LegacyTheme.accent
        button.layer.cornerRadius = 12
        button.contentEdgeInsets = UIEdgeInsets(top: 10, left: 16, bottom: 10, right: 16)
        contentView.addSubview(button)
        NSLayoutConstraint.activate([
            button.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            button.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            button.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            button.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),
        ])
    }
}

func legacyFormattedBytes(_ bytes: Int64?) -> String {
    guard let bytes, bytes > 0 else { return "—" }
    return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}
