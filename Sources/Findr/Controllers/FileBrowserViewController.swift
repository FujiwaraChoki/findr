import AppKit
import QuickLookUI

protocol FileBrowserDelegate: AnyObject {
    func fileBrowser(_ browser: FileBrowserViewController, didNavigateTo url: URL)
    func fileBrowser(_ browser: FileBrowserViewController, titleDidChange title: String)
}

final class FileBrowserViewController: NSViewController,
    NSTableViewDataSource, NSTableViewDelegate,
    PathBarDelegate, SearchEngineDelegate,
    QLPreviewPanelDataSource, QLPreviewPanelDelegate {

    weak var browserDelegate: FileBrowserDelegate?

    private(set) var currentURL: URL
    private var items: [FileItem] = []
    private var allItems: [FileItem] = []
    private var showHiddenFiles = false

    // Navigation
    private var backStack: [URL] = []
    private var forwardStack: [URL] = []
    var canGoBack: Bool { !backStack.isEmpty }
    var canGoForward: Bool { !forwardStack.isEmpty }

    // Sorting
    private var sortKeyPath: String = "name"
    private var sortAscending: Bool = true

    // Search
    private let searchEngine = SearchEngine()
    private var isSearching = false
    private var searchText: String = ""

    // File watching
    private var directoryMonitor: DispatchSourceFileSystemObject?

    // Views
    private let tableView = NSTableView()
    private let scrollView = NSScrollView()
    private let pathBar = PathBarControl()
    private let statusBar = StatusBarView()

    // Column identifiers
    private let colName = NSUserInterfaceItemIdentifier("name")
    private let colDateModified = NSUserInterfaceItemIdentifier("dateModified")
    private let colSize = NSUserInterfaceItemIdentifier("size")
    private let colKind = NSUserInterfaceItemIdentifier("kind")

    init(url: URL) {
        self.currentURL = url
        super.init(nibName: nil, bundle: nil)
        self.title = url.lastPathComponent
        searchEngine.delegate = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    override func loadView() {
        view = NSView()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupTableView()
        setupLayout()
        loadDirectory(url: currentURL, addToHistory: false)
        startMonitoring()
    }

    // MARK: - Setup

    private func setupTableView() {
        let nameCol = NSTableColumn(identifier: colName)
        nameCol.title = "Name"
        nameCol.width = 300
        nameCol.minWidth = 150
        nameCol.sortDescriptorPrototype = NSSortDescriptor(key: "name", ascending: true,
                                                            selector: #selector(NSString.localizedStandardCompare(_:)))

        let dateCol = NSTableColumn(identifier: colDateModified)
        dateCol.title = "Date Modified"
        dateCol.width = 160
        dateCol.minWidth = 100
        dateCol.sortDescriptorPrototype = NSSortDescriptor(key: "dateModified", ascending: false)

        let sizeCol = NSTableColumn(identifier: colSize)
        sizeCol.title = "Size"
        sizeCol.width = 80
        sizeCol.minWidth = 60
        sizeCol.sortDescriptorPrototype = NSSortDescriptor(key: "size", ascending: false)

        let kindCol = NSTableColumn(identifier: colKind)
        kindCol.title = "Kind"
        kindCol.width = 120
        kindCol.minWidth = 80
        kindCol.sortDescriptorPrototype = NSSortDescriptor(key: "kind", ascending: true,
                                                            selector: #selector(NSString.localizedStandardCompare(_:)))

        tableView.addTableColumn(nameCol)
        tableView.addTableColumn(dateCol)
        tableView.addTableColumn(sizeCol)
        tableView.addTableColumn(kindCol)

        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = 22
        tableView.intercellSpacing = NSSize(width: 8, height: 0)
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.allowsMultipleSelection = true
        tableView.allowsColumnReordering = true
        tableView.allowsColumnResizing = true
        tableView.doubleAction = #selector(doubleClickAction(_:))
        tableView.target = self
        tableView.style = .inset
        tableView.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle

        // Register for drag and drop
        tableView.registerForDraggedTypes([.fileURL])
        tableView.setDraggingSourceOperationMask([.copy, .move], forLocal: false)

        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
    }

    private func setupLayout() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        pathBar.translatesAutoresizingMaskIntoConstraints = false
        statusBar.translatesAutoresizingMaskIntoConstraints = false

        pathBar.delegate = self

        view.addSubview(pathBar)
        view.addSubview(scrollView)
        view.addSubview(statusBar)

        NSLayoutConstraint.activate([
            pathBar.topAnchor.constraint(equalTo: view.topAnchor),
            pathBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            pathBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            scrollView.topAnchor.constraint(equalTo: pathBar.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: statusBar.topAnchor),

            statusBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            statusBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            statusBar.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    // MARK: - Directory Loading

    func loadDirectory(url: URL, addToHistory: Bool = true) {
        if addToHistory && url != currentURL {
            backStack.append(currentURL)
            forwardStack.removeAll()
        }

        stopMonitoring()
        currentURL = url
        title = url.lastPathComponent

        let fm = FileManager.default
        let keys: [URLResourceKey] = [
            .isDirectoryKey, .isPackageKey, .isHiddenKey, .isSymbolicLinkKey,
            .fileSizeKey, .contentModificationDateKey, .creationDateKey,
            .localizedTypeDescriptionKey, .effectiveIconKey
        ]

        var loaded: [FileItem] = []
        if let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: [.skipsSubdirectoryDescendants, .skipsPackageDescendants]
        ) {
            for case let fileURL as URL in enumerator {
                loaded.append(FileItem(url: fileURL))
            }
        }

        allItems = loaded
        applyFilter()

        pathBar.update(url: url)
        browserDelegate?.fileBrowser(self, didNavigateTo: url)
        browserDelegate?.fileBrowser(self, titleDidChange: url.lastPathComponent)

        startMonitoring()
    }

    private func applyFilter() {
        var filtered = allItems
        if !showHiddenFiles {
            filtered = filtered.filter { !$0.isHidden }
        }
        if !searchText.isEmpty {
            filtered = searchEngine.filterLocally(items: filtered, searchText: searchText)
        }
        items = sortItems(filtered)
        tableView.reloadData()
        updateStatusBar()
    }

    private func sortItems(_ items: [FileItem]) -> [FileItem] {
        var sorted = items
        // Directories first
        sorted.sort { a, b in
            if a.isDirectory != b.isDirectory {
                return a.isDirectory && !a.isPackage
            }
            switch sortKeyPath {
            case "name":
                let result = a.name.localizedStandardCompare(b.name)
                return sortAscending ? result == .orderedAscending : result == .orderedDescending
            case "dateModified":
                return sortAscending ? a.dateModified < b.dateModified : a.dateModified > b.dateModified
            case "size":
                return sortAscending ? a.size < b.size : a.size > b.size
            case "kind":
                let result = a.kind.localizedStandardCompare(b.kind)
                return sortAscending ? result == .orderedAscending : result == .orderedDescending
            default:
                return a.name.localizedStandardCompare(b.name) == .orderedAscending
            }
        }
        return sorted
    }

    private func updateStatusBar() {
        let selectedCount = tableView.selectedRowIndexes.count
        var freeSpace: Int64?
        if let values = try? currentURL.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let available = values.volumeAvailableCapacityForImportantUsage {
            freeSpace = available
        }
        statusBar.update(itemCount: items.count, selectedCount: selectedCount, availableSpace: freeSpace)
    }

    // MARK: - File Monitoring

    private func startMonitoring() {
        let fd = open(currentURL.path, O_EVTONLY)
        guard fd >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            self?.refreshDirectory()
        }
        source.setCancelHandler {
            close(fd)
        }
        source.resume()
        directoryMonitor = source
    }

    private func stopMonitoring() {
        directoryMonitor?.cancel()
        directoryMonitor = nil
    }

    func refreshDirectory() {
        let selectedURLs = tableView.selectedRowIndexes.compactMap { items[safe: $0]?.url }
        loadDirectory(url: currentURL, addToHistory: false)

        // Restore selection
        var newSelection = IndexSet()
        for url in selectedURLs {
            if let idx = items.firstIndex(where: { $0.url == url }) {
                newSelection.insert(idx)
            }
        }
        if !newSelection.isEmpty {
            tableView.selectRowIndexes(newSelection, byExtendingSelection: false)
        }
    }

    // MARK: - Navigation

    func goBack() {
        guard let prev = backStack.popLast() else { return }
        forwardStack.append(currentURL)
        loadDirectory(url: prev, addToHistory: false)
    }

    func goForward() {
        guard let next = forwardStack.popLast() else { return }
        backStack.append(currentURL)
        loadDirectory(url: next, addToHistory: false)
    }

    func goUp() {
        let parent = currentURL.deletingLastPathComponent()
        if parent != currentURL {
            loadDirectory(url: parent)
        }
    }

    func goToURL(_ url: URL) {
        loadDirectory(url: url)
    }

    private func openSelectedItem() {
        guard let row = tableView.selectedRowIndexes.first,
              let item = items[safe: row] else { return }
        openItem(item)
    }

    private func openItem(_ item: FileItem) {
        if item.isDirectory && !item.isPackage {
            loadDirectory(url: item.url)
        } else {
            NSWorkspace.shared.open(item.url)
        }
    }

    // MARK: - Search

    func performSearch(_ text: String) {
        searchText = text
        if text.isEmpty {
            isSearching = false
            searchEngine.stopSearch()
            applyFilter()
        } else {
            isSearching = true
            applyFilter()
            // Also kick off a deep search for subdirectories
            searchEngine.searchDeep(text: text, in: currentURL)
        }
    }

    // MARK: - File Operations

    func createNewFolder() {
        let fm = FileManager.default
        var name = "untitled folder"
        var url = currentURL.appendingPathComponent(name)
        var counter = 2
        while fm.fileExists(atPath: url.path) {
            name = "untitled folder \(counter)"
            url = currentURL.appendingPathComponent(name)
            counter += 1
        }

        do {
            try fm.createDirectory(at: url, withIntermediateDirectories: false)
            refreshDirectory()
            // Select and start renaming
            if let idx = items.firstIndex(where: { $0.url == url }) {
                tableView.selectRowIndexes(IndexSet(integer: idx), byExtendingSelection: false)
                tableView.scrollRowToVisible(idx)
                // Begin editing after a short delay
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                    self?.beginRenaming()
                }
            }
        } catch {
            showError("Could not create folder: \(error.localizedDescription)")
        }
    }

    func moveToTrash() {
        let selected = tableView.selectedRowIndexes.compactMap { items[safe: $0] }
        guard !selected.isEmpty else { return }

        for item in selected {
            do {
                try FileManager.default.trashItem(at: item.url, resultingItemURL: nil)
            } catch {
                showError("Could not trash \(item.name): \(error.localizedDescription)")
            }
        }
        refreshDirectory()
    }

    func beginRenaming() {
        guard tableView.selectedRow >= 0 else { return }
        let col = tableView.column(withIdentifier: colName)
        guard col >= 0 else { return }
        tableView.editColumn(col, row: tableView.selectedRow, with: nil, select: true)
    }

    func toggleHiddenFiles() {
        showHiddenFiles.toggle()
        applyFilter()
    }

    func copySelectedItems() {
        let urls: [NSURL] = tableView.selectedRowIndexes.compactMap { idx in
            guard let url = items[safe: idx]?.url else { return nil }
            return url as NSURL
        }
        guard !urls.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects(urls)
    }

    var selectedItems: [FileItem] {
        tableView.selectedRowIndexes.compactMap { items[safe: $0] }
    }

    // MARK: - Quick Look

    func toggleQuickLook() {
        if let panel = QLPreviewPanel.shared() {
            if panel.isVisible {
                panel.orderOut(nil)
            } else {
                panel.makeKeyAndOrderFront(nil)
            }
        }
    }

    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }

    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = self
        panel.delegate = self
    }

    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = nil
        panel.delegate = nil
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        max(tableView.selectedRowIndexes.count, 1)
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        let selectedRows = Array(tableView.selectedRowIndexes)
        guard let row = selectedRows[safe: index], let item = items[safe: row] else { return nil }
        return item.url as NSURL
    }

    // MARK: - Actions

    @objc private func doubleClickAction(_ sender: Any?) {
        let row = tableView.clickedRow
        guard row >= 0, let item = items[safe: row] else { return }
        openItem(item)
    }

    // MARK: - Keyboard

    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        switch event.keyCode {
        case 36: // Return - rename
            if flags.isEmpty && tableView.selectedRow >= 0 {
                beginRenaming()
                return
            }
        case 49: // Space - Quick Look
            if flags.isEmpty {
                toggleQuickLook()
                return
            }
        case 51: // Delete/Backspace
            if flags.contains(.command) {
                moveToTrash()
                return
            } else if flags.isEmpty {
                goUp()
                return
            }
        case 124: // Right arrow
            if flags.isEmpty {
                openSelectedItem()
                return
            }
        case 123: // Left arrow
            if flags.isEmpty {
                goUp()
                return
            }
        case 125: // Down arrow (handled by table view, but vim 'j')
            break
        case 126: // Up arrow (handled by table view, but vim 'k')
            break
        default:
            break
        }

        // Vim-style navigation
        if flags.isEmpty, let chars = event.characters {
            switch chars {
            case "j":
                moveSelection(by: 1)
                return
            case "k":
                moveSelection(by: -1)
                return
            case "l":
                openSelectedItem()
                return
            case "h":
                goUp()
                return
            case "g":
                // gg = go to top (we'll just do single g = top for simplicity)
                tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
                tableView.scrollRowToVisible(0)
                return
            case "G":
                let last = items.count - 1
                if last >= 0 {
                    tableView.selectRowIndexes(IndexSet(integer: last), byExtendingSelection: false)
                    tableView.scrollRowToVisible(last)
                }
                return
            case ".":
                if flags.contains(.command) || flags.contains(.shift) {
                    toggleHiddenFiles()
                    return
                }
            default:
                break
            }
        }

        super.keyDown(with: event)
    }

    private func moveSelection(by offset: Int) {
        let current = tableView.selectedRow
        let next = max(0, min(items.count - 1, current + offset))
        tableView.selectRowIndexes(IndexSet(integer: next), byExtendingSelection: false)
        tableView.scrollRowToVisible(next)
    }

    // MARK: - NSTableViewDataSource

    func numberOfRows(in tableView: NSTableView) -> Int {
        items.count
    }

    func tableView(_ tableView: NSTableView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
        guard let descriptor = tableView.sortDescriptors.first else { return }
        sortKeyPath = descriptor.key ?? "name"
        sortAscending = descriptor.ascending
        items = sortItems(items)
        tableView.reloadData()
    }

    // MARK: - NSTableViewDelegate

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let column = tableColumn, let item = items[safe: row] else { return nil }

        let identifier = column.identifier

        if identifier == colName {
            let cell = tableView.makeView(withIdentifier: identifier, owner: nil) as? NSTableCellView
                ?? makeNameCell(identifier: identifier)

            cell.textField?.stringValue = item.name
            cell.imageView?.image = item.icon
            cell.textField?.isEditable = true
            cell.textField?.delegate = self
            cell.textField?.tag = row
            return cell
        }

        let cell = tableView.makeView(withIdentifier: identifier, owner: nil) as? NSTableCellView
            ?? makeTextCell(identifier: identifier)

        switch identifier {
        case colDateModified:
            cell.textField?.stringValue = item.displayDate
        case colSize:
            cell.textField?.stringValue = item.displaySize
            cell.textField?.alignment = .right
        case colKind:
            cell.textField?.stringValue = item.kind
        default:
            break
        }

        cell.textField?.textColor = .secondaryLabelColor
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        updateStatusBar()
        if QLPreviewPanel.sharedPreviewPanelExists(),
           let panel = QLPreviewPanel.shared(), panel.isVisible {
            panel.reloadData()
        }
    }

    private func makeNameCell(identifier: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = identifier

        let imageView = NSImageView()
        imageView.translatesAutoresizingMaskIntoConstraints = false

        let textField = NSTextField()
        textField.isBordered = false
        textField.drawsBackground = false
        textField.isEditable = false
        textField.lineBreakMode = .byTruncatingTail
        textField.font = NSFont.systemFont(ofSize: 13)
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
            textField.leadingAnchor.constraint(equalTo: imageView.trailingAnchor, constant: 4),
            textField.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
            textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])

        return cell
    }

    private func makeTextCell(identifier: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = identifier

        let textField = NSTextField(labelWithString: "")
        textField.font = NSFont.systemFont(ofSize: 12)
        textField.lineBreakMode = .byTruncatingTail
        textField.translatesAutoresizingMaskIntoConstraints = false

        cell.addSubview(textField)
        cell.textField = textField

        NSLayoutConstraint.activate([
            textField.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
            textField.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
            textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])

        return cell
    }

    // MARK: - SearchEngineDelegate

    func searchEngine(_ engine: SearchEngine, didFindResults results: [FileItem]) {
        guard isSearching else { return }
        // Merge deep search results with local results
        var urlSet = Set(items.map { $0.url })
        var merged = items
        for item in results {
            if !urlSet.contains(item.url) {
                merged.append(item)
                urlSet.insert(item.url)
            }
        }
        items = sortItems(merged)
        tableView.reloadData()
        updateStatusBar()
    }

    func searchEngineDidStartSearching(_ engine: SearchEngine) {}
    func searchEngineDidFinishSearching(_ engine: SearchEngine) {}

    // MARK: - PathBarDelegate

    func pathBar(_ pathBar: PathBarControl, didClickComponent url: URL) {
        loadDirectory(url: url)
    }

    // MARK: - Errors

    private func showError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Error"
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.runModal()
    }

    deinit {
        stopMonitoring()
        searchEngine.stopSearch()
    }
}

// MARK: - NSTextFieldDelegate (Renaming)

extension FileBrowserViewController: NSTextFieldDelegate {
    func control(_ control: NSControl, textShouldEndEditing fieldEditor: NSText) -> Bool {
        guard let textField = control as? NSTextField else { return true }
        let row = textField.tag
        guard let item = items[safe: row] else { return true }

        let newName = textField.stringValue.trimmingCharacters(in: .whitespaces)
        guard !newName.isEmpty, newName != item.name else { return true }

        let newURL = item.url.deletingLastPathComponent().appendingPathComponent(newName)
        do {
            try FileManager.default.moveItem(at: item.url, to: newURL)
        } catch {
            showError("Could not rename: \(error.localizedDescription)")
            textField.stringValue = item.name
        }
        return true
    }
}

// MARK: - Safe Array Access

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
