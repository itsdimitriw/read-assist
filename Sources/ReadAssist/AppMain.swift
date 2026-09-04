import AppKit
import SwiftUI
import ReadAssistCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model: ReadingModel
    private var statusItem: NSStatusItem!
    private var panel: NSPanel!
    private var settingsWindow: NSWindow?
    private let shortcut = GlobalShortcut()
    private var floatingReader: FloatingReader!
    private let selectionWatcher = SelectionWatcher()
    private var floatingMenuItem: NSMenuItem!
    private var captureTask: Task<Void, Never>?
    private var captureID = UUID()

    init(model: ReadingModel = ReadingModel()) {
        self.model = model
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMainMenu()
        buildPanel()
        buildStatusMenu()
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
        shortcut.action = { [weak self] in self?.readSelectedText() }
        model.shortcutAvailable = shortcut.register()
        model.refreshConfiguration()
        if CommandLine.arguments.contains("--smoke-test") {
            smokeTest()
            return
        }
        floatingReader = FloatingReader()
        floatingReader.readSelection = { [weak self] in self?.readSelectedText() }
        selectionWatcher.selected = { [weak self] point in self?.floatingReader.show(near: point) }
        selectionWatcher.dismissed = { [weak self] in self?.floatingReader.orderOut(nil) }
        selectionWatcher.setEnabled(!UserDefaults.standard.bool(forKey: "floatingReaderHidden"))
        selectionWatcher.start()
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(saveSelectionDiagnostics),
            name: Notification.Name("com.readassist.mac.export-selection-diagnostics"), object: nil,
            suspensionBehavior: .deliverImmediately)
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        if CommandLine.arguments.contains("--floating-only") { return }
        if CommandLine.arguments.contains("--settings") { showSettings() }
        else if !SelectionPermission.granted { showSettings() }
    }

    private func buildPanel() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 380, height: 338),
                        styleMask: [.titled, .closable, .resizable, .utilityWindow], backing: .buffered, defer: false)
        panel.title = "Read Assist"
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = false
        panel.hidesOnDeactivate = true
        panel.level = .normal
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.minSize = ReadingPanelLayout.minimumSize
        panel.delegate = self
        panel.contentView = NSHostingView(rootView: ReadingView(model: model,
            settings: { [weak self] in self?.showSettings() }, close: { [weak self] in self?.panel.close() }))
        panel.center()
    }

    private func buildStatusMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "book.closed", accessibilityDescription: "Read Assist")
        let menu = NSMenu()
        menu.addItem(item("Open Read Assist", action: #selector(openReader)))
        let selected = item("Read Selected Text", action: #selector(readSelectedText), key: "r")
        selected.keyEquivalentModifierMask = [.control, .option]
        menu.addItem(selected)
        menu.addItem(item("Read Copied Text", action: #selector(readClipboard)))
        floatingMenuItem = item("Show Button on Text Selection", action: #selector(toggleFloatingButton))
        floatingMenuItem.state = UserDefaults.standard.bool(forKey: "floatingReaderHidden") ? .off : .on
        menu.addItem(floatingMenuItem)
        menu.addItem(.separator())
        menu.addItem(item("Settings…", action: #selector(showSettings), key: ","))
        menu.addItem(item("Clear Current Text", action: #selector(clearText)))
        menu.addItem(item("Save Selection Diagnostics", action: #selector(saveSelectionDiagnostics)))
        menu.addItem(.separator())
        menu.addItem(item("Quit Read Assist", action: #selector(quit), key: "q"))
        statusItem.menu = menu
    }

    private func item(_ title: String, action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    private func buildMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(item("Settings…", action: #selector(showSettings), key: ","))
        let servicesItem = NSMenuItem(title: "Services", action: nil, keyEquivalent: "")
        let servicesMenu = NSMenu(title: "Services")
        servicesItem.submenu = servicesMenu
        appMenu.addItem(servicesItem)
        NSApp.servicesMenu = servicesMenu
        appMenu.addItem(.separator())
        appMenu.addItem(item("Quit Read Assist", action: #selector(quit), key: "q"))
        appItem.submenu = appMenu
        main.addItem(appItem)
        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        for (title, action, key) in [("Undo", "undo:", "z"), ("Cut", "cut:", "x"),
                                     ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")] {
            edit.addItem(NSMenuItem(title: title, action: NSSelectorFromString(action), keyEquivalent: key))
        }
        editItem.submenu = edit
        main.addItem(editItem)
        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        windowItem.submenu = windowMenu
        main.addItem(windowItem)
        NSApp.mainMenu = main
    }

    /// Explicit diagnostic export. Fixed booleans/counters only; no keys, text, clipboard or document metadata.
    @objc func saveSelectionDiagnostics() {
        struct Report: Encodable {
            let version: String
            let generatedAt: Date
            let accessibilityGranted: Bool
            let watcher: SelectionDiagnostics
            let buttonVisible: Bool
        }
        let report = Report(version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev",
                            generatedAt: Date(), accessibilityGranted: SelectionPermission.granted,
                            watcher: selectionWatcher.diagnostics, buttonVisible: floatingReader?.isVisible ?? false)
        do {
            let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Read Assist", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                   attributes: [.posixPermissions: 0o700])
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let url = directory.appendingPathComponent("selection-diagnostics.json")
            try encoder.encode(report).write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch { statusItem.button?.toolTip = "Could not save selection diagnostics." }
    }

    @objc func screensChanged() { floatingReader?.keepOnScreen() }
    @objc func toggleFloatingButton() {
        let hide = !UserDefaults.standard.bool(forKey: "floatingReaderHidden")
        UserDefaults.standard.set(hide, forKey: "floatingReaderHidden")
        floatingMenuItem.state = hide ? .off : .on
        selectionWatcher.setEnabled(!hide)
    }

    @objc func openReader() { showPanel() }
    @objc func clearText() { cancelCapture(); model.clear() }
    @objc func readClipboard() { cancelCapture(); model.paste(); showPanel() }
    @objc func quit() { NSApp.terminate(nil) }

    @objc func readSelectedText() {
        guard captureTask == nil else { return }
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
            model.selectionFailed(.noSourceApp)
            showPanel()
            return
        }
        let source = SelectionSource(pid: app.processIdentifier, bundleID: app.bundleIdentifier ?? "")
        let id = UUID()
        captureID = id
        model.resetAnswer()
        statusItem.button?.toolTip = "Capturing selected text…"
        floatingReader?.setBusy(true)
        captureTask = Task { [weak self] in
            defer {
                if let self, self.captureID == id {
                    self.captureTask = nil
                    self.statusItem.button?.toolTip = "Read Assist"
                    self.floatingReader?.setBusy(false)
                }
            }
            do {
                let text = try await SelectionCapturer().capture(from: source)
                guard let self, self.captureID == id, !Task.isCancelled else { return }
                self.acceptSelection(text)
            } catch {
                guard let self, self.captureID == id, !Task.isCancelled else { return }
                self.model.selectionFailed(error as? SelectionError ?? .copyUnavailable)
                self.showPanel()
            }
        }
    }

    private func cancelCapture() {
        captureID = UUID()
        captureTask?.cancel()
        captureTask = nil
        statusItem.button?.toolTip = "Read Assist"
        floatingReader?.setBusy(false)
    }

    private func acceptSelection(_ text: String) {
        selectionWatcher.invalidate()
        model.explainSelection(text)
        showPanel()
    }

    private func previewServiceText(_ text: String) {
        selectionWatcher.invalidate()
        // Services may be invoked by another local process. Never turn that
        // invocation into billable network traffic without a user action.
        model.load(text)
        showPanel()
    }

    func showPanel() {
        model.refreshConfiguration()
        if !panel.isVisible {
            let anchor = NSEvent.mouseLocation
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(anchor) }) ?? NSScreen.main {
                panel.setFrame(ReadingPanelLayout.frame(near: anchor, within: screen.visibleFrame,
                                                       size: panel.frame.size), display: false)
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    @objc func showSettings() {
        // Settings remains a normal window and hides when returning to the reader.
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 552, height: 570),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = "Read Assist Settings"
            window.isReleasedWhenClosed = false
            window.level = .normal
            window.center()
            settingsWindow = window
        }
        settingsWindow?.contentView = NSHostingView(rootView: SettingsView { [weak self] in
            self?.model.resetAnswer()
            self?.model.refreshConfiguration()
        })
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    // macOS supplies a dedicated Services pasteboard. Do not read or modify the general clipboard here.
    @objc func readSelection(_ pasteboard: NSPasteboard, userData: String?,
                             error errorPointer: AutoreleasingUnsafeMutablePointer<NSString?>) {
        guard let text = pasteboard.string(forType: .string) ?? pasteboard.string(forType: NSPasteboard.PasteboardType("NSStringPboardType")),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            errorPointer.pointee = "No text was supplied. Select the passage and use Control–Option–R." as NSString
            return
        }
        cancelCapture()
        // Keep both registered service names compatible and infer intent from
        // the supplied text, but require an explicit Explain click.
        previewServiceText(text)
    }

    func windowWillClose(_ notification: Notification) {
        if notification.object as? NSWindow === panel { cancelCapture(); model.clear() }
    }

    func applicationDidResignActive(_ notification: Notification) {
        panel.orderOut(nil)
        settingsWindow?.orderOut(nil)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        // Permission may have been granted after the initial event monitor was installed.
        selectionWatcher.stop()
        selectionWatcher.start()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        DistributedNotificationCenter.default().removeObserver(self)
        selectionWatcher.stop()
        shortcut.unregister()
        cancelCapture()
        model.clear()
    }

    private func smokeTest() {
        // No network or credentials: validates the real Objective-C service selector and supplied pasteboard.
        let board = NSPasteboard.withUniqueName()
        board.setString("She would not countenance the proposal.", forType: .string)
        var error: NSString?
        readSelection(board, userData: "word", error: &error)
        let passed = error == nil && model.tokens.count == 6 && model.mode == .passage
            && model.selected == nil && !model.busy && model.answer.isEmpty
            && model.error == nil && !model.editing
        print("SERVICE_SMOKE_TEST: \(passed ? "PASS" : "FAIL")")
        board.releaseGlobally()
        panel.close()
        print("CLOSE_CLEARS_TEXT: \(model.source.isEmpty ? "PASS" : "FAIL")")
        NSApp.terminate(nil)
    }
}

@main
enum ReadAssistMain {
    @MainActor static func main() {
        let app = NSApplication.shared
        // Never access saved credentials or make requests in the packaged smoke test.
        let delegate = CommandLine.arguments.contains("--smoke-test")
            ? AppDelegate(model: ReadingModel(readKey: { "" }, cloudAllowed: { false }))
            : AppDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
