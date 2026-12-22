// Draws Stash's app icon and writes Resources/AppIcon.icns.
// Run: swift scripts/make-icon.swift   (only needed when changing the icon)
import AppKit

func hex(_ v: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: a)
}

func draw(_ s: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(s), pixelsHigh: Int(s), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let u = s / 1024
    // macOS icon grid: 824pt tile inside a 1024 canvas.
    let tile = NSRect(x: 100 * u, y: 100 * u, width: 824 * u, height: 824 * u)
    let bg = NSBezierPath(roundedRect: tile, xRadius: 185 * u, yRadius: 185 * u)
    NSGradient(starting: hex(0xFBF3E4), ending: hex(0xF1DFC2))!.draw(in: bg, angle: -90)
    hex(0xE2CDAA).setStroke(); bg.lineWidth = 4 * u; bg.stroke()

    func card(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: NSColor) {
        let r = NSRect(x: x * u, y: y * u, width: w * u, height: h * u)
        let shadow = NSBezierPath(roundedRect: r.offsetBy(dx: 0, dy: -10 * u), xRadius: 42 * u, yRadius: 42 * u)
        hex(0x8A6A3A, 0.18).setFill(); shadow.fill()
        c.setFill(); NSBezierPath(roundedRect: r, xRadius: 42 * u, yRadius: 42 * u).fill()
    }
    card(330, 600, 364, 120, hex(0xF0C26A))   // back card
    card(270, 470, 484, 140, hex(0xE59A3F))   // middle card
    card(210, 250, 604, 240, hex(0x3A2F25))   // front card (the stash)
    // A small "lip" line on the front card, like a drawer.
    hex(0xFBF3E4, 0.9).setFill()
    NSBezierPath(roundedRect: NSRect(x: 432 * u, y: 352 * u, width: 160 * u, height: 26 * u), xRadius: 13 * u, yRadius: 13 * u).fill()
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath)
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        try! draw(CGFloat(base * scale)).representation(using: .png, properties: [:])!
            .write(to: iconset.appendingPathComponent(name))
    }
}
try! draw(1024).representation(using: .png, properties: [:])!.write(to: root.appendingPathComponent("Resources/AppIcon.png"))
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset.path, "-o", root.appendingPathComponent("Resources/AppIcon.icns").path]
try! p.run(); p.waitUntilExit()
print(p.terminationStatus == 0 ? "Wrote Resources/AppIcon.icns" : "iconutil failed")
