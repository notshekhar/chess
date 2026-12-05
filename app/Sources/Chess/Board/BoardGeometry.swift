import AppKit
import SwiftUI

/// Where squares sit on a board of a given size, for either orientation.
struct BoardGeometry {
    let size: CGFloat
    let flipped: Bool

    var square: CGFloat { size / 8 }

    func origin(_ index: Int) -> CGPoint {
        let file = CGFloat(index % 8), rank = CGFloat(index / 8)
        return flipped ? CGPoint(x: (7 - file) * square, y: rank * square)
                       : CGPoint(x: file * square, y: (7 - rank) * square)
    }

    func center(_ index: Int) -> CGPoint {
        let o = origin(index)
        return CGPoint(x: o.x + square / 2, y: o.y + square / 2)
    }

    func index(at point: CGPoint) -> Int? {
        guard point.x >= 0, point.y >= 0, point.x < size, point.y < size else { return nil }
        let col = Int(point.x / square), row = Int(point.y / square)
        return flipped ? row * 8 + (7 - col) : (7 - row) * 8 + col
    }
}

/// The SVG pieces, rendered once to bitmaps. Drawing the SVG itself on every
/// frame of a slide is what made moves stutter; a bitmap only gets moved.
@MainActor
enum PieceImages {
    /// Sharp for squares up to ~160 pt on a Retina screen.
    private static let pixels = 320
    private static var cache: [String: NSImage] = [:]

    static func image(_ code: String) -> NSImage {
        if let hit = cache[code] { return hit }
        let image = PieceArt.svg[code].flatMap { NSImage(data: Data($0.utf8)) }.flatMap(rasterize) ?? NSImage()
        cache[code] = image
        return image
    }

    private static func rasterize(_ svg: NSImage) -> NSImage? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        svg.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: svg.size)
        image.addRepresentation(rep)
        return image
    }
}

struct PieceImage: View {
    let code: String
    var body: some View {
        Image(nsImage: PieceImages.image(code)).resizable().interpolation(.high).antialiased(true)
    }
}
