// Controlled native selection fixture. No API calls or clipboard contents logged.
import AppKit

@MainActor
struct ForcedCopyEnvironment: SelectionEnvironment {
    let base = MacSelectionEnvironment()
    var permitted: Bool { base.permitted }
    var frontmostPID: pid_t? { base.frontmostPID }
    var pasteboard: NSPasteboard { base.pasteboard }
    func selectedText(pid: pid_t) async -> AccessibleSelection { .unavailable }
    func waitForReleasedModifiers() async throws { try await base.waitForReleasedModifiers() }
    func sendCopy(pid: pid_t) throws { try base.sendCopy(pid: pid) }
    func pause() async throws { try await base.pause() }
}

@main
struct SelectionSmoke {
    @MainActor static func main() async throws {
        if CommandLine.arguments.contains("--fixture") {
            let app = NSApplication.shared
            app.setActivationPolicy(.regular)
            let menu = NSMenu()
            let edit = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
            let submenu = NSMenu(title: "Edit")
            submenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
            edit.submenu = submenu
            menu.addItem(edit)
            app.mainMenu = menu
            let window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 500, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
            let text = NSTextView(frame: window.contentView!.bounds)
            text.string = "Her countenance was calm."
            text.setSelectedRange((text.string as NSString).range(of: "countenance"))
            window.contentView = text
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(text)
            app.activate(ignoringOtherApps: true)
            app.run()
            return
        }
        let environment = MacSelectionEnvironment()
        guard environment.permitted else { print("SKIP: diagnostic lacks Accessibility permission"); exit(1) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
        process.arguments = ["--fixture"]
        try process.run()
        defer { process.terminate() }
        try await Task.sleep(for: .seconds(1))
        let source = SelectionSource(pid: process.processIdentifier, bundleID: "fixture")
        let board = NSPasteboard.general
        func contents() -> [[String: Data]] {
            (board.pasteboardItems ?? []).map { item in
                Dictionary(uniqueKeysWithValues: item.types.compactMap { type in item.data(forType: type).map { (type.rawValue, $0) } })
            }
        }
        let original = contents()
        let direct = try await SelectionCapturer().capture(from: source)
        guard direct == "countenance", contents() == original else { fatalError("Direct selection failed") }
        print("DIRECT_SELECTION: passed")
        let copied = try await SelectionCapturer(environment: ForcedCopyEnvironment()).capture(from: source)
        guard copied == "countenance", contents() == original else { fatalError("Copy or clipboard restoration failed") }
        print("REAL_COPY_AND_CLIPBOARD_RESTORE: passed")
    }
}
