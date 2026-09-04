import AppKit
import Testing
@testable import ReadAssist

@MainActor
private final class TestSelectionEnvironment: SelectionEnvironment {
    var permitted = true
    var frontmostPID: pid_t? = 42
    let pasteboard = NSPasteboard.withUniqueName()
    var accessible: AccessibleSelection = .unavailable
    var copiedText: String?
    var changeFocusAfterProbe = false
    var cancelAfterCopy = false
    var copies = 0
    var probes = 0
    var delayed = false

    func selectedText(pid: pid_t) async -> AccessibleSelection {
        probes += 1
        if changeFocusAfterProbe { frontmostPID = 99 }
        return accessible
    }
    func waitForReleasedModifiers() async throws {}
    func sendCopy(pid: pid_t) throws {
        copies += 1
        if cancelAfterCopy { delayed = true; return }
        if let copiedText { pasteboard.clearContents(); pasteboard.setString(copiedText, forType: .string) }
    }
    func pause() async throws {
        if delayed {
            delayed = false
            pasteboard.clearContents()
            pasteboard.setString(copiedText ?? "selection", forType: .string)
            throw CancellationError()
        }
        await Task.yield()
    }
}

@MainActor
struct SelectionCaptureTests {
    private let source = SelectionSource(pid: 42, bundleID: "test.reader")

    @Test func accessibilitySelectionDoesNotTouchClipboard() async throws {
        let environment = TestSelectionEnvironment()
        defer { environment.pasteboard.releaseGlobally() }
        environment.pasteboard.setString("original", forType: .string)
        let originalCount = environment.pasteboard.changeCount
        environment.accessible = .text("selected sentence")
        let result = try await SelectionCapturer(environment: environment).capture(from: source)
        #expect(result == "selected sentence")
        #expect(environment.copies == 0)
        #expect(environment.pasteboard.changeCount == originalCount)
    }

    @Test func copyFallbackRestoresAllClipboardTypesAndItems() async throws {
        let environment = TestSelectionEnvironment()
        defer { environment.pasteboard.releaseGlobally() }
        let first = NSPasteboardItem()
        first.setString("original", forType: .string)
        let custom = NSPasteboard.PasteboardType("com.readassist.test-bytes")
        first.setData(Data([0, 1, 2, 255]), forType: custom)
        let second = NSPasteboardItem()
        second.setString("second item", forType: .string)
        environment.pasteboard.writeObjects([first, second])
        environment.copiedText = "fresh selection"
        let result = try await SelectionCapturer(environment: environment).capture(from: source)
        #expect(result == "fresh selection")
        #expect(environment.copies == 1)
        let restored = try #require(environment.pasteboard.pasteboardItems)
        #expect(restored.count == 2)
        #expect(restored[0].string(forType: .string) == "original")
        #expect(restored[0].data(forType: custom) == Data([0, 1, 2, 255]))
        #expect(restored[1].string(forType: .string) == "second item")
    }

    @Test func failedCopyNeverReturnsOldClipboardText() async throws {
        let environment = TestSelectionEnvironment()
        defer { environment.pasteboard.releaseGlobally() }
        environment.pasteboard.setString("stale clipboard", forType: .string)
        let count = environment.pasteboard.changeCount
        await #expect(throws: SelectionError.noSelection) {
            try await SelectionCapturer(environment: environment).capture(from: source)
        }
        #expect(environment.pasteboard.string(forType: .string) == "stale clipboard")
        #expect(environment.pasteboard.changeCount == count)
    }

    @Test func permissionAndProtectedFieldsFailBeforeCopy() async throws {
        let environment = TestSelectionEnvironment()
        defer { environment.pasteboard.releaseGlobally() }
        environment.permitted = false
        await #expect(throws: SelectionError.permissionRequired) {
            try await SelectionCapturer(environment: environment).capture(from: source)
        }
        #expect(environment.probes == 0)
        environment.permitted = true
        environment.accessible = .protectedField
        await #expect(throws: SelectionError.protectedField) {
            try await SelectionCapturer(environment: environment).capture(from: source)
        }
        #expect(environment.copies == 0)
    }

    @Test func focusChangePreventsCopyIntoWrongApp() async throws {
        let environment = TestSelectionEnvironment()
        defer { environment.pasteboard.releaseGlobally() }
        environment.changeFocusAfterProbe = true
        await #expect(throws: SelectionError.sourceChanged) {
            try await SelectionCapturer(environment: environment).capture(from: source)
        }
        #expect(environment.copies == 0)
    }

    @Test func cancellationAfterCopyRestoresClipboard() async throws {
        let environment = TestSelectionEnvironment()
        defer { environment.pasteboard.releaseGlobally() }
        environment.pasteboard.setString("original", forType: .string)
        environment.cancelAfterCopy = true
        environment.copiedText = "fresh"
        await #expect(throws: CancellationError.self) {
            try await SelectionCapturer(environment: environment).capture(from: source)
        }
        #expect(environment.pasteboard.string(forType: .string) == "original")
    }

    @Test func restorationDoesNotOverwriteANewerClipboardChange() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.setString("original", forType: .string)
        let snapshot = try ClipboardSnapshot(board)
        board.clearContents()
        board.setString("captured", forType: .string)
        let captureCount = board.changeCount
        board.clearContents()
        board.setString("new user copy", forType: .string)
        #expect(!snapshot.restore(board, ifUnchanged: captureCount))
        #expect(board.string(forType: .string) == "new user copy")
    }

    @Test func unpreservableClipboardIsNotOverwritten() async throws {
        let environment = TestSelectionEnvironment()
        defer { environment.pasteboard.releaseGlobally() }
        environment.pasteboard.setData(Data(repeating: 1, count: 16_000_001), forType: .tiff)
        environment.copiedText = "fresh selection"
        await #expect(throws: SelectionError.clipboardUnavailable) {
            try await SelectionCapturer(environment: environment).capture(from: source)
        }
        #expect(environment.copies == 0)
        #expect(environment.pasteboard.data(forType: .tiff)?.count == 16_000_001)
    }
}
