import SwiftUI
import AppKit

final class PanelModel: ObservableObject {
    enum Filter { case all, starred }
    @Published var query = ""
    @Published var selection = 0
    @Published var filter: Filter = .all
    @Published var focusToken = UUID()
    /// Shortcut hints only appear while ⌘ is held down.
    @Published var showHints = false
    @Published var accent = AccentChoice.current

    /// Starred items first, then the rest, newest first, filtered by the search text.
    func results(from entries: [ClipEntry]) -> [ClipEntry] {
        let q = query.trimmingCharacters(in: .whitespaces)
        let matching = q.isEmpty ? entries : entries.filter { $0.text.localizedCaseInsensitiveContains(q) }
        let starred = matching.filter(\.starred)
        return filter == .starred ? starred : starred + matching.filter { !$0.starred }
    }

    // Keeps only the image being previewed in memory.
    private var previewCache: (id: UUID, image: NSImage)?
    func previewImage(_ e: ClipEntry, store: ClipStore) -> NSImage? {
        if let c = previewCache, c.id == e.id { return c.image }
        guard let url = store.imageURL(e), let img = NSImage(contentsOf: url) else { return nil }
        previewCache = (e.id, img)
        return img
    }
    func dropPreview() { previewCache = nil }
}

/// Section an entry falls under in the list.
func sectionTitle(for e: ClipEntry) -> String {
    if e.starred { return "Starred" }
    let cal = Calendar.current
    if cal.isDateInToday(e.date) { return "Today" }
    if cal.isDateInYesterday(e.date) { return "Yesterday" }
    if let d = cal.dateComponents([.day], from: e.date, to: Date()).day, d < 7 { return "This week" }
    return "Earlier"
}

func daysLeft(_ e: ClipEntry) -> Int {
    let deleteAt = e.date.addingTimeInterval(ClipStore.retention)
    return max(0, Int(ceil(deleteAt.timeIntervalSinceNow / 86_400)))
}

struct HistoryView: View {
    @ObservedObject var store: ClipStore
    @ObservedObject var model: PanelModel
    var onPaste: (ClipEntry) -> Void
    var onSettings: () -> Void
    @FocusState private var searchFocused: Bool

