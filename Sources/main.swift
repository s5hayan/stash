import AppKit
import Carbon
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let store = ClipStore()
    lazy var watcher = ClipboardWatcher(store: store)
    lazy var panel = PanelController(store: store, watcher: watcher)
    let starredMenu = NSMenu()
    let settingsMenu = NSMenu()
    var statusItem: NSStatusItem!
    var hotKey: HotKey?
    var pruneTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMainMenu()
        buildStatusItem()
        panel.anchorRect = { [weak self] in
            guard let button = self?.statusItem.button, let window = button.window else { return nil }
            return window.convertToScreen(button.convert(button.bounds, to: nil))
        }
        panel.onSettings = { [weak self] in self?.showSettingsMenu() }
        watcher.start()

        // ⌥Space opens the history from anywhere (same as Raycast's default). kVK_Space = 49
        hotKey = HotKey(keyCode: 49, modifiers: UInt32(optionKey)) { [weak self] in
            self?.panel.toggle()
        }

        // Delete anything older than 30 days, now and every hour.
        let t = Timer(timeInterval: 3600, repeats: true) { [weak self] _ in self?.store.prune() }
        RunLoop.main.add(t, forMode: .common)
        pruneTimer = t

        if CommandLine.arguments.contains("--show") {
            // Give the menu-bar icon a moment to be placed so the panel can drop from it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.panel.show() }
        }
    }

    /// Left-click the icon to open Stash; right-click (or ⌃-click) for settings.
    private func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = StashIcon.menuBar()
            button.setAccessibilityLabel("Stash")
            button.toolTip = "Stash  ⌥Space"
            button.target = self
            button.action = #selector(statusItemClicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        let menu = settingsMenu
        let open = NSMenuItem(title: "Open Stash", action: #selector(openPanel), keyEquivalent: " ")
        open.keyEquivalentModifierMask = [.option]
        menu.addItem(open)
        let starred = NSMenuItem(title: "Starred", action: nil, keyEquivalent: "")
        starred.image = NSImage(systemSymbolName: "star", accessibilityDescription: nil)
        starredMenu.delegate = self
        starred.submenu = starredMenu
        menu.addItem(starred)
        menu.addItem(.separator())

        let accentItem = NSMenuItem(title: "Accent Color", action: nil, keyEquivalent: "")
        let accentMenu = NSMenu()
        for choice in AccentChoice.allCases {
            let item = NSMenuItem(title: choice.title, action: #selector(pickAccent(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = choice.rawValue
            item.image = Self.swatch(choice.nsColor)
            item.state = choice == AccentChoice.current ? .on : .off
            accentMenu.addItem(item)
        }
        accentItem.submenu = accentMenu
        menu.addItem(accentItem)
        let login = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin(_:)), keyEquivalent: "")
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(NSMenuItem(title: "Show Data Folder in Finder", action: #selector(revealFile), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Clear History…", action: #selector(clearHistory), keyEquivalent: ""))
        menu.addItem(.separator())
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        let about = NSMenuItem(title: "Stash \(version)", action: nil, keyEquivalent: "")
        about.isEnabled = false
        menu.addItem(about)
        menu.addItem(NSMenuItem(title: "Quit Stash", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        menu.items.forEach { if $0.action != #selector(NSApplication.terminate(_:)) && $0.target == nil { $0.target = self } }
    }

    @objc private func statusItemClicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showSettingsMenu()
        } else {
            panel.toggle()
        }
    }

    /// Shows the settings menu under the icon (a status item with a fixed menu can't also open the panel).
    func showSettingsMenu() {
        statusItem.menu = settingsMenu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func pickAccent(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let choice = AccentChoice(rawValue: raw) else { return }
        AccentChoice.current = choice
        panel.setAccent(choice)
        sender.menu?.items.forEach { $0.state = $0 === sender ? .on : .off }
    }

    private static func swatch(_ color: NSColor) -> NSImage {
        NSImage(size: NSSize(width: 12, height: 12), flipped: false) { r in
            color.setFill()
            NSBezierPath(ovalIn: r.insetBy(dx: 1, dy: 1)).fill()
            return true
        }
    }

    /// Accessory apps still need an Edit menu so ⌘C/⌘V/⌘A work in the search field.
    private func buildMainMenu() {
        let main = NSMenu()
        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        NSApp.mainMenu = main
    }

    @objc private func openPanel() { panel.show() }

    /// Rebuilt each time it opens, so it always matches what's starred.
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === starredMenu else { return }
        menu.removeAllItems()
        let items = store.entries.filter(\.starred)
        if items.isEmpty {
            let empty = NSMenuItem(title: "Star items in the panel with ⌘S", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
            return
        }
        for e in items {
            let title = e.text.trimmingCharacters(in: .whitespacesAndNewlines)
                .components(separatedBy: .newlines).first ?? ""
            let item = NSMenuItem(title: String(title.prefix(60)), action: #selector(copyStarred(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = e.id
            item.image = e.kind == .image ? store.thumbnail(e).map(Self.menuIcon)
                : NSImage(systemSymbolName: e.isLink ? "link" : "text.alignleft", accessibilityDescription: nil)
            item.toolTip = e.isLink ? "Click to copy · ⌥-click to open in browser" : "Click to copy"
            menu.addItem(item)
        }
    }

    private static func menuIcon(_ img: NSImage) -> NSImage {
        let copy = img.copy() as! NSImage
        copy.size = NSSize(width: 16, height: 16)
        return copy
    }

    @objc private func copyStarred(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID,
              let e = store.entries.first(where: { $0.id == id }) else { return }
        // ⌥-click opens a starred link instead of copying it.
        if e.isLink, NSEvent.modifierFlags.contains(.option),
           let url = URL(string: e.text.trimmingCharacters(in: .whitespacesAndNewlines)) {
            NSWorkspace.shared.open(url); return
        }
        let pb = NSPasteboard.general
        pb.clearContents()
        if e.kind == .image, let url = store.imageURL(e), let png = try? Data(contentsOf: url) {
            pb.setData(png, forType: .png)
        } else {
            pb.setString(e.text, forType: .string)
        }
        watcher.skipCurrentChange()
    }

    @objc private func revealFile() { NSWorkspace.shared.activateFileViewerSelecting([store.fileURL.deletingLastPathComponent()]) }

    @objc private func toggleLogin(_ sender: NSMenuItem) {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            NSLog("Launch at login failed: \(error)")
        }
        sender.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func clearHistory() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Clear your stash?"
        alert.informativeText = "This permanently deletes \(store.entries.count - store.starredCount) items. Your \(store.starredCount) starred items are kept."
        alert.addButton(withTitle: "Clear")
        alert.addButton(withTitle: "Cancel")
        alert.alertStyle = .warning
        if alert.runModal() == .alertFirstButtonReturn { store.clearUnstarred() }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
