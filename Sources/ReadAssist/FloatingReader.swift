import AppKit

/// Never takes focus from the reader: selection must survive the click until capture finishes.
@MainActor
final class FloatingReader: NSPanel {
    private let readButton = FirstClickButton()
    var readSelection: (() -> Void)?
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 156, height: 44),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "Read Assist floating button"
        isReleasedWhenClosed = false
        isFloatingPanel = true
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        let background = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 156, height: 44))
        background.material = .hudWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 14
        background.layer?.masksToBounds = true
        contentView = background
        let grip = DragGrip(frame: NSRect(x: 0, y: 0, width: 28, height: 44))
        grip.finished = { [weak self] in self?.keepOnScreen() }
        background.addSubview(grip)
        readButton.frame = NSRect(x: 28, y: 3, width: 122, height: 38)
        readButton.title = "Read Assist"
        readButton.image = NSImage(systemSymbolName: "book.closed", accessibilityDescription: nil)
        readButton.imagePosition = .imageLeading
        readButton.isBordered = false
        readButton.font = .systemFont(ofSize: 13, weight: .semibold)
        readButton.target = self
        readButton.action = #selector(invoke)
        readButton.setAccessibilityLabel("Read selected text")
        readButton.toolTip = "Select text in your reading app, then click here. Drag the dots to move."
        background.addSubview(readButton)
    }

    func show(near point: NSPoint) {
        setFrameOrigin(NSPoint(x: point.x + 12, y: point.y - frame.height - 12))
        keepOnScreen()
        orderFrontRegardless()
    }

    func setBusy(_ busy: Bool) {
        readButton.isEnabled = !busy
        readButton.title = busy ? "Reading…" : "Read Assist"
    }

    func keepOnScreen() {
        let screen = NSScreen.screens.first { $0.visibleFrame.intersects(frame) } ?? NSScreen.main
        guard let screen else { return }
        setFrameOrigin(Self.clampedOrigin(frame, within: screen.visibleFrame.insetBy(dx: 8, dy: 8)))
    }

    static func clampedOrigin(_ frame: NSRect, within visible: NSRect) -> NSPoint {
        NSPoint(x: max(visible.minX, min(frame.minX, visible.maxX - frame.width)),
                y: max(visible.minY, min(frame.minY, visible.maxY - frame.height)))
    }

    @objc private func invoke() { readSelection?() }
}

@MainActor
private final class FirstClickButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var acceptsFirstResponder: Bool { false }
}

@MainActor
private final class DragGrip: NSView {
    var finished: (() -> Void)?
    private var startMouse = NSPoint.zero
    private var startOrigin = NSPoint.zero
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.secondaryLabelColor.setFill()
        for x in [10, 16] {
            for y in [16, 22, 28] {
                NSBezierPath(ovalIn: NSRect(x: x, y: y, width: 2, height: 2)).fill()
            }
        }
    }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    override func mouseDown(with event: NSEvent) {
        startMouse = NSEvent.mouseLocation
        startOrigin = window?.frame.origin ?? .zero
    }
    override func mouseDragged(with event: NSEvent) {
        let current = NSEvent.mouseLocation
        window?.setFrameOrigin(NSPoint(x: startOrigin.x + current.x - startMouse.x,
                                       y: startOrigin.y + current.y - startMouse.y))
    }
    override func mouseUp(with event: NSEvent) { finished?() }
}
