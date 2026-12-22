import AppKit
import CryptoKit
import ImageIO

enum ClipKind: String, Codable { case text, image }

struct ClipEntry: Codable, Identifiable, Equatable {
    let id: UUID
    var kind: ClipKind
    /// For text: the text. For images: a label like "Image 1200×800", used for search.
    var text: String
    var date: Date
    var sourceApp: String?
    var starred: Bool
    /// Image entries: file names inside the images folder, plus a content hash for de-duplication.
    var imageFile: String?
    var thumbFile: String?
    var imageHash: String?

    init(kind: ClipKind, text: String, sourceApp: String?) {
        id = UUID(); self.kind = kind; self.text = text; date = Date()
        self.sourceApp = sourceApp; starred = false
    }

    // Reads history files written by the first version, which had no kind/starred fields.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        kind = try c.decodeIfPresent(ClipKind.self, forKey: .kind) ?? .text
        text = try c.decode(String.self, forKey: .text)
        date = try c.decode(Date.self, forKey: .date)
        sourceApp = try c.decodeIfPresent(String.self, forKey: .sourceApp)
        starred = try c.decodeIfPresent(Bool.self, forKey: .starred) ?? false
        imageFile = try c.decodeIfPresent(String.self, forKey: .imageFile)
        thumbFile = try c.decodeIfPresent(String.self, forKey: .thumbFile)
        imageHash = try c.decodeIfPresent(String.self, forKey: .imageHash)
    }

    var isLink: Bool {
        guard kind == .text else { return false }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return (t.hasPrefix("http://") || t.hasPrefix("https://")) && !t.contains(where: \.isWhitespace)
    }
}

/// Local-only storage in ~/Library/Application Support/Stash:
/// history.json for the list, images/ for copied images and their small thumbnails.
/// Unstarred entries older than 30 days are deleted (with their image files).
final class ClipStore: ObservableObject {
    static let retentionDays = 30
    static let retention: TimeInterval = TimeInterval(retentionDays) * 24 * 60 * 60

    @Published private(set) var entries: [ClipEntry] = []

    let fileURL: URL
    let imagesDir: URL
    private let maxEntries = 5000
    private let maxImages = 300
    private let maxBytesPerText = 1_000_000
    private let thumbCache = NSCache<NSString, NSImage>()

