import SwiftUI
import UniformTypeIdentifiers

/// «وضع المدرّبة»: the progress files of the people she coaches, imported from Files or the share
/// sheet. Kept in their own file (Application Support/coach-trainees.json), apart from her own data
/// and her backups. In demo mode two made-up trainees, never saved.
final class CoachStore: ObservableObject {
    static let shared = CoachStore()
    static let modeKey = "coach.mode"

    @Published private(set) var trainees: [CoachShare] = []
    /// The trainee just opened from a file (share sheet or Files), to show at once.
    @Published var opened: CoachShare? = nil
    @Published var problem: String? = nil

    private var demo = false
    private var loaded = false

    static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("coach-trainees.json")
    }

    /// The share file type; plain JSON is accepted too.
    static var shareType: UTType { UTType(filenameExtension: CoachShare.fileExtension) ?? UTType.json }
    static var importTypes: [UTType] {
        var types: [UTType] = [UTType.json, UTType.data]
        if let t = UTType(filenameExtension: CoachShare.fileExtension) { types.insert(t, at: 0) }
        return types
    }

    func load(demo: Bool) {
        guard !loaded else { return }
        loaded = true
        self.demo = demo
        if demo {
            trainees = CoachDemo.trainees()
            return
        }
        guard let data = try? Data(contentsOf: CoachStore.fileURL),
              let list = try? JSONDecoder().decode([CoachShare].self, from: data) else { return }
        trainees = list
    }

    private func save() {
        guard !demo else { return }
        do {
            let data = try JSONEncoder().encode(trainees)
            try data.write(to: CoachStore.fileURL, options: .atomic)
        } catch {
            print("Coach save failed: \(error)")
        }
    }

    /// Reads a share file; a newer copy replaces the trainee's older one.
    @discardableResult
    func importFile(_ url: URL) -> CoachShare? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let share = try JSONDecoder().decode(CoachShare.self, from: data)
            add(share)
            return share
        } catch {
            problem = CoachShareError.text(error)
            return nil
        }
    }

    func add(_ share: CoachShare) {
        var list = trainees.filter { $0.id != share.id }
        list.append(share)
        list.sort { $0.displayName < $1.displayName }
        trainees = list
        save()
    }

    func remove(_ id: String) {
        trainees.removeAll { $0.id == id }
        save()
    }

    /// A file opened with the app (share sheet «فتح في رشاقة» or Files).
    func open(_ url: URL) {
        guard url.pathExtension.lowercased() == CoachShare.fileExtension else { return }
        load(demo: false)
        if let s = importFile(url) { opened = s }
    }
}

// MARK: - Exporting her own progress

enum CoachExport {
    /// The share file, written to the temporary folder with a readable name.
    static func writeJSON(_ share: CoachShare) throws -> URL {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(share)
        let url = folder().appendingPathComponent(fileName(share) + "." + CoachShare.fileExtension)
        try data.write(to: url, options: .atomic)
        return url
    }

    /// A one-page PDF summary, for a coach without the app.
    @MainActor
    static func writePDF(_ share: CoachShare) throws -> URL {
        let url = folder().appendingPathComponent(fileName(share) + ".pdf")
        let page = CoachPDFPage(share: share)
            .frame(width: 595, height: 842)
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: page)
        var failed = false
        renderer.render { size, draw in
            var box = CGRect(origin: .zero, size: size)
            guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else {
                failed = true
                return
            }
            ctx.beginPDFPage(nil)
            draw(ctx)
            ctx.endPDFPage()
            ctx.closePDF()
        }
        if failed { throw CoachShareError.unreadable }
        return url
    }

    static func fileName(_ share: CoachShare) -> String {
        let name = share.name.trimmingCharacters(in: .whitespaces)
        let safe = name.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined()
        let day = Fmt.dayKey(Date())
        return (safe.isEmpty ? "رشاقة" : "رشاقة - " + safe) + " - " + day
    }

    private static func folder() -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("CoachShare", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}
