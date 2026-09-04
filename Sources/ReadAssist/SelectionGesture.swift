import Foundation

/// Uses event-time locations rather than the cursor's later position when callbacks run.
struct SelectionGesture {
    private var downPoint: CGPoint?
    private var downClicks = 0
    private var didDrag = false
    private var previousDown: (point: CGPoint, timestamp: TimeInterval)?

    mutating func mouseDown(at point: CGPoint, timestamp: TimeInterval, clicks: Int, doubleClickInterval: TimeInterval) {
        let nearbyRepeat = previousDown.map {
            timestamp >= $0.timestamp && timestamp - $0.timestamp <= doubleClickInterval
                && hypot(point.x - $0.point.x, point.y - $0.point.y) <= 6
        } ?? false
        downPoint = point
        downClicks = max(clicks, nearbyRepeat ? 2 : 1)
        didDrag = false
        previousDown = (point, timestamp)
    }
    mutating func mouseDragged(to point: CGPoint) {
        if let downPoint, hypot(point.x - downPoint.x, point.y - downPoint.y) > 4 { didDrag = true }
    }
    mutating func mouseUp(at point: CGPoint, clicks: Int, shift: Bool) -> CGPoint? {
        defer { downPoint = nil; downClicks = 0; didDrag = false }
        guard let downPoint else { return nil }
        let moved = hypot(point.x - downPoint.x, point.y - downPoint.y) > 4
        guard didDrag || moved || max(clicks, downClicks) >= 2 || shift else { return nil }
        return downPoint
    }
    mutating func reset() { self = SelectionGesture() }
    static func isKeyboardSelection(keyCode: UInt16, shift: Bool, command: Bool) -> Bool {
        // Arrow, Home, End, Page Up/Down; or Command-A. Shift-typing isn't a selection.
        (shift && [123, 124, 125, 126, 115, 119, 116, 121].contains(keyCode)) || (command && keyCode == 0)
    }
}
