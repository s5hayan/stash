// Renders README screenshots of Stash from made-up sample items (never your real clipboard).
// Run: scripts/screenshots.sh   → writes docs/screenshot-light.png, docs/screenshot-dark.png, docs/tags.png
import AppKit
import SwiftUI

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)

let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

// MARK: Sample stash in a throwaway folder

let dir = FileManager.default.temporaryDirectory.appendingPathComponent("stash-screenshots-\(UUID().uuidString)")
let imagesDir = dir.appendingPathComponent("images")
try! FileManager.default.createDirectory(at: imagesDir, withIntermediateDirectories: true)

func sampleImagePNG() -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1440, pixelsHigh: 900, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let r = NSRect(x: 0, y: 0, width: 1440, height: 900)
    NSGradient(starting: Theme.hex(0xF6C98A), ending: Theme.hex(0x8FB8DE))!.draw(in: r, angle: -90)
    Theme.hex(0xFFF1D6).setFill(); NSBezierPath(ovalIn: NSRect(x: 980, y: 520, width: 200, height: 200)).fill()
    Theme.hex(0x6F9A72).setFill()
    let hill = NSBezierPath(); hill.move(to: .zero)
    hill.curve(to: NSPoint(x: 1440, y: 260), controlPoint1: NSPoint(x: 420, y: 520), controlPoint2: NSPoint(x: 900, y: 80))
    hill.line(to: NSPoint(x: 1440, y: 0)); hill.close(); hill.fill()
    Theme.hex(0x4E7A5A).setFill()
    let near = NSBezierPath(); near.move(to: NSPoint(x: 0, y: 180))
    near.curve(to: NSPoint(x: 1440, y: 60), controlPoint1: NSPoint(x: 500, y: 60), controlPoint2: NSPoint(x: 1000, y: 260))
    near.line(to: NSPoint(x: 1440, y: 0)); near.line(to: .zero); near.close(); near.fill()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let minute: TimeInterval = 60, hour = 60 * minute, day = 24 * hour
func item(_ kind: ClipKind, _ text: String, _ source: String, ago: TimeInterval, starred: Bool = false) -> ClipEntry {
    var e = ClipEntry(kind: kind, text: text, sourceApp: source)
    e.date = Date().addingTimeInterval(-ago)
    e.starred = starred
    return e
}

var entries: [ClipEntry] = [
    item(.text, """
    func prune() {
        let cutoff = Date() - retention
        entries.removeAll {
            !$0.starred && $0.date < cutoff
        }
    }
    """, "Xcode", ago: 8 * minute),
    item(.text, "#E0A030", "Figma", ago: 24 * minute),
    item(.image, "Image 1440×900", "Screenshot", ago: 70 * minute),
    item(.text, "https://github.com/s5hayan/stash", "Safari", ago: 9 * day, starred: true),
    item(.text, "Running 10 minutes late, start without me!", "Messages", ago: 3 * day),
    item(.text, "https://en.wikipedia.org/wiki/Clipboard_(computing)", "Safari", ago: 17 * day),
    item(.text, "Flight 504 · Gate 22 · Seat 14C", "Mail", ago: 28 * day),
]
let png = sampleImagePNG()
let imageIndex = entries.firstIndex { $0.kind == .image }!
let name = entries[imageIndex].id.uuidString
try! png.write(to: imagesDir.appendingPathComponent(name + ".png"))
try! ClipStore.thumbnailPNG(png, maxPixels: 96)!.write(to: imagesDir.appendingPathComponent(name + "-thumb.png"))
entries[imageIndex].imageFile = name + ".png"
entries[imageIndex].thumbFile = name + "-thumb.png"
entries[imageIndex].imageHash = "sample"

let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
try! encoder.encode(entries).write(to: dir.appendingPathComponent("history.json"))
let store = ClipStore(directory: dir)

// MARK: Rendering

/// Draws a view in an off-screen window, so no screen-recording permission is needed.
func render<V: View>(_ view: V, dark: Bool, to file: String) {
    let host = NSHostingView(rootView: view)
    host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    let size = host.fittingSize
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
    window.backgroundColor = .clear
    window.isOpaque = false
    window.contentView = host
    host.frame = NSRect(origin: .zero, size: size)
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
    host.cacheDisplay(in: host.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(file))
    print("Wrote", file, "\(rep.pixelsWide)×\(rep.pixelsHigh)")
}

func panel(selecting text: String, accent: AccentChoice) -> some View {
    let model = PanelModel()
    model.accent = accent
    model.selection = model.results(from: store.entries).firstIndex { $0.text.hasPrefix(text) } ?? 0
    return HistoryView(store: store, model: model, onPaste: { _ in }, onSettings: {})
        .padding(28)
        .shadow(color: .black.opacity(0.18), radius: 18, y: 8)
}

render(panel(selecting: "func prune", accent: .amber), dark: false, to: "screenshot-light.png")
render(panel(selecting: "#E0A030", accent: .sky), dark: true, to: "screenshot-dark.png")

let tags: [ClipTag] = [.link, .code, .color, .image, .text]
render(HStack(spacing: 10) { ForEach(tags.indices, id: \.self) { TagChip(tag: tags[$0]).scaleEffect(1.25).padding(.horizontal, 6) } }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.background))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.border))
        .padding(4),
       dark: false, to: "tags.png")

try? FileManager.default.removeItem(at: dir)
