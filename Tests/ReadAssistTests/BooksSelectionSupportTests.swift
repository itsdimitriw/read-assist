import Foundation
import Testing
@testable import ReadAssist

struct BooksSelectionSupportTests {
    let bookWindow = CGRect(x: 260, y: 50, width: 1024, height: 768)

    @Test func acceptsReadingPageEvenWhenWebContentFrameIsUnavailable() {
        #expect(BooksReadingArea.accepts(CGPoint(x: 500, y: 400), window: bookWindow,
                                         containsWebContent: true, excludedControls: []))
    }
    @Test func libraryWithoutReadingContentIsRejected() {
        #expect(!BooksReadingArea.accepts(CGPoint(x: 500, y: 400), window: bookWindow,
                                          containsWebContent: false, excludedControls: []))
    }
    @Test(arguments: [CGPoint(x: 500, y: 70), CGPoint(x: 262, y: 400), CGPoint(x: 500, y: 810), CGPoint(x: 100, y: 400)])
    func excludesToolbarEdgesFooterAndOtherWindows(point: CGPoint) {
        #expect(!BooksReadingArea.accepts(point, window: bookWindow,
                                          containsWebContent: true, excludedControls: []))
    }
    @Test func excludesSearchAndSidebarControlsWithinReadingWindow() {
        let control = CGRect(x: 300, y: 250, width: 350, height: 300)
        #expect(!BooksReadingArea.accepts(CGPoint(x: 500, y: 400), window: bookWindow,
                                          containsWebContent: true, excludedControls: [control]))
        #expect(BooksReadingArea.accepts(CGPoint(x: 950, y: 400), window: bookWindow,
                                         containsWebContent: true, excludedControls: [control]))
    }
}
