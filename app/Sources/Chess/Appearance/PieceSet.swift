import AppKit

/// A set of pieces: the built-in "clean" SVGs, or twelve images of your own
/// (wK wQ wR wB wN wP bK bQ bR bB bN bP, .svg or .png) copied into
/// ~/.chess/pieces/<name>/.
struct PieceSet: Identifiable, Equatable {
    let id: String
    let name: String
    /// Where your images are; nil for the built-in set.
    let folder: URL?

    static let builtIn = PieceSet(id: "clean", name: "Clean", folder: nil)
    static let codes = ["wK", "wQ", "wR", "wB", "wN", "wP", "bK", "bQ", "bR", "bB", "bN", "bP"]
    static let imageTypes = ["svg", "png"]

    var isCustom: Bool { folder != nil }

    /// The picture for one piece, as a vector or bitmap image; nil if the set lacks it.
    func source(_ code: String) -> NSImage? {
        guard let folder else { return PieceArt.svg[code].flatMap { NSImage(data: Data($0.utf8)) } }
        for type in Self.imageTypes {
            if let image = NSImage(contentsOf: folder.appendingPathComponent("\(code).\(type)")) { return image }
        }
        return nil
    }
}

/// The pieces, rendered once per set to bitmaps. Drawing an SVG on every
/// frame of a slide is what made moves stutter; a bitmap only gets moved.
@MainActor
enum PieceImages {
    /// Sharp for squares up to ~160 pt on a Retina screen.
    private static let pixels = 320
    private static var cache: [String: NSImage] = [:]

    /// A piece from a set; a piece the set lacks comes from the built-in one.
    static func image(_ code: String, in set: PieceSet) -> NSImage {
        let key = "\(set.id)/\(code)"
        if let hit = cache[key] { return hit }
        let source = set.source(code) ?? PieceSet.builtIn.source(code)
        let image = source.flatMap(rasterize) ?? NSImage()
        cache[key] = image
        return image
    }

    /// Forgets a set's bitmaps, for a set that was replaced or deleted.
    static func forget(_ set: PieceSet) {
        cache = cache.filter { !$0.key.hasPrefix("\(set.id)/") }
    }

    private static func rasterize(_ source: NSImage) -> NSImage? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        source.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: NSSize(width: 42, height: 42))
        image.addRepresentation(rep)
        return image
    }
}