    var body: some View {
        let results = model.results(from: store.entries)
        let selected = results.indices.contains(model.selection) ? results[model.selection] : nil

        VStack(spacing: 0) {
            header
            Rectangle().fill(Theme.border).frame(height: 1)

            if results.isEmpty {
                emptyState.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 0) {
                    list(results).frame(width: 290).background(Theme.sidebar)
                    Rectangle().fill(Theme.border).frame(width: 1)
                    if let selected { preview(selected) }
                }
            }

            Rectangle().fill(Theme.border).frame(height: 1)
            footer(count: results.count)
        }
        .frame(width: 680, height: 460)
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        .tint(model.accent.color)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.border))
        .onChange(of: model.query) { _, _ in model.selection = 0 }
        .onChange(of: model.filter) { _, _ in model.selection = 0 }
        .onChange(of: model.focusToken) { _, _ in searchFocused = true }
        .onAppear { searchFocused = true }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.secondary)
            TextField("", text: $model.query,
                      prompt: Text(model.filter == .starred ? "Search starred" : "Search your stash")
                        .foregroundStyle(Theme.faint))
                .textFieldStyle(.plain)
                .font(Theme.font(17))
                .focused($searchFocused)
            filterPicker
            Button(action: onSettings) {
                Image(systemName: "gearshape").foregroundStyle(Theme.secondary)
            }
            .buttonStyle(.plain)
            .help("Settings")
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
    }

    private var filterPicker: some View {
        HStack(spacing: 2) {
            filterButton("All", .all)
            filterButton("Starred", .starred, symbol: "star.fill")
        }
        .padding(2)
        .background(Capsule().fill(Theme.sidebar))
        .overlay(Capsule().strokeBorder(Theme.border))
    }

    private func filterButton(_ title: String, _ f: PanelModel.Filter, symbol: String? = nil) -> some View {
        let on = model.filter == f
        return HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.system(size: 9)).foregroundStyle(on ? Theme.star : Theme.faint) }
            Text(title)
        }
        .font(Theme.font(12, .medium))
        .foregroundStyle(on ? Theme.text : Theme.secondary)
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(Capsule().fill(on ? Theme.background : .clear))
        .contentShape(Capsule())
        .onTapGesture { model.filter = f }
    }

    @ViewBuilder private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: model.filter == .starred ? "star" : "tray")
                .font(.system(size: 30)).foregroundStyle(Theme.faint)
            if model.filter == .starred && model.query.isEmpty {
                Text("Nothing starred yet").font(Theme.font(14, .medium))
                Text("Press ⌘S on an item to keep it here for good.")
                    .font(Theme.font(12)).foregroundStyle(Theme.secondary)
            } else {
                Text(store.entries.isEmpty ? "Copy something to start your stash" : "No matches")
                    .font(Theme.font(14, .medium)).foregroundStyle(Theme.secondary)
            }
        }
    }

    // MARK: List

    private func list(_ results: [ClipEntry]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(Array(results.enumerated()), id: \.element.id) { index, entry in
                        let title = sectionTitle(for: entry)
                        if index == 0 || sectionTitle(for: results[index - 1]) != title {
                            sectionHeader(title, first: index == 0)
                        }
                        Row(entry: entry,
                            thumbnail: entry.kind == .image ? store.thumbnail(entry) : nil,
                            isSelected: index == model.selection,
                            shortcut: model.showHints && index < 9 ? index + 1 : nil,
                            accent: model.accent.color)
                            .id(entry.id)
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) { onPaste(entry) }
                            .onTapGesture { model.selection = index }
                    }
                }
                .padding(.horizontal, 6).padding(.bottom, 8)
            }
            .onChange(of: model.selection) { _, newValue in
                guard results.indices.contains(newValue) else { return }
                proxy.scrollTo(results[newValue].id)
            }
        }
    }

    private func sectionHeader(_ title: String, first: Bool) -> some View {
        HStack(spacing: 4) {
            if title == "Starred" { Image(systemName: "star.fill").font(.system(size: 8)).foregroundStyle(Theme.star) }
            Text(title)
        }
        .font(Theme.font(11, .semibold))
        .foregroundStyle(Theme.secondary)
        .padding(.horizontal, 10).padding(.top, first ? 10 : 14).padding(.bottom, 4)
    }

    // MARK: Preview

    private func preview(_ entry: ClipEntry) -> some View {
        let tag = ClipTag(entry)
        return VStack(alignment: .leading, spacing: 0) {
            Group {
                if entry.kind == .image {
                    if let img = model.previewImage(entry, store: store) {
                        Image(nsImage: img).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .frame(maxWidth: .infinity, maxHeight: .infinity).padding(16)
                    } else {
                        Text("Image file missing").foregroundStyle(Theme.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else if tag == .color {
                    colorSwatch(entry.text)
                } else {
                    ScrollView {
                        Text(entry.text)
                            .font(tag == .code ? .system(size: 12.5, design: .monospaced) : Theme.font(13.5))
                            .lineSpacing(3)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                            .padding(16)
                    }
                }
            }
            Rectangle().fill(Theme.border).frame(height: 1)
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    TagChip(tag: tag)
                    Spacer()
                    if entry.starred {
                        Label("Kept for good", systemImage: "star.fill")
                            .font(Theme.font(11.5, .medium)).foregroundStyle(Theme.star)
                    } else {
                        let d = daysLeft(entry)
                        Text(d <= 1 ? "Deletes today" : "Deletes in \(d) days")
                            .font(Theme.font(11.5, .medium))
                            .foregroundStyle(d <= 3 ? Theme.urgent : Theme.secondary)
                    }
                }
                info("From", entry.sourceApp ?? "Unknown")
                info("Copied", entry.date.formatted(date: .abbreviated, time: .shortened))
                if entry.kind == .image {
                    info("Size", entry.text.replacingOccurrences(of: "Image ", with: ""))
                } else {
                    info("Length", "\(entry.text.count) characters")
                }
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity)
    }

    private func colorSwatch(_ text: String) -> some View {
        let hexString = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        let value = UInt32(hexString, radix: 16) ?? 0
        return VStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: Theme.hex(value)))
                .frame(width: 120, height: 120)
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.border))
            Text("#" + hexString.uppercased()).font(.system(size: 14, design: .monospaced))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func info(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(Theme.secondary)
            Spacer()
            Text(value)
        }
        .font(Theme.font(12))
    }

    // MARK: Footer

    @ViewBuilder private func footer(count: Int) -> some View {
        HStack(spacing: 12) {
            if model.showHints {
                hint("↵", "Paste"); hint("⌘↵", "Copy"); hint("⌘1–9", "Quick paste")
                hint("⌘S", "Star"); hint("⌘O", "Open link"); hint("⇥", "Starred"); hint("⌘⌫", "Delete")
                Spacer()
            } else {
                Text("\(count) item\(count == 1 ? "" : "s")")
                Spacer()
                Text("Hold ⌘ for shortcuts")
            }
        }
        .font(Theme.font(11))
        .foregroundStyle(Theme.secondary)
        .padding(.horizontal, 14).frame(height: 30)
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(key).font(Theme.font(10.5, .semibold))
                .padding(.horizontal, 5).padding(.vertical, 1)
                .background(RoundedRectangle(cornerRadius: 4).fill(Theme.sidebar))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.border))
            Text(label)
        }
    }
}

