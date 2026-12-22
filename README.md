<p align="center"><img src="Resources/AppIcon.png" width="128" alt="Stash icon"></p>

<h1 align="center">Stash</h1>

<p align="center"><b>A small, light clipboard history for your Mac.</b><br>
Press ⌥ Space to see everything you've copied. Nothing leaves your Mac, and old items clear themselves after 30 days.</p>

<p align="center"><a href="https://github.com/s5hayan/stash/releases/latest"><b>⬇ Download Stash for Mac</b></a><br>
<sub>Free · about 1 MB · macOS 14 Sonoma or later · Apple Silicon and Intel</sub></p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshot-dark.png">
    <img src="docs/screenshot-light.png" width="720" alt="Stash showing starred links, today's code snippet, a color and a screenshot, with countdown rings beside each item">
  </picture>
</p>

---

## How to install

**1. Download.** Click [Download Stash for Mac](https://github.com/s5hayan/stash/releases/latest). On that page, click **Stash-1.0.0.dmg** (the version number may be higher).

**2. Drag it into Applications.** Open the file you downloaded. A window appears. Drag the **Stash** icon onto the **Applications** folder next to it.

**3. Open it.** Open your Applications folder and double-click **Stash**.

The first time, your Mac shows a message saying it couldn't check Stash. That's expected. It happens because Stash is a free app that hasn't been through Apple's paid approval. To open it anyway:

1. Click **Done** on the message.
2. Open **System Settings** (the gear icon in your Dock, or  menu → System Settings).
3. Click **Privacy & Security** in the sidebar, then scroll to the bottom.
4. Next to *"Stash" was blocked*, click **Open Anyway**, then enter your password.

You only do this once.

**4. You're done.** A small icon of three stacked cards appears at the top right of your screen, in the menu bar. Copy something, then press **⌥ Option + Space** to see it.

> **The first time you paste,** your Mac asks to let Stash control your computer (this is called *Accessibility*). Click **Open System Settings** and switch Stash on. Stash needs this to paste into the app you're using. If you'd rather not allow it, Stash still copies the item, and you press **⌘ V** yourself.

**Optional:** to have Stash start every time you turn on your Mac, right-click the menu-bar icon and choose **Launch at Login**.

---

## How to use it

Press **⌥ Option + Space** from anywhere, or click the menu-bar icon.

- **Find something:** start typing to search.
- **Paste it:** use the arrow keys to pick an item, then press **Return**.
- **Keep it for good:** press **⌘ S** to star an item. Starred items stay at the top and are never deleted, which is handy for links you use all the time.
- **See only starred items:** press **Tab**.
- **Close:** press **Esc**.

Hold **⌘** while Stash is open to see every shortcut. Right-click the menu-bar icon for settings, such as the accent color or clearing your history.

### Tags

Stash recognises what you copied and gives it a colored tag, so you can spot it at a glance:

<p><img src="docs/tags.png" width="435" alt="Link, Code, Color, Image and Text tags"></p>

| Tag | What it is |
|---|---|
| **Link** | A web address. Press **⌘ O** to open it in your browser. |
| **Code** | A code snippet or Terminal command, shown in a code font. |
| **Color** | A hex color like `#E0A030`, shown as a color swatch. |
| **Image** | A screenshot or copied picture, shown as a preview. |
| **Text** | Everything else. |

### Countdown rings

Each item has a small ring that empties as its 30 days run out, and turns red in the last few days. Starred items have a full gold ring, because they're never deleted.

## Your privacy

- Everything you copy stays on your Mac. Stash never connects to the internet.
- Items you copy from password managers (like 1Password or Bitwarden) are never saved.
- Anything you haven't starred is deleted after 30 days.

## Questions

**Why does my Mac warn me when I first open it?**
Apple charges developers $99 a year to approve apps. Stash is free and hasn't been through that yet, so your Mac asks you to confirm once. The code is public on this page, so anyone can check what it does.

**Is it heavy on my Mac?**
No. It uses about 10 MB of memory, less than a single browser tab, and almost no battery.

**I have macOS Tahoe. Do I need this?**
Tahoe has a clipboard history built into Spotlight. Stash adds starred items, images, a 30-day clean-up, and works on older versions of macOS too.

**How do I remove it?**
Right-click the menu-bar icon and choose **Show Data Folder in Finder**, then delete that **Stash** folder. Then choose **Quit Stash** and drag the app from Applications to the Trash.

---

## For developers

<details>
<summary>Build from source, project layout and releasing</summary>

### Build from source

You need the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/s5hayan/stash.git
cd stash
./build.sh --install     # build, copy to ~/Applications, and launch
```

Other commands:

```bash
./build.sh               # build only, into build/Stash.app
scripts/package.sh       # make dist/Stash-<version>.dmg and .zip
git pull && ./build.sh --install   # update to the latest code
```

### Shortcuts

| Keys | Action |
|---|---|
| ⌥Space | Open or close Stash |
| ↑ ↓ | Move through the list |
| ↵ | Paste into the app you were using |
| ⌘↵ | Copy only |
| ⌘1–9 | Quick-paste one of the first nine items |
| ⌘S | Star or unstar the selected item |
| ⇥ | Show all items or starred only |
| ⌘O | Open the selected link in your browser |
| ⌘⌫ | Delete the selected item |
| esc | Close |

### How it works

- History is stored in `~/Library/Application Support/Stash/` (`history.json` plus an `images/` folder), readable only by your user account.
- Items marked with the [nspasteboard.org](http://nspasteboard.org) concealed or transient types are skipped.
- Up to 5000 items and 300 images are kept. Unstarred items are deleted after 30 days.

The code is plain Swift, AppKit and SwiftUI, with no dependencies:

| File | What it does |
|---|---|
| `Sources/main.swift` | Menu-bar icon, menus, hotkey |
| `Sources/PanelController.swift` | The drop-down panel, keyboard handling, pasting |
| `Sources/HistoryView.swift` | The panel's interface |
| `Sources/Theme.swift` | Colors, accent choices, type tags, menu-bar icon |
| `Sources/Store.swift` | Storage and the 30-day clean-up |
| `Sources/ClipboardWatcher.swift` | Watching the clipboard |
| `Sources/HotKey.swift` | The global shortcut |
| `scripts/make-icon.swift` | Draws the app icon |
| `scripts/screenshots.sh` | Renders the README screenshots from sample items |

### Releasing

1. Update `VERSION` (for example `1.1.0`) and commit.
2. Tag and push: `git tag v1.1.0 && git push origin v1.1.0`

GitHub Actions then builds Stash and attaches the DMG, ZIP and checksums to a new release.

You can also start a release by hand from **Actions → Release → Run workflow**. Pick the tag and which kind of GitHub Mac to build on. Untick **Publish** to only test the build; the files are then kept on the run's page. If a run sits in "Queued" and fails with *"not acquired by Runner"*, GitHub had no free Mac of that kind, so run it again with a different one.

If GitHub's Macs are all busy, publish from your own Mac: `./build.sh && scripts/package.sh`, then `gh release create v1.1.0 dist/Stash-* --title "Stash v1.1.0" --generate-notes`.

To remove the first-launch warning, the app needs an Apple Developer ID ($99/year). Build with `SIGN_IDENTITY="Developer ID Application: …"`, then package with `NOTARY_PROFILE=<profile>` to notarize.

</details>

## License

Free and open source under the [MIT License](LICENSE).
