// Read-only probe against Books window geometry. Does not activate Books, select text or touch the clipboard.
import AppKit
import ApplicationServices
@main enum Probe {
    @MainActor static func main() async {
        guard AXIsProcessTrusted(), let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.iBooksX").first else { print("Unavailable"); return }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        func attr(_ e: AXUIElement, _ n: String) -> CFTypeRef? { var v: CFTypeRef?; AXUIElementCopyAttributeValue(e, n as CFString, &v); return v }
        let windows = attr(root, "AXWindows") as? [AXUIElement] ?? []
        for (i,window) in windows.enumerated() {
            guard let p = attr(window,"AXPosition"), CFGetTypeID(p) == AXValueGetTypeID(),
                  let s = attr(window,"AXSize"), CFGetTypeID(s) == AXValueGetTypeID() else { continue }
            var position = CGPoint.zero, size = CGSize.zero
            AXValueGetValue(p as! AXValue, .cgPoint, &position); AXValueGetValue(s as! AXValue, .cgSize, &size)
            let point = CGPoint(x: position.x + size.width * 0.8, y: (NSScreen.screens.first?.frame.maxY ?? 0) - position.y - size.height * 0.6)
            let result = await BooksSelectionSupport.isReadingArea(pid: app.processIdentifier, at: point)
            print("WINDOW_\(i)_READING_AREA:",result)
        }
    }
}
