// Renders IconArt into an .iconset folder for iconutil. Compiled and run by scripts/build-app.sh.
import CoreGraphics
import Foundation
import ImageIO

let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let context = CGContext(
            data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        // The macOS icon grid: an 824 px rounded square centred on a 1024 px canvas.
        let inset = CGFloat(pixels) * 100 / 1024
        IconArt.draw(in: context, rect: CGRect(x: 0, y: 0, width: pixels, height: pixels).insetBy(dx: inset, dy: inset))

        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        let file = CGImageDestinationCreateWithURL(folder.appendingPathComponent(name) as CFURL, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(file, context.makeImage()!, nil)
        guard CGImageDestinationFinalize(file) else { fatalError("could not write \(name)") }
    }
}
