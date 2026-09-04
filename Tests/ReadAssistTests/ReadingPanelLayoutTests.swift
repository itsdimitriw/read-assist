import Foundation
import Testing
@testable import ReadAssist

struct ReadingPanelLayoutTests {
    @Test func staysBesideLookupWhenThereIsRoom() {
        let anchor = CGPoint(x: 300, y: 700)
        let result = ReadingPanelLayout.frame(near: anchor, within: CGRect(x: 0, y: 0, width: 1440, height: 900))
        #expect(result.minX > anchor.x)
        #expect(result.maxY < anchor.y)
        #expect(result.size == ReadingPanelLayout.defaultSize)
    }

    @Test(arguments: [CGPoint(x: 0, y: 0), CGPoint(x: 1440, y: 900), CGPoint(x: 1430, y: 10), CGPoint(x: 10, y: 890)])
    func cornersKeepAllControlsVisible(anchor: CGPoint) {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let result = ReadingPanelLayout.frame(near: anchor, within: screen)
        #expect(screen.insetBy(dx: 12, dy: 12).contains(result))
    }

    @Test func handlesNegativeScreenOriginAndUserResizing() {
        let screen = CGRect(x: -1440, y: 200, width: 1440, height: 900)
        let resized = CGSize(width: 500, height: 450)
        let result = ReadingPanelLayout.frame(near: CGPoint(x: -30, y: 250), within: screen, size: resized)
        #expect(screen.insetBy(dx: 12, dy: 12).contains(result))
        #expect(result.size == resized)
    }
}
