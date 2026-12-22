import AppKit
import SwiftUI

/// Stash's warm look: paper-like off-white in light mode, warm charcoal in dark mode.
enum Theme {
    static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }
    static func hex(_ v: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }

    static let background = dynamic(light: hex(0xFBF8F3), dark: hex(0x22201D))
    static let sidebar    = dynamic(light: hex(0xF4EFE6), dark: hex(0x1B1A18))
    static let border     = dynamic(light: hex(0xE6DED1), dark: hex(0x3A3631))
    static let text       = dynamic(light: hex(0x2B2620), dark: hex(0xEFE9E0))
    static let secondary  = dynamic(light: hex(0x857A6C), dark: hex(0xA69C8F))
    static let faint      = dynamic(light: hex(0xB3A897), dark: hex(0x6E665C))
    static let star       = Color(nsColor: hex(0xD99A1E))
    static let urgent     = Color(nsColor: hex(0xD8573A))

    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// The highlight color, chosen from the menu-bar menu and saved in UserDefaults.
enum AccentChoice: String, CaseIterable {
    case amber, coral, sage, sky, plum, graphite

    static let defaultsKey = "accentColor"
    static var current: AccentChoice {
        get { AccentChoice(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "") ?? .amber }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: defaultsKey) }
    }

    var title: String { rawValue.capitalized }
    var nsColor: NSColor {
        switch self {
        case .amber: Theme.hex(0xE0A030)
        case .coral: Theme.hex(0xE07050)
        case .sage: Theme.hex(0x6FA37A)
        case .sky: Theme.hex(0x4F8FD6)
        case .plum: Theme.hex(0x9B6FC4)
        case .graphite: Theme.hex(0x7D766D)
        }
    }
    var color: Color { Color(nsColor: nsColor) }
}

/// What kind of thing an entry is, shown as a small colored tag.
enum ClipTag {
    case link, image, code, color, text

    init(_ e: ClipEntry) {
        if e.kind == .image { self = .image; return }
        if e.isLink { self = .link; return }
        let t = e.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.range(of: #"^#?[0-9a-fA-F]{6}$"#, options: .regularExpression) != nil { self = .color; return }
        self = ClipTag.looksLikeCode(t) ? .code : .text
    }

    private static func looksLikeCode(_ t: String) -> Bool {
        let markers = ["{", "}", "();", "=>", "->", "func ", "def ", "const ", "let ", "import ",
                       "return ", "</", "&&", "||", "#!/", "$ "]
        let hits = markers.filter { t.contains($0) }.count
        let indented = t.contains("\n    ") || t.contains("\n\t")
        return hits >= 2 || (hits >= 1 && indented)
    }

    var label: String {
        switch self { case .link: "Link"; case .image: "Image"; case .code: "Code"; case .color: "Color"; case .text: "Text" }
    }
    var symbol: String {
        switch self {
        case .link: "link"; case .image: "photo"; case .code: "chevron.left.forwardslash.chevron.right"
        case .color: "paintpalette"; case .text: "text.alignleft"
        }
    }
    var tint: Color {
        switch self {
        case .link: Color(nsColor: Theme.hex(0x3F7FC9))
        case .image: Color(nsColor: Theme.hex(0x3E9A6E))
        case .code: Color(nsColor: Theme.hex(0x8A5CC2))
        case .color: Color(nsColor: Theme.hex(0xC9663F))
        case .text: Color(nsColor: Theme.hex(0x8C8273))
        }
    }
}

/// The menu-bar icon: three stacked cards, drawn as a template so macOS tints it.
enum StashIcon {
    static func menuBar() -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 16), flipped: false) { _ in
            NSColor.black.setStroke()
            NSColor.black.setFill()
            let back = NSBezierPath(roundedRect: NSRect(x: 4.5, y: 10.5, width: 9, height: 3), xRadius: 1.2, yRadius: 1.2)
            back.lineWidth = 1.3; back.stroke()
            let mid = NSBezierPath(roundedRect: NSRect(x: 2.5, y: 7.5, width: 13, height: 3), xRadius: 1.2, yRadius: 1.2)
            mid.lineWidth = 1.3; mid.stroke()
            NSBezierPath(roundedRect: NSRect(x: 1, y: 1.5, width: 16, height: 5.5), xRadius: 1.8, yRadius: 1.8).fill()
            return true
        }
        img.isTemplate = true
        return img
    }
}
