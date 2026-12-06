import SwiftUI

/// The white knight as a template image, so macOS tints it to match the
/// menu bar; the menu bar app's top bar shows it too.
struct MenuBarKnight: View {
    var body: some View {
        Image(nsImage: Self.image)
    }

    @MainActor static let image: NSImage = {
        let source = PieceArt.svg["wN"].flatMap { NSImage(data: Data($0.utf8)) } ?? NSImage()
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            source.draw(in: rect)
            return true
        }
        image.isTemplate = true
        return image
    }()
}
