<p align="center"><img src="Resources/AppIcon.png" width="128" alt="Stash icon"></p>

<h1 align="center">Stash</h1>

<p align="center">A light clipboard history for your Mac menu bar.<br>Everything stays on your Mac, and it cleans up after itself after 30 days.</p>

---

## Features

- **⌥Space**, or a click on the menu-bar icon, drops your stash down from the menu bar.
- **Text and images:** screenshots and copied pictures are saved with thumbnails.
- **Starred items:** press ⌘S on an item to keep it for good. This is handy for links you use all the time. Starred items are also in the right-click menu on the icon.
- **Time groups:** items are grouped under Today, Yesterday, This week and Earlier.
- **Countdown rings:** each item shows how much of its 30 days is left. Starred items get a full gold ring.
- **Type tags:** links, images, code, colors and text each get their own color.
- **Shortcuts:** hold ⌘ to see them.
- **Accent color:** pick one from the right-click menu.
- **Light:** about 10 MB of memory, no measurable CPU when idle, and about 1 MB to download.

## Install

You need a Mac with macOS 14 (Sonoma) or later. Apple Silicon and Intel Macs both work.

### Option 1: Download the app (easiest)

1. Go to the [latest release](https://github.com/s5hayan/stash/releases/latest).
2. Under **Assets**, click **Stash-x.y.z.dmg** to download it.
3. Open the downloaded file and drag **Stash** onto the **Applications** folder.
4. Open **Applications** and double-click **Stash**.
5. macOS will say it can't check the app, because Stash isn't approved by Apple yet. Click **Done**, then:
   - Open **System Settings → Privacy & Security**.
   - Scroll down and click **Open Anyway** next to Stash, then confirm.
6. The Stash icon (three stacked cards) appears in your menu bar. Press **⌥ Option + Space** to open it.
7. The first time you press **↵ Return** to paste, macOS asks for **Accessibility** access. Turn Stash on in that list, so it can paste for you. Without it, Stash copies the item and you press ⌘V yourself.

To start Stash every time you log in, right-click the menu-bar icon and choose **Launch at Login**.

### Option 2: Build it yourself from the code

1. Open **Terminal** (press ⌘ Space, type `Terminal`, press Return).
2. Install Apple's free developer tools, if you don't have them yet:
   ```bash
   xcode-select --install
   ```
   A window pops up. Click **Install** and wait for it to finish.
3. Download the code:
   ```bash
   git clone https://github.com/s5hayan/stash.git
   ```
4. Build and install it:
   ```bash
   cd stash && ./build.sh --install
   ```
   This builds Stash, puts it in your `Applications` folder (`~/Applications`), and opens it. There's no "can't check the app" warning, because you built it yourself.
5. Do steps 6 and 7 from Option 1.

To update later, run `cd stash && git pull && ./build.sh --install`.

## Shortcuts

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

Right-click the menu-bar icon (or click ⚙ in the panel) for starred items, accent color, Launch at Login, Clear History and Quit.

## Privacy

- Your history lives only in `~/Library/Application Support/Stash/` (`history.json` plus an `images/` folder), and only your user account can read it.
- Stash makes no network connections.
- It skips anything a password manager marks as secret (1Password, Bitwarden and others that use the standard [nspasteboard.org](http://nspasteboard.org) markers).
- Unstarred items are deleted after 30 days, with up to 5000 items and 300 images kept.

## For developers

```bash
./build.sh --install     # build, copy to ~/Applications, and launch
./build.sh               # build only, into build/Stash.app
scripts/package.sh       # make dist/Stash-<version>.dmg and .zip
```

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

## Releasing

1. Update `VERSION` (for example `1.1.0`) and commit.
2. Tag and push: `git tag v1.1.0 && git push origin v1.1.0`

GitHub Actions then builds Stash and attaches the DMG, ZIP and checksums to a new release.

You can also start a release by hand from **Actions → Release → Run workflow**. Pick the tag and which kind of GitHub Mac to build on. Untick **Publish** to only test the build; the files are then kept on the run's page instead of being added to a release. If a run sits in "Queued" and fails with *"not acquired by Runner"*, GitHub had no free Mac of that kind. Run it again and pick a different one.

If GitHub's Macs are all busy, you can also publish from your own Mac: `./build.sh && scripts/package.sh`, then `gh release create v1.1.0 dist/Stash-* --title "Stash v1.1.0" --generate-notes`.

To get rid of the "can't check the app" warning, the app needs an Apple Developer ID ($99/year). Build with `SIGN_IDENTITY="Developer ID Application: …"`, then package with `NOTARY_PROFILE=<profile>` to notarize.

## Uninstall

Quit Stash from its menu, then delete `/Applications/Stash.app` and `~/Library/Application Support/Stash`.

## License

[MIT](LICENSE)
