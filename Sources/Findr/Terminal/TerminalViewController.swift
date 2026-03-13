import AppKit

/// View controller hosting an embedded ghostty terminal.
/// Opens a shell in the specified working directory.
final class TerminalViewController: NSViewController {
    private var terminalView: TerminalSurfaceView?
    private(set) var workingDirectory: String

    init(workingDirectory: String) {
        self.workingDirectory = workingDirectory
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not implemented")
    }

    override func loadView() {
        view = NSView()
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        GhosttyRuntime.shared.initialize()

        let tv = TerminalSurfaceView(workingDirectory: workingDirectory)
        tv.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tv)

        NSLayoutConstraint.activate([
            tv.topAnchor.constraint(equalTo: view.topAnchor),
            tv.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            tv.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tv.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])

        terminalView = tv
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        // Focus the terminal when it appears
        view.window?.makeFirstResponder(terminalView)
    }

    func updateWorkingDirectory(_ dir: String) {
        workingDirectory = dir
    }

    func focusTerminal() {
        view.window?.makeFirstResponder(terminalView)
    }

    deinit {
        terminalView?.closeSurface()
    }
}
