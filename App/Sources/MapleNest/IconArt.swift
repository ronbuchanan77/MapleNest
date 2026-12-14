import CoreGraphics

/// The MapleNest icon: a white maple leaf resting in a gold nest on a red rounded square.
/// The one drawing behind both the app icon (scripts/make-icon, run by build-app.sh) and the sidebar mark,
/// so it may import nothing but CoreGraphics.
enum IconArt {
    /// Draws the rounded square filling `rect`, in a context whose y axis points up.
    static func draw(in context: CGContext, rect: CGRect) {
        context.saveGState()
        defer { context.restoreGState() }
        // Everything below is laid out on a 100 x 100 square.
        context.translateBy(x: rect.minX, y: rect.minY)
        context.scaleBy(x: rect.width / 100, y: rect.height / 100)

        let square = CGRect(x: 0, y: 0, width: 100, height: 100)
        context.addPath(CGPath(roundedRect: square, cornerWidth: 22.5, cornerHeight: 22.5, transform: nil))
        context.clip()
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let reds = [color(0xD92D32), color(0x9E0F1F)] as CFArray
        let gradient = CGGradient(colorsSpace: space, colors: reds, locations: [0, 1])!
        context.drawLinearGradient(gradient, start: CGPoint(x: 50, y: 100), end: CGPoint(x: 50, y: 0), options: [])

        context.addPath(leaf)
        context.setFillColor(color(0xFFFFFF))
        context.fillPath()

        context.addPath(nest)
        context.setFillColor(color(0xFFC233))
        context.fillPath()

        // Woven twigs, left off small renderings where they would only muddy the bowl.
        if rect.width >= 100 { weave(in: context) }
    }

    private static var leaf: CGPath {
        // Right half from the top point down to the stem, as offsets from the leaf's centre line.
        let half: [(CGFloat, CGFloat)] = [
            (0, 92), (8.5, 76), (16, 79.5), (13.5, 58), (25, 69), (27.5, 63), (39, 65),
            (34.5, 53), (39, 49.5), (20, 35), (22.5, 28.5), (3.5, 31), (3.5, 20),
        ]
        let right = half.map { CGPoint(x: 50 + $0.0, y: $0.1) }
        let left = half.dropFirst().reversed().map { CGPoint(x: 50 - $0.0, y: $0.1) }
        let path = CGMutablePath()
        path.addLines(between: right + left)
        path.closeSubpath()
        return path
    }

    /// A thick bowl under the leaf.
    private static var nest: CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 10, y: 35))
        path.addCurve(to: CGPoint(x: 90, y: 35), control1: CGPoint(x: 30, y: 20), control2: CGPoint(x: 70, y: 20))
        path.addCurve(to: CGPoint(x: 10, y: 35), control1: CGPoint(x: 84, y: -0.5), control2: CGPoint(x: 16, y: -0.5))
        path.closeSubpath()
        return path
    }

    private static func weave(in context: CGContext) {
        context.addPath(nest)
        context.clip()
        context.setStrokeColor(color(0xB86E0A))
        context.setLineWidth(1.6)
        context.setLineCap(.round)
        // Each twig: start, control, end.
        let twigs: [(CGPoint, CGPoint, CGPoint)] = [
            (CGPoint(x: 8, y: 29), CGPoint(x: 32, y: 13), CGPoint(x: 68, y: 19)),
            (CGPoint(x: 30, y: 18), CGPoint(x: 66, y: 12), CGPoint(x: 92, y: 30)),
            (CGPoint(x: 15, y: 18), CGPoint(x: 38, y: 4), CGPoint(x: 62, y: 11)),
            (CGPoint(x: 45, y: 10), CGPoint(x: 68, y: 9), CGPoint(x: 84, y: 20)),
        ]
        for (start, control, end) in twigs {
            context.move(to: start)
            context.addQuadCurve(to: end, control: control)
        }
        context.strokePath()
    }

    private static func color(_ hex: UInt32) -> CGColor {
        CGColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
