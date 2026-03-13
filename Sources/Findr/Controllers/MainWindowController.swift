import AppKit

final class MainWindowController: NSWindowController, NSToolbarDelegate,
    SidebarDelegate, FileBrowserDelegate, NSSearchFieldDelegate {

    private let splitViewController = NSSplitViewController()
    private let sidebarVC = SidebarViewController()
    private(set) var fileBrowserVC: FileBrowserViewController

    // Terminal
    private let outerSplitVC = NSSplitViewController()
    private var terminalVC: TerminalViewController?
    private var terminalSplitItem: NSSplitViewItem?
    private(set) var isTerminalVisible = false

    private var searchField: NSSearchField?
    private var backButton: NSButton?
    private var forwardButton: NSButton?

    // Toolbar identifiers
    private let toolbarIdentifier = NSToolbar.Identifier("MainToolbar")
    private let navGroupID = NSToolbarItem.Identifier("navGroup")
    private let searchID = NSToolbarItem.Identifier("search")
    private let viewToggleID = NSToolbarItem.Identifier("viewToggle")

    convenience init() {
        self.init(url: FileManager.default.homeDirectoryForCurrentUser)
    }

    init(url: URL) {
        fileBrowserVC = FileBrowserViewController(url: url)
        super.init(window: nil)
        setupWindow()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    private func setupWindow() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 900, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Findr"
        window.titleVisibility = .visible
        window.titlebarAppearsTransparent = false
        window.isMovableByWindowBackground = false
        window.center()
        window.setFrameAutosaveName("FindrMainWindow")
        window.tabbingMode = .preferred
        window.tabbingIdentifier = "FindrTab"
        window.minSize = NSSize(width: 500, height: 300)

        // Toolbar
        let toolbar = NSToolbar(identifier: toolbarIdentifier)
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        window.toolbar = toolbar

        // Horizontal split: sidebar | file browser
        sidebarVC.sidebarDelegate = self
        fileBrowserVC.browserDelegate = self

        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebarVC)
        sidebarItem.minimumThickness = 150
        sidebarItem.maximumThickness = 300
        sidebarItem.canCollapse = true

        let contentItem = NSSplitViewItem(viewController: fileBrowserVC)
        contentItem.minimumThickness = 300

        splitViewController.addSplitViewItem(sidebarItem)
        splitViewController.addSplitViewItem(contentItem)

        // Vertical outer split: file browser area (top) | terminal (bottom)
        outerSplitVC.splitView.isVertical = false

        let topItem = NSSplitViewItem(viewController: splitViewController)
        topItem.minimumThickness = 200
        outerSplitVC.addSplitViewItem(topItem)

        window.contentViewController = outerSplitVC
        self.window = window
    }

    // MARK: - Tab Support

    func newTab() {
        guard let currentWindow = window else { return }
        let newWC = MainWindowController(url: fileBrowserVC.currentURL)
        newWC.showWindow(nil)
        if let newWindow = newWC.window {
            currentWindow.addTabbedWindow(newWindow, ordered: .above)
            newWindow.makeKeyAndOrderFront(nil)
        }
    }

    // MARK: - NSToolbarDelegate

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        switch itemIdentifier {
        case navGroupID:
            let back = NSButton(image: NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Back")!,
                                target: self, action: #selector(goBack(_:)))
            back.bezelStyle = .texturedRounded
            back.isBordered = false

            let forward = NSButton(image: NSImage(systemSymbolName: "chevron.right", accessibilityDescription: "Forward")!,
                                   target: self, action: #selector(goForward(_:)))
            forward.bezelStyle = .texturedRounded
            forward.isBordered = false

            backButton = back
            forwardButton = forward
            updateNavButtons()

            let group = NSToolbarItemGroup(itemIdentifier: navGroupID)
            let backItem = NSToolbarItem(itemIdentifier: NSToolbarItem.Identifier("back"))
            backItem.view = back
            let fwdItem = NSToolbarItem(itemIdentifier: NSToolbarItem.Identifier("forward"))
            fwdItem.view = forward

            group.subitems = [backItem, fwdItem]
            group.label = "Navigation"
            group.paletteLabel = "Navigation"
            return group

        case searchID:
            let item = NSSearchToolbarItem(itemIdentifier: searchID)
            item.searchField.delegate = self
            item.searchField.placeholderString = "Search"
            item.searchField.sendsSearchStringImmediately = true
            item.searchField.sendsWholeSearchString = false
            searchField = item.searchField
            return item

        case viewToggleID:
            let item = NSToolbarItem(itemIdentifier: viewToggleID)
            let button = NSButton(image: NSImage(systemSymbolName: "eye", accessibilityDescription: "Toggle Hidden Files")!,
                                  target: self, action: #selector(toggleHiddenFiles(_:)))
            button.bezelStyle = .texturedRounded
            button.isBordered = false
            button.toolTip = "Toggle Hidden Files (Cmd+Shift+.)"
            item.view = button
            item.label = "Hidden Files"
            item.paletteLabel = "Hidden Files"
            return item

        default:
            return nil
        }
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [navGroupID, .flexibleSpace, searchID]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [navGroupID, searchID, viewToggleID, .flexibleSpace, .space]
    }

    // MARK: - Navigation Actions

    @objc func goBack(_ sender: Any?) {
        fileBrowserVC.goBack()
        updateNavButtons()
    }

    @objc func goForward(_ sender: Any?) {
        fileBrowserVC.goForward()
        updateNavButtons()
    }

    @objc func goUp(_ sender: Any?) {
        fileBrowserVC.goUp()
    }

    @objc func goToFolder(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = "Go to Folder"
        alert.informativeText = "Enter the path of the folder you want to open:"
        alert.addButton(withTitle: "Go")
        alert.addButton(withTitle: "Cancel")

        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 400, height: 24))
        input.stringValue = fileBrowserVC.currentURL.path
        input.placeholderString = "/path/to/folder"
        alert.accessoryView = input

        guard let window = window else { return }
        alert.beginSheetModal(for: window) { [weak self] response in
            if response == .alertFirstButtonReturn {
                var path = input.stringValue
                if path.hasPrefix("~") {
                    path = path.replacingOccurrences(
                        of: "~",
                        with: FileManager.default.homeDirectoryForCurrentUser.path,
                        range: path.range(of: "~")
                    )
                }
                let url = URL(fileURLWithPath: path)
                var isDir: ObjCBool = false
                if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                    self?.fileBrowserVC.goToURL(url)
                } else {
                    let err = NSAlert()
                    err.messageText = "Folder not found"
                    err.informativeText = "The path \"\(path)\" does not exist or is not a folder."
                    err.runModal()
                }
            }
        }
    }

    @objc func toggleHiddenFiles(_ sender: Any?) {
        fileBrowserVC.toggleHiddenFiles()
    }

    @objc func newFolder(_ sender: Any?) {
        fileBrowserVC.createNewFolder()
    }

    @objc func moveToTrash(_ sender: Any?) {
        fileBrowserVC.moveToTrash()
    }

    @objc func toggleSidebar(_ sender: Any?) {
        if splitViewController.splitViewItems.count > 0 {
            let sidebarItem = splitViewController.splitViewItems[0]
            sidebarItem.animator().isCollapsed = !sidebarItem.isCollapsed
        }
    }

    @objc func toggleTerminal(_ sender: Any?) {
        if isTerminalVisible {
            hideTerminal()
        } else {
            showTerminal()
        }
    }

    private func showTerminal() {
        guard !isTerminalVisible else { return }

        let dir = fileBrowserVC.currentURL.path
        let tvc = TerminalViewController(workingDirectory: dir)
        terminalVC = tvc

        let item = NSSplitViewItem(viewController: tvc)
        item.minimumThickness = 100
        item.canCollapse = true
        terminalSplitItem = item
        outerSplitVC.addSplitViewItem(item)

        // Set initial height to ~1/3 of window
        if let windowHeight = window?.contentView?.bounds.height {
            outerSplitVC.splitView.setPosition(windowHeight * 0.65, ofDividerAt: 0)
        }

        isTerminalVisible = true

        // Focus the terminal
        DispatchQueue.main.async {
            tvc.focusTerminal()
        }
    }

    private func hideTerminal() {
        guard isTerminalVisible, let item = terminalSplitItem else { return }
        outerSplitVC.removeSplitViewItem(item)
        terminalVC = nil
        terminalSplitItem = nil
        isTerminalVisible = false

        // Return focus to file browser
        window?.makeFirstResponder(nil)
    }

    @objc func focusSearch(_ sender: Any?) {
        searchField?.becomeFirstResponder()
    }

    @objc func copyFiles(_ sender: Any?) {
        fileBrowserVC.copySelectedItems()
    }

    private func updateNavButtons() {
        backButton?.isEnabled = fileBrowserVC.canGoBack
        forwardButton?.isEnabled = fileBrowserVC.canGoForward
    }

    // MARK: - NSSearchFieldDelegate

    func controlTextDidChange(_ obj: Notification) {
        guard let field = obj.object as? NSSearchField else { return }
        fileBrowserVC.performSearch(field.stringValue)
    }

    func searchFieldDidStartSearching(_ sender: NSSearchField) {}

    func searchFieldDidEndSearching(_ sender: NSSearchField) {
        fileBrowserVC.performSearch("")
    }

    // MARK: - SidebarDelegate

    func sidebar(_ sidebar: SidebarViewController, didSelectURL url: URL) {
        fileBrowserVC.goToURL(url)
    }

    // MARK: - FileBrowserDelegate

    func fileBrowser(_ browser: FileBrowserViewController, didNavigateTo url: URL) {
        window?.title = url.lastPathComponent
        sidebarVC.highlightURL(url)
        updateNavButtons()
    }

    func fileBrowser(_ browser: FileBrowserViewController, titleDidChange title: String) {
        window?.title = title
        window?.tab.title = title
    }
}
