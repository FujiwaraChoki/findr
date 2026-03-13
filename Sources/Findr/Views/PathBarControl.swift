import AppKit

protocol PathBarDelegate: AnyObject {
    func pathBar(_ pathBar: PathBarControl, didClickComponent url: URL)
}

final class PathBarControl: NSView {
    weak var delegate: PathBarDelegate?

    private let stackView = NSStackView()
    private var currentURL: URL?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        stackView.orientation = .horizontal
        stackView.spacing = 2
        stackView.alignment = .centerY
        stackView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stackView)

        NSLayoutConstraint.activate([
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            stackView.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8),
            stackView.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(equalToConstant: 24)
        ])
    }

    func update(url: URL) {
        currentURL = url
        stackView.arrangedSubviews.forEach { $0.removeFromSuperview() }

        var components: [(String, URL)] = []
        var current = url.standardizedFileURL
        let root = URL(fileURLWithPath: "/")

        while current.path != root.path {
            components.insert((current.lastPathComponent, current), at: 0)
            current = current.deletingLastPathComponent().standardizedFileURL
        }
        components.insert(("/", root), at: 0)

        // Show home-relative path
        let homePath = FileManager.default.homeDirectoryForCurrentUser.path
        if url.path.hasPrefix(homePath) {
            components = components.filter { $0.1.path.count >= homePath.count || $0.1.path == "/" }
            if let homeIdx = components.firstIndex(where: { $0.1.path == homePath }) {
                components[homeIdx].0 = "~"
                components = Array(components[homeIdx...])
            }
        }

        for (index, (name, componentURL)) in components.enumerated() {
            if index > 0 {
                let separator = NSTextField(labelWithString: "\u{203A}")
                separator.font = NSFont.systemFont(ofSize: 11)
                separator.textColor = .tertiaryLabelColor
                stackView.addArrangedSubview(separator)
            }

            let button = NSButton(title: name, target: self, action: #selector(componentClicked(_:)))
            button.bezelStyle = .recessed
            button.isBordered = false
            button.font = NSFont.systemFont(ofSize: 12)
            button.tag = index
            button.toolTip = componentURL.path
            button.contentTintColor = index == components.count - 1 ? .labelColor : .secondaryLabelColor

            // Store URL using associated object
            objc_setAssociatedObject(button, &PathBarControl.urlKey, componentURL, .OBJC_ASSOCIATION_RETAIN)
            stackView.addArrangedSubview(button)
        }
    }

    @objc private func componentClicked(_ sender: NSButton) {
        guard let url = objc_getAssociatedObject(sender, &PathBarControl.urlKey) as? URL else { return }
        delegate?.pathBar(self, didClickComponent: url)
    }

    private static var urlKey: UInt8 = 0
}
