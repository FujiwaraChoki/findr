import AppKit

protocol SidebarDelegate: AnyObject {
    func sidebar(_ sidebar: SidebarViewController, didSelectURL url: URL)
}

final class SidebarViewController: NSViewController, NSOutlineViewDataSource, NSOutlineViewDelegate {
    weak var sidebarDelegate: SidebarDelegate?

    private let outlineView = NSOutlineView()
    private let scrollView = NSScrollView()

    private var sections: [SidebarSection] = []
    private var selectedURL: URL?
    private var expandedSections: Set<String> = []

    private let collapsedLimit = 3
    private let showMorePrefix = "__showmore__|"

    struct SidebarItem {
        let name: String
        let url: URL
        let icon: NSImage
    }

    struct SidebarSection {
        let title: String
        let items: [SidebarItem]
        let collapsible: Bool
    }

    override func loadView() {
        view = NSView()
        view.widthAnchor.constraint(greaterThanOrEqualToConstant: 150).isActive = true
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildSections()
        setupOutlineView()
        expandAllSections()
    }

    private func buildSections() {
        let home = FileManager.default.homeDirectoryForCurrentUser

        let favorites: [SidebarItem] = [
            SidebarItem(name: "Desktop", url: home.appendingPathComponent("Desktop"),
                        icon: NSImage(systemSymbolName: "menubar.dock.rectangle", accessibilityDescription: nil)
                            ?? NSWorkspace.shared.icon(forFile: home.appendingPathComponent("Desktop").path)),
            SidebarItem(name: "Documents", url: home.appendingPathComponent("Documents"),
                        icon: NSImage(systemSymbolName: "doc", accessibilityDescription: nil)
                            ?? NSWorkspace.shared.icon(forFile: home.appendingPathComponent("Documents").path)),
            SidebarItem(name: "Downloads", url: home.appendingPathComponent("Downloads"),
                        icon: NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: nil)
                            ?? NSWorkspace.shared.icon(forFile: home.appendingPathComponent("Downloads").path)),
            SidebarItem(name: "Home", url: home,
                        icon: NSImage(systemSymbolName: "house", accessibilityDescription: nil)
                            ?? NSWorkspace.shared.icon(forFile: home.path)),
            SidebarItem(name: "Applications", url: URL(fileURLWithPath: "/Applications"),
                        icon: NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: nil)
                            ?? NSWorkspace.shared.icon(forFile: "/Applications")),
            SidebarItem(name: "Developer", url: home.appendingPathComponent("Developer"),
                        icon: NSImage(systemSymbolName: "hammer", accessibilityDescription: nil)
                            ?? NSWorkspace.shared.icon(forFile: home.appendingPathComponent("Developer").path)),
        ].filter { FileManager.default.fileExists(atPath: $0.url.path) }

        var locations: [SidebarItem] = [
            SidebarItem(name: ProcessInfo.processInfo.hostName.components(separatedBy: ".").first ?? "This Mac",
                        url: URL(fileURLWithPath: "/"),
                        icon: NSImage(systemSymbolName: "desktopcomputer", accessibilityDescription: nil)
                            ?? NSImage(named: NSImage.computerName)!)
        ]

        // Add mounted volumes
        if let volumes = try? FileManager.default.contentsOfDirectory(
            at: URL(fileURLWithPath: "/Volumes"),
            includingPropertiesForKeys: [.isVolumeKey],
            options: []
        ) {
            for vol in volumes {
                let name = vol.lastPathComponent
                if name == "Macintosh HD" { continue }
                locations.append(SidebarItem(
                    name: name,
                    url: vol,
                    icon: NSWorkspace.shared.icon(forFile: vol.path)
                ))
            }
        }

        sections = [
            SidebarSection(title: "Favorites", items: favorites, collapsible: false),
            SidebarSection(title: "Locations", items: locations, collapsible: locations.count > collapsedLimit)
        ]
    }

    private func setupOutlineView() {
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("SidebarColumn"))
        column.title = "Sidebar"
        outlineView.addTableColumn(column)
        outlineView.outlineTableColumn = column
        outlineView.headerView = nil
        outlineView.dataSource = self
        outlineView.delegate = self
        outlineView.style = .sourceList
        outlineView.rowSizeStyle = .default
        outlineView.floatsGroupRows = false
        outlineView.indentationPerLevel = 14
        outlineView.target = self
        outlineView.action = #selector(outlineViewClicked(_:))

        scrollView.documentView = outlineView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.drawsBackground = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
    }

    private func expandAllSections() {
        for section in sections {
            outlineView.expandItem(section.title)
        }
    }

    func highlightURL(_ url: URL) {
        selectedURL = url
        for (sectionIndex, section) in sections.enumerated() {
            for (_, item) in section.items.enumerated() {
                if item.url.standardizedFileURL == url.standardizedFileURL {
                    outlineView.expandItem(section.title)
                    let row = outlineView.row(forItem: item.name + "|\(sectionIndex)")
                    if row >= 0 {
                        outlineView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
                    }
                    return
                }
            }
        }
        outlineView.deselectAll(nil)
    }

    private func visibleItemCount(for section: SidebarSection) -> Int {
        if section.collapsible && !expandedSections.contains(section.title) {
            // Show limited items + "Show More" row
            return min(collapsedLimit, section.items.count) + 1
        }
        if section.collapsible && expandedSections.contains(section.title) {
            // Show all items + "Show Less" row
            return section.items.count + 1
        }
        return section.items.count
    }

    private func isShowMoreRow(_ itemString: String) -> Bool {
        itemString.hasPrefix(showMorePrefix)
    }

    // MARK: - Actions

    @objc private func outlineViewClicked(_ sender: NSOutlineView) {
        let row = sender.clickedRow
        guard row >= 0, let item = sender.item(atRow: row) as? String else { return }

        // Handle "Show More" / "Show Less" click
        if isShowMoreRow(item) {
            let sectionTitle = String(item.dropFirst(showMorePrefix.count))
            if expandedSections.contains(sectionTitle) {
                expandedSections.remove(sectionTitle)
            } else {
                expandedSections.insert(sectionTitle)
            }
            outlineView.reloadItem(sectionTitle, reloadChildren: true)
            outlineView.expandItem(sectionTitle)
            return
        }

        for section in sections {
            if let sidebarItem = section.items.first(where: { "\($0.name)|\(sections.firstIndex(where: { $0.title == section.title }) ?? 0)" == item || $0.name == item }) {
                sidebarDelegate?.sidebar(self, didSelectURL: sidebarItem.url)
                return
            }
        }
    }

    // MARK: - NSOutlineViewDataSource

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        if item == nil { return sections.count }
        if let title = item as? String,
           let section = sections.first(where: { $0.title == title }) {
            return visibleItemCount(for: section)
        }
        return 0
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        if item == nil { return sections[index].title }
        if let title = item as? String,
           let section = sections.first(where: { $0.title == title }) {
            let sectionIndex = sections.firstIndex(where: { $0.title == title }) ?? 0
            let visibleCount = visibleItemCount(for: section)

            // Last row is "Show More/Less" if section is collapsible
            if section.collapsible && index == visibleCount - 1 {
                return "\(showMorePrefix)\(title)"
            }
            return "\(section.items[index].name)|\(sectionIndex)"
        }
        return ""
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        if let title = item as? String {
            return sections.contains(where: { $0.title == title })
        }
        return false
    }

    // MARK: - NSOutlineViewDelegate

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let itemString = item as? String else { return nil }

        // Section header
        if sections.contains(where: { $0.title == itemString }) {
            let cell = NSTableCellView()
            let textField = NSTextField(labelWithString: itemString.uppercased())
            textField.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
            textField.textColor = .secondaryLabelColor
            textField.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(textField)
            cell.textField = textField
            NSLayoutConstraint.activate([
                textField.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
                textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
            ])
            return cell
        }

        // "Show More" / "Show Less" row
        if isShowMoreRow(itemString) {
            let sectionTitle = String(itemString.dropFirst(showMorePrefix.count))
            let isExpanded = expandedSections.contains(sectionTitle)
            let label = isExpanded ? "Show Less" : "Show More"

            let cell = NSTableCellView()
            let textField = NSTextField(labelWithString: label)
            textField.font = NSFont.systemFont(ofSize: 12)
            textField.textColor = .controlAccentColor
            textField.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(textField)
            cell.textField = textField
            NSLayoutConstraint.activate([
                textField.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 24),
                textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
            ])
            return cell
        }

        // Sidebar item
        let components = itemString.split(separator: "|", maxSplits: 1)
        let name = String(components[0])
        let sectionIndex = components.count > 1 ? Int(components[1]) ?? 0 : 0

        guard sectionIndex < sections.count,
              let sidebarItem = sections[sectionIndex].items.first(where: { $0.name == name }) else {
            return nil
        }

        let cell = NSTableCellView()

        let imageView = NSImageView()
        imageView.image = sidebarItem.icon
        imageView.image?.size = NSSize(width: 16, height: 16)
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.contentTintColor = .controlAccentColor

        let textField = NSTextField(labelWithString: sidebarItem.name)
        textField.font = NSFont.systemFont(ofSize: 13)
        textField.lineBreakMode = .byTruncatingTail
        textField.translatesAutoresizingMaskIntoConstraints = false

        cell.addSubview(imageView)
        cell.addSubview(textField)
        cell.imageView = imageView
        cell.textField = textField

        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
            imageView.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            imageView.widthAnchor.constraint(equalToConstant: 16),
            imageView.heightAnchor.constraint(equalToConstant: 16),
            textField.leadingAnchor.constraint(equalTo: imageView.trailingAnchor, constant: 6),
            textField.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
            textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])

        return cell
    }

    func outlineView(_ outlineView: NSOutlineView, isGroupItem item: Any) -> Bool {
        if let title = item as? String {
            return sections.contains(where: { $0.title == title })
        }
        return false
    }

    func outlineView(_ outlineView: NSOutlineView, shouldSelectItem item: Any) -> Bool {
        if let title = item as? String {
            if sections.contains(where: { $0.title == title }) { return false }
            if isShowMoreRow(title) { return false }
        }
        return true
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        let row = outlineView.selectedRow
        guard row >= 0, let item = outlineView.item(atRow: row) as? String else { return }

        let components = item.split(separator: "|", maxSplits: 1)
        let name = String(components[0])
        let sectionIndex = components.count > 1 ? Int(components[1]) ?? 0 : 0

        guard sectionIndex < sections.count,
              let sidebarItem = sections[sectionIndex].items.first(where: { $0.name == name }) else {
            return
        }
        sidebarDelegate?.sidebar(self, didSelectURL: sidebarItem.url)
    }
}
