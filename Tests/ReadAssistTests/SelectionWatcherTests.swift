import AppKit
import Testing
@testable import ReadAssist

struct SelectionWatcherTests {
    @Test func ordinaryClickDoesNotOfferASelection() {
        var gesture = SelectionGesture()
        let point = CGPoint(x: 200, y: 300)
        gesture.mouseDown(at: point, timestamp: 1, clicks: 1, doubleClickInterval: 0.5)
        #expect(gesture.mouseUp(at: point, clicks: 1, shift: false) == nil)
    }

    @Test func dragUsesHistoricalEventPositionsEvenIfCursorHasMovedAgain() {
        var gesture = SelectionGesture()
        let start = CGPoint(x: 200, y: 300), end = CGPoint(x: 440, y: 300)
        gesture.mouseDown(at: start, timestamp: 1, clicks: 1, doubleClickInterval: 0.5)
        gesture.mouseDragged(to: end)
        #expect(gesture.mouseUp(at: end, clicks: 1, shift: false) == start)
        #expect(gesture.mouseUp(at: end, clicks: 1, shift: false) == nil)
    }

    @Test func downClickCountSurvivesAnUpEventWithZeroClicks() {
        var gesture = SelectionGesture()
        let point = CGPoint(x: 200, y: 300)
        gesture.mouseDown(at: point, timestamp: 1, clicks: 2, doubleClickInterval: 0.5)
        #expect(gesture.mouseUp(at: point, clicks: 0, shift: false) == point)
    }

    @Test func nearbyTimedClicksRecognizedWithoutHostClickCount() {
        var gesture = SelectionGesture()
        let point = CGPoint(x: 200, y: 300)
        gesture.mouseDown(at: point, timestamp: 1, clicks: 0, doubleClickInterval: 0.5)
        #expect(gesture.mouseUp(at: point, clicks: 0, shift: false) == nil)
        gesture.mouseDown(at: point, timestamp: 1.2, clicks: 0, doubleClickInterval: 0.5)
        #expect(gesture.mouseUp(at: point, clicks: 0, shift: false) == point)
    }

    @Test func distantClicksAndAppChangesDoNotCountAsDoubleClick() {
        var gesture = SelectionGesture()
        let point = CGPoint(x: 200, y: 300), other = CGPoint(x: 500, y: 600)
        gesture.mouseDown(at: point, timestamp: 1, clicks: 1, doubleClickInterval: 0.5)
        _ = gesture.mouseUp(at: point, clicks: 1, shift: false)
        gesture.mouseDown(at: other, timestamp: 1.2, clicks: 1, doubleClickInterval: 0.5)
        #expect(gesture.mouseUp(at: other, clicks: 1, shift: false) == nil)
        gesture.reset()
        gesture.mouseDown(at: other, timestamp: 1.3, clicks: 1, doubleClickInterval: 0.5)
        #expect(gesture.mouseUp(at: other, clicks: 1, shift: false) == nil)
    }

    @Test func shiftClickCountsButShiftTypingDoesNot() {
        var gesture = SelectionGesture()
        let point = CGPoint(x: 200, y: 300)
        gesture.mouseDown(at: point, timestamp: 1, clicks: 1, doubleClickInterval: 0.5)
        #expect(gesture.mouseUp(at: point, clicks: 1, shift: true) == point)
        #expect(SelectionGesture.isKeyboardSelection(keyCode: 124, shift: true, command: false))
        #expect(SelectionGesture.isKeyboardSelection(keyCode: 0, shift: false, command: true))
        #expect(!SelectionGesture.isKeyboardSelection(keyCode: 0, shift: true, command: false))
        #expect(!SelectionGesture.isKeyboardSelection(keyCode: 124, shift: false, command: false))
    }

    @MainActor @Test func eventCoordinateConversionDoesNotReadCurrentPointerPosition() throws {
        // Construct events only; never post them to the OS or move the user's pointer.
        let down = try #require(CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown,
                                       mouseCursorPosition: CGPoint(x: 125, y: 225), mouseButton: .left))
        let event = try #require(NSEvent(cgEvent: down))
        let point = SelectionWatcher.screenPoint(for: event)
        #expect(point.x == 125)
        #expect(point.y == (NSScreen.screens.first?.frame.maxY ?? 0) - 225)
    }
}
