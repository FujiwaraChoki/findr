import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var windowControllers: [MainWindowController] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMainMenu()
        let wc = createNewWindow()
        wc.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            let wc = createNewWindow()
            wc.showWindow(nil)
        }
        return true
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    @discardableResult
    private func createNewWindow(url: URL? = nil) -> MainWindowController {
        let wc: MainWindowController
        if let url = url {
            wc = MainWindowController(url: url)
        } else {
            wc = MainWindowController()
        }
        windowControllers.append(wc)
        return wc
    }

    // MARK: - Menu Construction

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // App menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Findr",
                        action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
                        keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Findr",
                        action: #selector(NSApplication.hide(_:)),
                        keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: "Hide Others",
                                         action: #selector(NSApplication.hideOtherApplications(_:)),
                                         keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "Show All",
                        action: #selector(NSApplication.unhideAllApplications(_:)),
                        keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Findr",
                        action: #selector(NSApplication.terminate(_:)),
                        keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // File menu
        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: "File")
        fileMenu.addItem(withTitle: "New Window",
                         action: #selector(newWindow(_:)),
                         keyEquivalent: "n")
        fileMenu.addItem(withTitle: "New Tab",
                         action: #selector(newTab(_:)),
                         keyEquivalent: "t")
        fileMenu.addItem(withTitle: "Close Tab",
                         action: #selector(closeTab(_:)),
                         keyEquivalent: "w")
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "New Folder",
                         action: #selector(newFolder(_:)),
                         keyEquivalent: "N")
        fileMenu.addItem(.separator())

        let trashItem = NSMenuItem(title: "Move to Trash",
                                   action: #selector(moveToTrash(_:)),
                                   keyEquivalent: "\u{08}")
        trashItem.keyEquivalentModifierMask = [.command]
        fileMenu.addItem(trashItem)

        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        // Edit menu
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(copyFiles(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenu.addItem(.separator())

        let findItem = NSMenuItem(title: "Find…", action: #selector(focusSearch(_:)), keyEquivalent: "f")
        editMenu.addItem(findItem)

        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // View menu
        let viewMenuItem = NSMenuItem()
        let viewMenu = NSMenu(title: "View")

        let toggleSidebarItem = NSMenuItem(title: "Toggle Sidebar",
                                           action: #selector(toggleSidebar(_:)),
                                           keyEquivalent: "s")
        toggleSidebarItem.keyEquivalentModifierMask = [.command, .control]
        viewMenu.addItem(toggleSidebarItem)

        let toggleHiddenItem = NSMenuItem(title: "Show Hidden Files",
                                          action: #selector(toggleHiddenFiles(_:)),
                                          keyEquivalent: ".")
        toggleHiddenItem.keyEquivalentModifierMask = [.command, .shift]
        viewMenu.addItem(toggleHiddenItem)

        viewMenu.addItem(.separator())

        let toggleTerminalItem = NSMenuItem(title: "Toggle Terminal",
                                            action: #selector(toggleTerminal(_:)),
                                            keyEquivalent: ".")
        toggleTerminalItem.keyEquivalentModifierMask = [.command]
        viewMenu.addItem(toggleTerminalItem)

        viewMenu.addItem(.separator())
        viewMenu.addItem(withTitle: "Refresh",
                         action: #selector(refreshDirectory(_:)),
                         keyEquivalent: "r")

        viewMenuItem.submenu = viewMenu
        mainMenu.addItem(viewMenuItem)

        // Go menu
        let goMenuItem = NSMenuItem()
        let goMenu = NSMenu(title: "Go")
        goMenu.addItem(withTitle: "Back",
                       action: #selector(goBack(_:)),
                       keyEquivalent: "[")
        goMenu.addItem(withTitle: "Forward",
                       action: #selector(goForward(_:)),
                       keyEquivalent: "]")

        let enclosingItem = NSMenuItem(title: "Enclosing Folder",
                                       action: #selector(goUp(_:)),
                                       keyEquivalent: String(Character(Unicode.Scalar(0xF700)!))) // Up arrow
        enclosingItem.keyEquivalentModifierMask = [.command]
        goMenu.addItem(enclosingItem)

        goMenu.addItem(.separator())
        goMenu.addItem(withTitle: "Home",
                       action: #selector(goHome(_:)),
                       keyEquivalent: "H")
        goMenu.addItem(withTitle: "Desktop",
                       action: #selector(goDesktop(_:)),
                       keyEquivalent: "D")
        goMenu.addItem(withTitle: "Downloads",
                       action: #selector(goDownloads(_:)),
                       keyEquivalent: "L")
        goMenu.addItem(.separator())

        let goToFolderItem = NSMenuItem(title: "Go to Folder…",
                                        action: #selector(goToFolder(_:)),
                                        keyEquivalent: "g")
        goToFolderItem.keyEquivalentModifierMask = [.command, .shift]
        goMenu.addItem(goToFolderItem)

        goMenuItem.submenu = goMenu
        mainMenu.addItem(goMenuItem)

        // Window menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize",
                           action: #selector(NSWindow.miniaturize(_:)),
                           keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoom",
                           action: #selector(NSWindow.zoom(_:)),
                           keyEquivalent: "")
        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: "Bring All to Front",
                           action: #selector(NSApplication.arrangeInFront(_:)),
                           keyEquivalent: "")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)
        NSApp.windowsMenu = windowMenu

        // Help menu
        let helpMenuItem = NSMenuItem()
        let helpMenu = NSMenu(title: "Help")
        helpMenuItem.submenu = helpMenu
        mainMenu.addItem(helpMenuItem)
        NSApp.helpMenu = helpMenu

        NSApp.mainMenu = mainMenu
    }

    // MARK: - Menu Actions

    private var activeWindowController: MainWindowController? {
        if let window = NSApp.keyWindow {
            return windowControllers.first(where: { $0.window === window })
                ?? windowControllers.first(where: { $0.window?.tabbedWindows?.contains(window) == true })
        }
        return windowControllers.first
    }

    @objc func newWindow(_ sender: Any?) {
        let wc = createNewWindow()
        wc.showWindow(nil)
    }

    @objc func newTab(_ sender: Any?) {
        activeWindowController?.newTab()
    }

    @objc func closeTab(_ sender: Any?) {
        NSApp.keyWindow?.close()
    }

    @objc func newFolder(_ sender: Any?) {
        activeWindowController?.newFolder(sender)
    }

    @objc func moveToTrash(_ sender: Any?) {
        activeWindowController?.moveToTrash(sender)
    }

    @objc func copyFiles(_ sender: Any?) {
        activeWindowController?.copyFiles(sender)
    }

    @objc func focusSearch(_ sender: Any?) {
        activeWindowController?.focusSearch(sender)
    }

    @objc func toggleSidebar(_ sender: Any?) {
        activeWindowController?.toggleSidebar(sender)
    }

    @objc func toggleHiddenFiles(_ sender: Any?) {
        activeWindowController?.toggleHiddenFiles(sender)
    }

    @objc func toggleTerminal(_ sender: Any?) {
        activeWindowController?.toggleTerminal(sender)
    }

    @objc func refreshDirectory(_ sender: Any?) {
        // Forward to active file browser - handled via responder chain
    }

    @objc func goBack(_ sender: Any?) {
        activeWindowController?.goBack(sender)
    }

    @objc func goForward(_ sender: Any?) {
        activeWindowController?.goForward(sender)
    }

    @objc func goUp(_ sender: Any?) {
        activeWindowController?.goUp(sender)
    }

    @objc func goToFolder(_ sender: Any?) {
        activeWindowController?.goToFolder(sender)
    }

    @objc func goHome(_ sender: Any?) {
        activeWindowController?.fileBrowserVC.goToURL(FileManager.default.homeDirectoryForCurrentUser)
    }

    @objc func goDesktop(_ sender: Any?) {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
        activeWindowController?.fileBrowserVC.goToURL(url)
    }

    @objc func goDownloads(_ sender: Any?) {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
        activeWindowController?.fileBrowserVC.goToURL(url)
    }
}