    convenience init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = support.appendingPathComponent("Stash", isDirectory: true)
        // Carry over history from before the app was renamed to Stash.
        let legacy = support.appendingPathComponent("ClipboardHistory", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path), FileManager.default.fileExists(atPath: legacy.path) {
            try? FileManager.default.moveItem(at: legacy, to: dir)
        }
        self.init(directory: dir)
    }

    /// Loads (or creates) a stash in any folder. The app uses Application Support;
    /// the screenshot script uses a throwaway folder of sample items.
    init(directory dir: URL) {
        imagesDir = dir.appendingPathComponent("images", isDirectory: true)
        try? FileManager.default.createDirectory(at: imagesDir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("history.json")
        thumbCache.countLimit = 100
        load()
        prune()
        removeOrphanedImages()
    }

    var starredCount: Int { entries.lazy.filter(\.starred).count }

    // MARK: Adding

    func addText(_ text: String, source: String?) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              text.utf8.count <= maxBytesPerText else { return }
        if let i = entries.firstIndex(where: { $0.kind == .text && $0.text == text }) {
            bump(at: i); return
        }
        insert(ClipEntry(kind: .text, text: text, sourceApp: source))
    }

    /// `png` is already PNG-encoded. Writes the image and a small thumbnail to disk.
    func addImage(png: Data, pixelSize: CGSize, source: String?) {
        let hash = SHA256.hash(data: png).map { String(format: "%02x", $0) }.joined()
        if let i = entries.firstIndex(where: { $0.imageHash == hash }) { bump(at: i); return }

        var entry = ClipEntry(kind: .image, text: "Image \(Int(pixelSize.width))×\(Int(pixelSize.height))", sourceApp: source)
        let name = entry.id.uuidString
        let imageURL = imagesDir.appendingPathComponent(name + ".png")
        let thumbURL = imagesDir.appendingPathComponent(name + "-thumb.png")
        do { try png.write(to: imageURL, options: .atomic) } catch { return }
        if let thumb = Self.thumbnailPNG(png, maxPixels: 96) { try? thumb.write(to: thumbURL, options: .atomic) }
        for url in [imageURL, thumbURL] {
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        }
        entry.imageFile = imageURL.lastPathComponent
        entry.thumbFile = thumbURL.lastPathComponent
        entry.imageHash = hash
        insert(entry)
    }

    private func insert(_ entry: ClipEntry) {
        entries.insert(entry, at: 0)
        enforceLimits()
        save()
    }

    /// Moves an existing entry to the top and refreshes its date (restarting its 30 days).
    func bump(id: UUID) {
        if let i = entries.firstIndex(where: { $0.id == id }) { bump(at: i) }
    }

    private func bump(at i: Int) {
        var e = entries.remove(at: i)
        e.date = Date()
        entries.insert(e, at: 0)
        save()
    }

    // MARK: Editing

    func toggleStar(_ id: UUID) {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[i].starred.toggle()
        save()
    }

    func delete(_ id: UUID) {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return }
        deleteFiles(of: entries.remove(at: i))
        save()
    }

    /// Clears history but keeps starred items.
    func clearUnstarred() {
        let (keep, drop) = (entries.filter(\.starred), entries.filter { !$0.starred })
        drop.forEach(deleteFiles)
        entries = keep
        save()
    }

    func prune() {
        let cutoff = Date().addingTimeInterval(-Self.retention)
        let expired = entries.filter { !$0.starred && $0.date < cutoff }
        guard !expired.isEmpty else { return }
        let ids = Set(expired.map(\.id))
        expired.forEach(deleteFiles)
        entries.removeAll { ids.contains($0.id) }
        save()
    }

    private func enforceLimits() {
        // Oldest unstarred items go first; starred items are never removed automatically.
        func dropOldest(where match: (ClipEntry) -> Bool, over limit: Int) {
            var count = entries.filter(match).count
            var i = entries.count - 1
            while count > limit && i >= 0 {
                if match(entries[i]) && !entries[i].starred {
                    deleteFiles(of: entries.remove(at: i)); count -= 1
                }
                i -= 1
            }
        }
        dropOldest(where: { $0.kind == .image }, over: maxImages)
        dropOldest(where: { _ in true }, over: maxEntries)
    }

    // MARK: Images

    func imageURL(_ e: ClipEntry) -> URL? { e.imageFile.map { imagesDir.appendingPathComponent($0) } }

    func thumbnail(_ e: ClipEntry) -> NSImage? {
        guard let file = e.thumbFile else { return nil }
        if let img = thumbCache.object(forKey: file as NSString) { return img }
        guard let img = NSImage(contentsOf: imagesDir.appendingPathComponent(file)) else { return nil }
        thumbCache.setObject(img, forKey: file as NSString)
        return img
    }

    static func thumbnailPNG(_ data: Data, maxPixels: Int) -> Data? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: maxPixels,
                  kCGImageSourceCreateThumbnailWithTransform: true,
              ] as CFDictionary) else { return nil }
        return NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
    }

    private func deleteFiles(of e: ClipEntry) {
        for f in [e.imageFile, e.thumbFile].compactMap({ $0 }) {
            try? FileManager.default.removeItem(at: imagesDir.appendingPathComponent(f))
            thumbCache.removeObject(forKey: f as NSString)
        }
    }

    /// Deletes image files that no entry points to (e.g. after a crash mid-write).
    private func removeOrphanedImages() {
        let known = Set(entries.flatMap { [$0.imageFile, $0.thumbFile].compactMap { $0 } })
        let files = (try? FileManager.default.contentsOfDirectory(atPath: imagesDir.path)) ?? []
        for f in files where !known.contains(f) {
            try? FileManager.default.removeItem(at: imagesDir.appendingPathComponent(f))
        }
    }

    // MARK: Persistence

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        entries = (try? decoder.decode([ClipEntry].self, from: data)) ?? []
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(entries) else { return }
        try? data.write(to: fileURL, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }
}
