// Original geometric icon concept; public branding remains subject to owner approval.
import AppKit
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = context
        context.cgContext.scaleBy(x: CGFloat(pixels) / 128, y: CGFloat(pixels) / 128)
        NSColor(red: 0.145, green: 0.369, blue: 0.294, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: 4, y: 4, width: 120, height: 120), xRadius: 28, yRadius: 28).fill()
        NSColor(red: 0.961, green: 0.957, blue: 0.933, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: 27, y: 26, width: 74, height: 70), xRadius: 12, yRadius: 12).fill()
        NSColor(red: 0.145, green: 0.369, blue: 0.294, alpha: 1).setStroke()
        let strokes = NSBezierPath(); strokes.lineWidth = 7; strokes.lineCapStyle = .round; strokes.lineJoinStyle = .round
        strokes.move(to: NSPoint(x: 27, y: 76)); strokes.line(to: NSPoint(x: 101, y: 76))
        for x in [45, 83] { strokes.move(to: NSPoint(x: x, y: 89)); strokes.line(to: NSPoint(x: x, y: 102)) }
        strokes.move(to: NSPoint(x: 45, y: 52)); strokes.line(to: NSPoint(x: 57, y: 40)); strokes.line(to: NSPoint(x: 83, y: 65)); strokes.stroke()
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 2 ? "@2x" : ""
        try rep.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