struct TagChip: View {
    let tag: ClipTag
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: tag.symbol).font(.system(size: 9, weight: .semibold))
            Text(tag.label)
        }
        .font(Theme.font(11, .semibold))
        .foregroundStyle(tag.tint)
        .padding(.horizontal, 7).padding(.vertical, 2)
        .background(Capsule().fill(tag.tint.opacity(0.13)))
    }
}

/// Fills with how much of the item's 30 days is left; starred items show a full gold ring.
struct CountdownRing: View {
    let entry: ClipEntry
    let accent: Color

    var body: some View {
        let left = daysLeft(entry)
        let fraction = entry.starred ? 1 : Double(left) / Double(ClipStore.retentionDays)
        let color = entry.starred ? Theme.star : (left <= 3 ? Theme.urgent : accent)
        ZStack {
            Circle().stroke(Theme.border, lineWidth: 2)
            Circle().trim(from: 0, to: fraction)
                .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if entry.starred {
                Image(systemName: "star.fill").font(.system(size: 6)).foregroundStyle(Theme.star)
            }
        }
        .frame(width: 13, height: 13)
        .help(entry.starred ? "Starred: never deleted" : "Deletes in \(left) day\(left == 1 ? "" : "s")")
    }
}

private struct Row: View {
    let entry: ClipEntry
    let thumbnail: NSImage?
    let isSelected: Bool
    let shortcut: Int?
    let accent: Color

    var body: some View {
        let tag = ClipTag(entry)
        HStack(spacing: 9) {
            if let thumbnail {
                Image(nsImage: thumbnail).resizable().aspectRatio(contentMode: .fill)
                    .frame(width: 24, height: 24).clipShape(RoundedRectangle(cornerRadius: 6))
            } else {
                Image(systemName: tag.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tag.tint)
                    .frame(width: 24, height: 24)
                    .background(RoundedRectangle(cornerRadius: 6).fill(tag.tint.opacity(0.13)))
            }
            Text(title).font(Theme.font(13)).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 4)
            if let shortcut {
                Text("⌘\(shortcut)").font(Theme.font(10.5, .medium)).foregroundStyle(Theme.secondary)
            } else {
                CountdownRing(entry: entry, accent: accent)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(isSelected ? accent.opacity(0.22) : Color.clear))
    }

    private var title: String {
        entry.text.trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: .newlines).first ?? ""
    }
}
