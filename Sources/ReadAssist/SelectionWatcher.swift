import AppKit

/// Counters and fixed status labels only: never reading text, keys, clipboard values, or app/document names.
struct SelectionDiagnostics: Codable {
    var enabled = true
    var mouseMonitorInstalled = false
    var keyboardMonitorInstalled = false
    var mouseDowns = 0
    var mouseUps = 0
    var mouseDrags = 0
    var keyboardSelections = 0
    var gestures = 0
    var probes = 0
    var selectedTextMatches = 0
    var textSurfaceMatches = 0
    var booksReadingAreaMatches = 0
    var buttonRequests = 0
    var permissionBlocks = 0
    var staleProbes = 0
    var lastProbe = "not-run"
    var lastDismissal = "none"
}

/// Checks only after selection-related input. Never sends Copy or an AI request.
@MainActor
final class SelectionWatcher {
    var selected: ((NSPoint) -> Void)?
    var dismissed: (() -> Void)?
    private var mouseMonitor: Any?
    private var keyboardMonitor: Any?
    private var observingAppChanges = false
    private var task: Task<Void, Never>?
    private var generation = UUID()
    private var gesture = SelectionGesture()
    private(set) var diagnostics = SelectionDiagnostics()

    func start() {
        // Mouse detection is independent of permission-gated keyboard event monitoring.
        if mouseMonitor == nil {
            mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp, .scrollWheel, .rightMouseDown]) { [weak self] event in
                MainActor.assumeIsolated { self?.handle(event) }
            }
        }
        if keyboardMonitor == nil && SelectionPermission.granted {
            keyboardMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyUp) { [weak self] event in
                MainActor.assumeIsolated { self?.handle(event) }
            }
        }
        diagnostics.mouseMonitorInstalled = mouseMonitor != nil
        diagnostics.keyboardMonitorInstalled = keyboardMonitor != nil
        if !observingAppChanges {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(appChanged),
                name: NSWorkspace.didActivateApplicationNotification, object: nil)
            observingAppChanges = true
        }
    }
    func stop() {
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor) }
        if let keyboardMonitor { NSEvent.removeMonitor(keyboardMonitor) }
        mouseMonitor = nil
        keyboardMonitor = nil
        diagnostics.mouseMonitorInstalled = false
        diagnostics.keyboardMonitorInstalled = false
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        observingAppChanges = false
        gesture.reset()
        invalidate(reason: "monitor-stopped")
    }
    func setEnabled(_ enabled: Bool) {
        diagnostics.enabled = enabled
        gesture.reset()
        invalidate(reason: "setting-changed")
    }
    func invalidate(reason: String = "reader-action") {
        generation = UUID()
        task?.cancel()
        task = nil
        diagnostics.lastDismissal = reason
        dismissed?()
    }
    @objc private func appChanged() { gesture.reset(); invalidate(reason: "app-changed") }

    private func handle(_ event: NSEvent) {
        // Count deliveries even when the feature is disabled so diagnostics can explain that case.
        switch event.type {
        case .leftMouseDown: diagnostics.mouseDowns += 1
        case .leftMouseUp: diagnostics.mouseUps += 1
        case .leftMouseDragged: diagnostics.mouseDrags += 1
        default: break
        }
        guard diagnostics.enabled else { return }
        if event.type == .scrollWheel || event.type == .rightMouseDown {
            gesture.reset()
            invalidate(reason: "scroll-or-right-click")
            return
        }
        if event.type == .keyUp {
            guard SelectionGesture.isKeyboardSelection(keyCode: event.keyCode,
                shift: event.modifierFlags.contains(.shift), command: event.modifierFlags.contains(.command)) else {
                invalidate(reason: "other-key")
                return
            }
            diagnostics.keyboardSelections += 1
            beginProbe(position: NSEvent.mouseLocation, gestureStart: nil)
            return
        }
        let point = Self.screenPoint(for: event)
        switch event.type {
        case .leftMouseDown:
            gesture.mouseDown(at: point, timestamp: event.timestamp, clicks: event.clickCount,
                              doubleClickInterval: NSEvent.doubleClickInterval)
            invalidate(reason: "mouse-down")
        case .leftMouseDragged: gesture.mouseDragged(to: point)
        case .leftMouseUp:
            guard let start = gesture.mouseUp(at: point, clicks: event.clickCount,
                                              shift: event.modifierFlags.contains(.shift)) else { return }
            beginProbe(position: point, gestureStart: start)
        default: break
        }
    }

    static func screenPoint(for event: NSEvent) -> NSPoint {
        // Global events may be delivered after the pointer has moved. Never use mouseLocation here.
        if let cgEvent = event.cgEvent {
            let location = cgEvent.location
            return NSPoint(x: location.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - location.y)
        }
        if let window = event.window { return window.convertPoint(toScreen: event.locationInWindow) }
        return event.locationInWindow
    }

    private func beginProbe(position: NSPoint, gestureStart: NSPoint?) {
        diagnostics.gestures += 1
        invalidate(reason: "new-selection")
        guard SelectionPermission.granted else { diagnostics.permissionBlocks += 1; return }
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
            diagnostics.lastProbe = "no-source-app"
            return
        }
        let pid = app.processIdentifier
        let id = generation
        task = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
            guard let self else { return }
            let environment = MacSelectionEnvironment()
            var show = false
            for attempt in 0..<3 {
                guard self.generation == id, !Task.isCancelled else { self.diagnostics.staleProbes += 1; return }
                self.diagnostics.probes += 1
                let selection = await environment.selectedText(pid: pid)
                if case .protectedField = selection { self.diagnostics.lastProbe = "protected-field"; return }
                if case .text(let text) = selection, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    self.diagnostics.selectedTextMatches += 1
                    self.diagnostics.lastProbe = "selected-text-found"
                    show = true
                    break
                }
                self.diagnostics.lastProbe = "selected-text-unavailable"
                if attempt < 2 {
                    do { try await Task.sleep(for: .milliseconds(140)) } catch { return }
                }
            }
            if !show, let gestureStart, !Task.isCancelled {
                show = await environment.isTextSurface(pid: pid, at: gestureStart)
                self.diagnostics.lastProbe = show ? "text-surface-found" : "no-accessible-text-surface"
                if show { self.diagnostics.textSurfaceMatches += 1 }
                if !show, !Task.isCancelled {
                    show = await BooksSelectionSupport.isReadingArea(pid: pid, at: gestureStart)
                    if show {
                        self.diagnostics.booksReadingAreaMatches += 1
                        self.diagnostics.lastProbe = "books-reading-area-found"
                    }
                }
            }
            guard self.generation == id, !Task.isCancelled,
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
                self.diagnostics.staleProbes += 1
                return
            }
            if show {
                self.diagnostics.buttonRequests += 1
                self.selected?(position)
            }
        }
    }
}
