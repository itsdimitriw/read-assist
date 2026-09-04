import AppKit
import ApplicationServices

/// Books can expose a web reading area whose hit-test returns AXNoValue. Recognize
/// a selection gesture in that window without reading text or issuing Copy.
enum BooksReadingArea {
    static func accepts(_ point: CGPoint, window: CGRect, containsWebContent: Bool,
                        excludedControls: [CGRect]) -> Bool {
        guard containsWebContent, window.width > 100, window.height > 120 else { return false }
        // AX coordinates are top-left based: exclude title/toolbars, margins and footer.
        let page = CGRect(x: window.minX + 16, y: window.minY + 64,
                          width: window.width - 32, height: window.height - 88)
        return page.contains(point) && !excludedControls.contains(where: { $0.contains(point) })
    }
}

@MainActor
enum BooksSelectionSupport {
    static func isReadingArea(pid: pid_t, at screenPoint: NSPoint) async -> Bool {
        guard AXIsProcessTrusted(), NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.apple.iBooksX" else {
            return false
        }
        let point = CGPoint(x: screenPoint.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - screenPoint.y)
        return await Task.detached(priority: .userInitiated) { probe(pid: pid, point: point) }.value
    }

    nonisolated private static func probe(pid: pid_t, point: CGPoint) -> Bool {
        func attr(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
            return value
        }
        func elements(_ value: CFTypeRef?) -> [AXUIElement] {
            guard let value else { return [] }
            if CFGetTypeID(value) == AXUIElementGetTypeID() { return [value as! AXUIElement] }
            return value as? [AXUIElement] ?? []
        }
        func frame(_ element: AXUIElement) -> CGRect? {
            guard let p = attr(element, "AXPosition"), CFGetTypeID(p) == AXValueGetTypeID(),
                  let s = attr(element, "AXSize"), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
            var position = CGPoint.zero, size = CGSize.zero
            guard AXValueGetValue(p as! AXValue, .cgPoint, &position),
                  AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
            return CGRect(origin: position, size: size)
        }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.1)
        // Do not search through a foreground library/dialog into an obscured book window.
        let windows = elements(attr(app, "AXFocusedWindow")) + elements(attr(app, "AXMainWindow")) + elements(attr(app, "AXWindows"))
        guard let window = windows.first(where: { frame($0)?.contains(point) == true }), let bounds = frame(window) else { return false }
        let deadline = Date().addingTimeInterval(0.5)
        let controls: Set<String> = ["AXToolbar", "AXButton", "AXMenuButton", "AXPopUpButton", "AXTextField", "AXSearchField", "AXOutline", "AXTable", "AXSheet"]
        var queue = [window], seen: [AXUIElement] = [], excluded: [CGRect] = []
        var hasWebContent = false
        while !queue.isEmpty && seen.count < 160 && Date() < deadline {
            if Task.isCancelled { return false }
            let element = queue.removeFirst()
            if seen.contains(where: { CFEqual($0, element) }) { continue }
            seen.append(element)
            let role = attr(element, "AXRole") as? String ?? ""
            let protected = (attr(element, "AXSubrole") as? String) == "AXSecureTextField"
                || (attr(element, "AXProtectedContent") as? Bool) == true
            if protected { return false }
            if controls.contains(role), let controlFrame = frame(element) { excluded.append(controlFrame) }
            if role == "AXWebArea" { hasWebContent = true; continue }
            queue += elements(attr(element, "AXChildren"))
                + elements(attr(element, "AXContents"))
                + elements(attr(element, "AXChildrenInNavigationOrder"))
        }
        // Fail closed if the bounds/control traversal is incomplete.
        guard queue.isEmpty else { return false }
        return BooksReadingArea.accepts(point, window: bounds, containsWebContent: hasWebContent, excludedControls: excluded)
    }
}
