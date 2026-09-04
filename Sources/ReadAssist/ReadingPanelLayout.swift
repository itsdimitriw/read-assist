import Foundation

/// Positions the compact result beside the lookup point, avoiding off-screen controls.
enum ReadingPanelLayout {
    static let defaultSize = CGSize(width: 380, height: 360)
    static let minimumSize = CGSize(width: 340, height: 260)

    static func frame(near anchor: CGPoint, within screen: CGRect, size: CGSize = defaultSize) -> CGRect {
        let visible = screen.insetBy(dx: 12, dy: 12)
        let width = min(size.width, visible.width)
        let height = min(size.height, visible.height)
        let gap: CGFloat = 14
        let x = anchor.x + gap + width <= visible.maxX ? anchor.x + gap : anchor.x - gap - width
        let y = anchor.y - gap - height >= visible.minY ? anchor.y - gap - height : anchor.y + gap
        return CGRect(x: max(visible.minX, min(x, visible.maxX - width)),
                      y: max(visible.minY, min(y, visible.maxY - height)), width: width, height: height)
    }
}
