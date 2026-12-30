import AppKit

// Keep the device glyph adaptive; status emoji are rendered separately as text.
enum MenuBarIcon {
    static func attributedTitle(_ title: String) -> NSAttributedString {
        let text = NSMutableAttributedString(string: title)
        let digits = title.prefix { $0.isNumber || $0 == "%" || $0 == "?" }
        if !digits.isEmpty {
            text.addAttribute(.font, value: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium),
                              range: NSRange(location: 0, length: digits.utf16.count))
        }
        if digits.isEmpty && !title.isEmpty {
            text.addAttribute(.font, value: NSFont.systemFont(ofSize: 12), range: NSRange(location: 0, length: text.length))
        } else if let gap = title.range(of: " ") {
            text.addAttribute(.kern, value: -2, range: NSRange(gap, in: title))
            text.addAttribute(.font, value: NSFont.systemFont(ofSize: 12),
                              range: NSRange(gap.upperBound..., in: title))
        }
        return text
    }

    static func image(symbol: String) -> NSImage {
        let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [.black]))
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.set()
            if let glyph = glyph {
                let scale = min((symbol == "keyboard" ? 20 : 18) / glyph.size.width, 16 / glyph.size.height)
                let size = NSSize(width: glyph.size.width * scale, height: glyph.size.height * scale)
                glyph.draw(in: NSRect(x: (18 - size.width) / 2, y: (18 - size.height) / 2 + (symbol == "keyboard" ? 1 : 0), width: size.width, height: size.height))
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
