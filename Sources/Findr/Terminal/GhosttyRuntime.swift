import AppKit
import GhosttyKit

/// Singleton managing the libghostty app instance and runtime callbacks.
final class GhosttyRuntime {
    static let shared = GhosttyRuntime()

    private(set) var app: ghostty_app_t?
    private var config: ghostty_config_t?

    /// Notification posted when a surface's title changes.
    /// userInfo: ["surface": ghostty_surface_t, "title": String]
    static let titleChangedNotification = Notification.Name("GhosttyTitleChanged")

    /// Notification posted when a surface should close.
    static let surfaceClosedNotification = Notification.Name("GhostttySurfaceClosed")

    private init() {}

    func initialize() {
        guard app == nil else { return }

        let argc = UInt(CommandLine.argc)
        let argv = CommandLine.unsafeArgv
        _ = ghostty_init(argc, argv)

        guard let cfg = ghostty_config_new() else { return }
        ghostty_config_load_default_files(cfg)
        ghostty_config_load_recursive_files(cfg)
        ghostty_config_finalize(cfg)
        self.config = cfg

        var runtime = ghostty_runtime_config_s()
        runtime.userdata = Unmanaged.passUnretained(self).toOpaque()
        runtime.supports_selection_clipboard = false

        runtime.wakeup_cb = { _ in
            DispatchQueue.main.async {
                GhosttyRuntime.shared.tick()
            }
        }

        runtime.action_cb = { _, target, action in
            return GhosttyRuntime.shared.handleAction(target: target, action: action)
        }

        runtime.read_clipboard_cb = { _, location, state in
            let pasteboard = NSPasteboard.general
            guard let content = pasteboard.string(forType: .string) else { return false }

            // We need the surface to complete the request, but read_clipboard_cb
            // doesn't give us one directly. The state pointer is used to complete.
            // For now, get the focused surface from the key window.
            if let surface = GhosttyRuntime.shared.focusedSurface() {
                content.withCString { ptr in
                    ghostty_surface_complete_clipboard_request(surface, ptr, state, true)
                }
            }
            return true
        }

        runtime.confirm_read_clipboard_cb = { _, _, state, _ in
            // Auto-confirm clipboard reads
            if let surface = GhosttyRuntime.shared.focusedSurface() {
                let content = NSPasteboard.general.string(forType: .string) ?? ""
                content.withCString { ptr in
                    ghostty_surface_complete_clipboard_request(surface, ptr, state, true)
                }
            }
        }

        runtime.write_clipboard_cb = { _, location, contentPtr, count, _ in
            guard count > 0, let contentPtr = contentPtr else { return }
            let content = contentPtr.pointee
            guard let data = content.data, let mime = content.mime else { return }

            let mimeStr = String(cString: mime)
            let dataStr = String(cString: data)

            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            if mimeStr.contains("text") {
                pasteboard.setString(dataStr, forType: .string)
            }
        }

        runtime.close_surface_cb = { _, needsConfirm in
            DispatchQueue.main.async {
                NotificationCenter.default.post(
                    name: GhosttyRuntime.surfaceClosedNotification,
                    object: nil
                )
            }
        }

        if let created = ghostty_app_new(&runtime, cfg) {
            self.app = created
        }
    }

    func tick() {
        guard let app = app else { return }
        ghostty_app_tick(app)
    }

    func focusedSurface() -> ghostty_surface_t? {
        // Find the terminal view in the key window
        guard let window = NSApp.keyWindow else { return nil }
        return findTerminalSurface(in: window.contentView)
    }

    private func findTerminalSurface(in view: NSView?) -> ghostty_surface_t? {
        guard let view = view else { return nil }
        if let termView = view as? TerminalSurfaceView {
            return termView.surface
        }
        for subview in view.subviews {
            if let found = findTerminalSurface(in: subview) {
                return found
            }
        }
        return nil
    }

    private func handleAction(target: ghostty_target_s, action: ghostty_action_s) -> Bool {
        switch action.tag {
        case GHOSTTY_ACTION_SET_TITLE:
            if let titlePtr = action.action.set_title.title {
                let title = String(cString: titlePtr)
                var info: [String: Any] = ["title": title]
                if target.tag == GHOSTTY_TARGET_SURFACE {
                    info["surface"] = target.target.surface as Any
                }
                DispatchQueue.main.async {
                    NotificationCenter.default.post(
                        name: GhosttyRuntime.titleChangedNotification,
                        object: nil,
                        userInfo: info
                    )
                }
            }
            return true

        case GHOSTTY_ACTION_RENDER:
            return true

        case GHOSTTY_ACTION_CLOSE_WINDOW:
            DispatchQueue.main.async {
                NotificationCenter.default.post(
                    name: GhosttyRuntime.surfaceClosedNotification,
                    object: nil
                )
            }
            return true

        case GHOSTTY_ACTION_MOUSE_SHAPE:
            DispatchQueue.main.async {
                let shape = action.action.mouse_shape
                switch shape {
                case GHOSTTY_MOUSE_SHAPE_TEXT:
                    NSCursor.iBeam.set()
                case GHOSTTY_MOUSE_SHAPE_POINTER:
                    NSCursor.pointingHand.set()
                case GHOSTTY_MOUSE_SHAPE_DEFAULT:
                    NSCursor.arrow.set()
                default:
                    NSCursor.arrow.set()
                }
            }
            return true

        case GHOSTTY_ACTION_RING_BELL:
            NSSound.beep()
            return true

        case GHOSTTY_ACTION_OPEN_URL:
            if let urlPtr = action.action.open_url.url {
                let urlStr = String(cString: urlPtr)
                if let url = URL(string: urlStr) {
                    DispatchQueue.main.async {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
            return true

        case GHOSTTY_ACTION_COPY_TITLE_TO_CLIPBOARD:
            return true

        default:
            return false
        }
    }

    deinit {
        if let app = app { ghostty_app_free(app) }
        if let config = config { ghostty_config_free(config) }
    }
}
