// Renders Chess's app icon (the white knight on a violet board tile) into an
// .iconset folder for iconutil. usage: make-icon <knight.svg> <out.iconset>
import AppKit

let args = CommandLine.arguments
guard args.count == 3, let knight = NSImage(contentsOfFile: args[1]) else {
    FileHandle.standardError.write(Data("usage: make-icon <knight.svg> <out.iconset>\n".utf8))
    exit(1)
}
let out = URL(fileURLWithPath: args[2])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func render(_ pixels: Int) -> Data? {
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(pixels)
    // Apple's icon grid: the tile fills ~80% of the canvas.
    let tile = NSRect(x: s * 0.1, y: s * 0.1, width: s * 0.8, height: s * 0.8)
    let shape = NSBezierPath(roundedRect: tile, xRadius: s * 0.18, yRadius: s * 0.18)
    NSGradient(starting: NSColor(srgbRed: 0x73 / 255, green: 0x5F / 255, blue: 1, alpha: 1),
               ending: NSColor(srgbRed: 0x4E / 255, green: 0x2F / 255, blue: 0xD0 / 255, alpha: 1))?.draw(in: shape, angle: -90)
    // A lighter square in the corner hints at the board.
    NSColor(srgbRed: 0xAD / 255, green: 0xAF / 255, blue: 0xE0 / 255, alpha: 0.35).setFill()
    NSBezierPath(rect: NSRect(x: tile.minX, y: tile.midY, width: tile.width / 2, height: tile.height / 2)).fill()
    knight.draw(in: tile.insetBy(dx: s * 0.06, dy: s * 0.06))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        try render(base * scale)?.write(to: out.appendingPathComponent(name))
    }
}
