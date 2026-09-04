import AppKit

let directory = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let transform = AffineTransform(scale: CGFloat(pixels) / 1024)
        (transform as NSAffineTransform).concat()
        NSColor(calibratedRed: 0.16, green: 0.43, blue: 0.39, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: 52, y: 52, width: 920, height: 920), xRadius: 205, yRadius: 205).fill()
        NSColor(calibratedRed: 0.97, green: 0.95, blue: 0.88, alpha: 1).setFill()
        let book = NSBezierPath()
        book.move(to: NSPoint(x: 210, y: 292))
        book.line(to: NSPoint(x: 210, y: 727))
        book.curve(to: NSPoint(x: 500, y: 686), controlPoint1: NSPoint(x: 320, y: 770), controlPoint2: NSPoint(x: 430, y: 741))
        book.line(to: NSPoint(x: 500, y: 255))
        book.curve(to: NSPoint(x: 210, y: 292), controlPoint1: NSPoint(x: 397, y: 311), controlPoint2: NSPoint(x: 290, y: 327))
        book.close()
        book.fill()
        let right = NSBezierPath()
        right.move(to: NSPoint(x: 524, y: 255))
        right.line(to: NSPoint(x: 524, y: 686))
        right.curve(to: NSPoint(x: 814, y: 727), controlPoint1: NSPoint(x: 596, y: 741), controlPoint2: NSPoint(x: 707, y: 770))
        right.line(to: NSPoint(x: 814, y: 292))
        right.curve(to: NSPoint(x: 524, y: 255), controlPoint1: NSPoint(x: 736, y: 327), controlPoint2: NSPoint(x: 627, y: 311))
        right.close()
        right.fill()
        NSColor(calibratedRed: 0.16, green: 0.43, blue: 0.39, alpha: 0.4).setStroke()
        for y in [450, 520, 590] {
            let line = NSBezierPath()
            line.move(to: NSPoint(x: 275, y: y + 12))
            line.curve(to: NSPoint(x: 440, y: y - 8), controlPoint1: NSPoint(x: 335, y: y + 22), controlPoint2: NSPoint(x: 390, y: y + 12))
            line.lineWidth = 15
            line.lineCapStyle = .round
            line.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name))
    }
}
