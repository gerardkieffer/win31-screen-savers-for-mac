import AppKit

/// The 20 static colors of the Windows 3.1 default palette.
enum WindowsPalette {
    static let colors: [(name: String, rgb: UInt32)] = [
        ("Black", 0x000000), ("Dark red", 0x800000), ("Dark green", 0x008000),
        ("Olive", 0x808000), ("Navy", 0x000080), ("Purple", 0x800080),
        ("Teal", 0x008080), ("Light gray", 0xC0C0C0), ("Money green", 0xC0DCC0),
        ("Sky blue", 0xA6CAF0), ("Cream", 0xFFFBF0), ("Medium gray", 0xA0A0A4),
        ("Dark gray", 0x808080), ("Red", 0xFF0000), ("Green", 0x00FF00),
        ("Yellow", 0xFFFF00), ("Blue", 0x0000FF), ("Magenta", 0xFF00FF),
        ("Cyan", 0x00FFFF), ("White", 0xFFFFFF),
    ]

    /// A canvas pixel for the color at `index`.
    static func pixel(_ index: Int) -> UInt32 { 0xFF00_0000 | colors[index].rgb }

    /// Fills a pop-up menu with the colors and their swatches.
    static func fill(_ popup: NSPopUpButton) {
        for color in colors {
            popup.addItem(withTitle: color.name)
            popup.lastItem?.image = swatch(color.rgb)
        }
    }

    private static func swatch(_ rgb: UInt32) -> NSImage {
        NSImage(size: NSSize(width: 14, height: 14), flipped: false) { rect in
            NSColor(srgbRed: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255,
                    blue: CGFloat(rgb & 0xFF) / 255, alpha: 1).setFill()
            rect.fill()
            NSColor.gray.setStroke()
            NSBezierPath(rect: rect).stroke()
            return true
        }
    }
}
