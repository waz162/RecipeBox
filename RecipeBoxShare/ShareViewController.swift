import UIKit
import UniformTypeIdentifiers

/// Principal view controller for the Recippy share extension. Grabs the shared
/// URL (or the first URL inside shared text), drops it in the App Group inbox
/// for the main app to import on next launch/activation, and shows a brief
/// confirmation before dismissing.
final class ShareViewController: UIViewController {

    private static let appGroupID = "group.com.recipebox.app"
    private static let pendingKey = "pendingImportURL"

    private let messageLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.2)

        let card = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
        card.layer.cornerRadius = 18
        card.clipsToBounds = true
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)

        messageLabel.text = "Saving to Recippy… 🍳"
        messageLabel.font = .preferredFont(forTextStyle: .headline)
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        card.contentView.addSubview(messageLabel)

        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            card.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -48),
            messageLabel.topAnchor.constraint(equalTo: card.contentView.topAnchor, constant: 24),
            messageLabel.bottomAnchor.constraint(equalTo: card.contentView.bottomAnchor, constant: -24),
            messageLabel.leadingAnchor.constraint(equalTo: card.contentView.leadingAnchor, constant: 28),
            messageLabel.trailingAnchor.constraint(equalTo: card.contentView.trailingAnchor, constant: -28),
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        processInput()
    }

    private func processInput() {
        let providers = (extensionContext?.inputItems as? [NSExtensionItem])?
            .flatMap { $0.attachments ?? [] } ?? []

        if let urlProvider = providers.first(where: {
            $0.hasItemConformingToTypeIdentifier(UTType.url.identifier)
        }) {
            urlProvider.loadItem(forTypeIdentifier: UTType.url.identifier) { [weak self] item, _ in
                let url = (item as? URL)?.absoluteString ?? (item as? String)
                DispatchQueue.main.async { self?.finish(storing: url) }
            }
        } else if let textProvider = providers.first(where: {
            $0.hasItemConformingToTypeIdentifier(UTType.plainText.identifier)
        }) {
            textProvider.loadItem(forTypeIdentifier: UTType.plainText.identifier) { [weak self] item, _ in
                let url = (item as? String).flatMap(Self.firstURL(in:))
                DispatchQueue.main.async { self?.finish(storing: url) }
            }
        } else {
            finish(storing: nil)
        }
    }

    private func finish(storing url: String?) {
        if let url {
            UserDefaults(suiteName: Self.appGroupID)?.set(url, forKey: Self.pendingKey)
            messageLabel.text = "Saved! Open Recippy to import 🍳"
        } else {
            messageLabel.text = "Couldn't find a link to save 🙈"
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        }
    }

    /// First http(s) URL inside a blob of shared text.
    private static func firstURL(in text: String) -> String? {
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let range = NSRange(text.startIndex..., in: text)
        let match = detector?.firstMatch(in: text, range: range)
        guard let url = match?.url, url.scheme?.hasPrefix("http") == true else { return nil }
        return url.absoluteString
    }
}
