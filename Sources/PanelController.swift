import AppKit
import SwiftUI

/// A borderless panel that can take keyboard focus without activating the app,
/// so the app you were in stays frontmost and receives the paste (like Spotlight / Raycast).
final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class PanelController: NSObject, NSWindowDelegate {
    private let store: ClipStore
    private let watcher: ClipboardWatcher
    private let model = PanelModel()
    private var panel: KeyPanel!
    private var keyMonitor: Any?
    private var askedForAccessibility = false
    private var lastHide = Date.distantPast

    /// Where the menu-bar icon is on screen, so the panel can drop down from it.
    var anchorRect: () -> NSRect? = { nil }
    var onSettings: () -> Void = {}

    init(store: ClipStore, watcher: ClipboardWatcher) {
        self.store = store
        self.watcher = watcher
        super.init()

        panel = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: 680, height: 460),
                         styleMask: [.nonactivatingPanel, .borderless],
                         backing: .buffered, defer: false)
        panel.isMovableByWindowBackground = false
        panel.isOpaque = false
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.delegate = self
        panel.contentView = NSHostingView(rootView: HistoryView(
            store: store, model: model,
            onPaste: { [weak self] in self?.paste($0, simulatePaste: true) },
            onSettings: { [weak self] in self?.hide(); self?.onSettings() }))
    }

    func setAccent(_ a: AccentChoice) { model.accent = a }

    var isVisible: Bool { panel.isVisible }

    func toggle() {
        if isVisible { hide(); return }
        // Clicking the menu-bar icon while open first closes the panel (it loses focus);
        // don't immediately reopen it from that same click.
        if Date().timeIntervalSince(lastHide) < 0.25 { return }
        show()
    }

    func show() {
        model.query = ""
        model.selection = 0
        model.filter = .all
        store.prune()

        position()
        model.showHints = false
        panel.makeKeyAndOrderFront(nil)
        model.focusToken = UUID()
        installKeyMonitor()
    }

    /// Drops down from the menu-bar icon, kept inside the screen's edges.
    private func position() {
        let size = panel.frame.size
        if let anchor = anchorRect(),
           let screen = NSScreen.screens.first(where: { $0.frame.contains(NSPoint(x: anchor.midX, y: anchor.midY)) }) {
            let f = screen.visibleFrame
            var x = anchor.midX - size.width / 2
            x = min(max(x, f.minX + 8), f.maxX - size.width - 8)
            panel.setFrameOrigin(NSPoint(x: x, y: anchor.minY - size.height - 6))
        } else if let f = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame {
            // Icon hidden (e.g. a full-screen app or a crowded menu bar): drop from the top right.
            panel.setFrameOrigin(NSPoint(x: f.maxX - size.width - 12, y: f.maxY - size.height - 6))
        }
    }

    func hide() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        if panel.isVisible { lastHide = Date() }
        panel.orderOut(nil)
        model.dropPreview()
    }

    func windowDidResignKey(_ notification: Notification) { hide() }

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            guard let self, self.panel.isKeyWindow else { return event }
            if event.type == .flagsChanged {
                let held = event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command
                if held != self.model.showHints { self.model.showHints = held }
                return event
            }
            return self.handle(event) ? nil : event
        }
    }

    /// Returns true if the key was handled.
    private func handle(_ event: NSEvent) -> Bool {
        let results = model.results(from: store.entries)
        let cmd = event.modifierFlags.contains(.command)

        switch event.keyCode {
        case 53: hide(); return true                                    // esc
        case 48:                                                         // tab: All ⇄ Starred
            model.filter = model.filter == .all ? .starred : .all
            return true
        case 1 where cmd:                                                // ⌘S: star / unstar
            if results.indices.contains(model.selection) {
                let id = results[model.selection].id
                store.toggleStar(id)
                // Keep the same item selected after it moves between sections.
                if let i = model.results(from: store.entries).firstIndex(where: { $0.id == id }) {
                    model.selection = i
                } else {
                    model.selection = min(model.selection, max(0, results.count - 2))
                }
            }
            return true
        case 31 where cmd:                                               // ⌘O: open link
            if results.indices.contains(model.selection), results[model.selection].isLink,
               let url = URL(string: results[model.selection].text.trimmingCharacters(in: .whitespacesAndNewlines)) {
                hide()
                NSWorkspace.shared.open(url)
            }
            return true
        case 125: if model.selection < results.count - 1 { model.selection += 1 }; return true // ↓
        case 126: if model.selection > 0 { model.selection -= 1 }; return true                // ↑
        case 36, 76:                                                     // return / enter
            if results.indices.contains(model.selection) {
                paste(results[model.selection], simulatePaste: !cmd)
            }
            return true
        case 51 where cmd:                                               // ⌘⌫
            if results.indices.contains(model.selection) {
                store.delete(results[model.selection].id)
                model.selection = min(model.selection, max(0, results.count - 2))
            }
            return true
        default:
            if cmd, let ch = event.charactersIgnoringModifiers, let n = Int(ch), (1...9).contains(n) {
                if results.indices.contains(n - 1) { paste(results[n - 1], simulatePaste: true) }
                return true
            }
            return false
        }
    }

    private func paste(_ entry: ClipEntry, simulatePaste: Bool) {
        let pb = NSPasteboard.general
        pb.clearContents()
        if entry.kind == .image {
            guard let url = store.imageURL(entry), let png = try? Data(contentsOf: url) else { return }
            pb.setData(png, forType: .png)
            // Some apps only accept TIFF, so offer both.
            if let tiff = NSImage(data: png)?.tiffRepresentation { pb.setData(tiff, forType: .tiff) }
        } else {
            pb.setString(entry.text, forType: .string)
        }
        watcher.skipCurrentChange()
        store.bump(id: entry.id)
        hide()
        guard simulatePaste else { return }

        // Pasting into the other app means sending ⌘V, which needs Accessibility permission.
        // Without it the item is still copied, so ⌘V by hand works.
        guard AXIsProcessTrusted() else {
            if !askedForAccessibility {
                askedForAccessibility = true
                let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
                _ = AXIsProcessTrustedWithOptions(opts)
            }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            let src = CGEventSource(stateID: .combinedSessionState)
            let down = CGEvent(keyboardEventSource: src, virtualKey: 9, keyDown: true)  // V
            let up = CGEvent(keyboardEventSource: src, virtualKey: 9, keyDown: false)
            down?.flags = .maskCommand
            up?.flags = .maskCommand
            down?.post(tap: .cghidEventTap)
            up?.post(tap: .cghidEventTap)
        }
    }
}
