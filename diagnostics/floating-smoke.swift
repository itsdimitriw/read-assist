// Native event test, synthetic text only; no credentials or API calls.
import AppKit

@MainActor
final class FloatingProbe: NSObject, NSApplicationDelegate {
    let button = FloatingReader()
    let watcher = SelectionWatcher()
    let fixture = Process()
    var captured = false
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            do {
                guard SelectionPermission.granted else { throw SelectionError.permissionRequired }
                fixture.executableURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath + "/.build/selection-smoke")
                fixture.arguments = ["--fixture"]
                try fixture.run()
                defer { fixture.terminate(); watcher.stop() }
                try await Task.sleep(for: .seconds(1))
                let pid = fixture.processIdentifier
                watcher.selected = { [weak self] point in self?.button.show(near: point) }
                watcher.dismissed = { [weak self] in self?.button.orderOut(nil) }
                watcher.start()
                print("FRONTMOST_MATCH", NSWorkspace.shared.frontmostApplication?.processIdentifier == pid)
                if case .text(let text) = await MacSelectionEnvironment().selectedText(pid: pid) { print("SELECTION_AVAILABLE", !text.isEmpty) }
                guard !button.isVisible else { throw SelectionError.noSelection }
                button.readSelection = { [weak self] in
                    guard let self else { return }
                    guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { fatalError("Button stole reader focus") }
                    Task { @MainActor in
                        let text = try await SelectionCapturer().capture(from: SelectionSource(pid: pid, bundleID: "fixture"))
                        self.captured = text == "countenance"
                    }
                }
                // Existing fixture selection + selection-related key release; no text mutation.
                let event = CGEvent(keyboardEventSource: nil, virtualKey: 124, keyDown: false)!
                event.flags = .maskShift
                event.post(tap: .cghidEventTap)
                try await Task.sleep(for: .seconds(1))
                guard button.isVisible else { throw SelectionError.noSelection }
                print("SELECTION_SHOWS_BUTTON: PASS")
                let frame = button.frame
                let screenTop = NSScreen.screens[0].frame.maxY
                let click = CGPoint(x: frame.minX + 95, y: screenTop - frame.midY)
                for type in [CGEventType.leftMouseDown, .leftMouseUp] {
                    CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: click, mouseButton: .left)!.post(tap: .cghidEventTap)
                    try await Task.sleep(for: .milliseconds(80))
                }
                try await Task.sleep(for: .seconds(1))
                guard captured else { throw SelectionError.noSelection }
                print("CLICK_PRESERVES_FOCUS_AND_SELECTION: PASS")
                let outside = CGPoint(x: 600, y: screenTop - 250)
                for type in [CGEventType.leftMouseDown, .leftMouseUp] {
                    CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: outside, mouseButton: .left)!.post(tap: .cghidEventTap)
                    try await Task.sleep(for: .milliseconds(80))
                }
                try await Task.sleep(for: .milliseconds(600))
                print("VISIBLE_AFTER_OUTSIDE", button.isVisible)
                print("FOCUS_AFTER_OUTSIDE", NSWorkspace.shared.frontmostApplication?.processIdentifier == pid)
                if case .text(let value) = await MacSelectionEnvironment().selectedText(pid: pid) { print("STILL_SELECTED", !value.isEmpty) }
                guard !button.isVisible else { throw SelectionError.noSelection }
                print("DISMISSAL: PASS")
                fixture.terminate()
                watcher.stop()
                NSApp.terminate(nil)
            } catch { if fixture.isRunning { fixture.terminate() }; watcher.stop(); print("FLOATING_TEST_FAILED: \(error)"); exit(1) }
        }
    }
}
@main enum FloatingSmoke {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = FloatingProbe()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
