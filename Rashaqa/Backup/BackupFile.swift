import Foundation
import UIKit

/// A backup of everything as one JSON file she keeps herself (Files, WhatsApp, AirDrop):
/// `{"app":"rashaqa","version":1,"exported":"<ISO 8601>","data":<AppData>,"photos":{"<name>.jpg":"<base64>"}}`.
/// `data` is AppData exactly as the app saves it. A bare AppData file (no wrapper) also opens.
enum BackupFile {
    static let lastExportKey = "backup.lastExport"
    static let includePhotosKey = "backup.includePhotos"
    static let version = 1

    // MARK: places

    /// Progress photos are JPEG files in this folder (their details are in AppData).
    static var photosFolder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return base.appendingPathComponent("ProgressPhotos", isDirectory: true)
    }

    /// Every *.jpg in the photos folder (created if missing), by name.
    static func photoFiles() -> [URL] {
        let fm = FileManager.default
        let dir = photosFolder
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let items = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey],
                                                 options: [.skipsHiddenFiles])) ?? []
        return items
            .filter { isPhotoName($0.lastPathComponent) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    static func fileName(_ date: Date = Date()) -> String {
        "رشاقة-نسخة-" + Fmt.dayKey(date) + ".json"
    }

    // MARK: last export

    static var lastExport: Date? {
        UserDefaults.standard.object(forKey: lastExportKey) as? Date
    }

    static func markExported(_ date: Date = Date()) {
        UserDefaults.standard.set(date, forKey: lastExportKey)
    }

    /// Whole days from `date` to `now`.
    static func daysSince(_ date: Date, now: Date = Date()) -> Int {
        let a = Fmt.calendar.startOfDay(for: date)
        let b = Fmt.calendar.startOfDay(for: now)
        return max(0, Fmt.calendar.dateComponents([.day], from: a, to: b).day ?? 0)
    }

    /// True when she never saved a file, or the last one is over 30 days old.
    static func isOverdue(now: Date = Date()) -> Bool {
        guard let last = lastExport else { return true }
        return daysSince(last, now: now) > 30
    }

    static func agoText(_ days: Int) -> String {
        switch days {
        case 0: return "اليوم"
        case 1: return "أمس"
        case 2: return "قبل يومين"
        case 3...10: return "قبل " + Fmt.int(days) + " أيام"
        default: return "قبل " + Fmt.int(days) + " يومًا"
        }
    }

    static func sizeText(_ bytes: Int64) -> String {
        let kb = Double(bytes) / 1024
        if kb < 1000 { return Fmt.n(max(kb, 1)) + " كيلوبايت" }
        let mb = kb / 1024
        return Fmt.n(mb, digits: mb < 10 ? 1 : 0) + " ميغابايت"
    }

    static func dateText(_ d: Date) -> String {
        Fmt.longDate(d) + " " + Fmt.int(Fmt.calendar.component(.year, from: d))
    }

    // MARK: size estimate

    static func stats(for data: AppData) -> BackupStats {
        var s = BackupStats()
        s.dataBytes = Int64((try? JSONEncoder().encode(data))?.count ?? 0)
        for f in photoFiles() {
            let size = (try? f.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            s.photoCount += 1
            s.photoBytes += Int64(size)
        }
        return s
    }

    // MARK: export

    /// Writes the backup file to the temporary folder and returns where it is.
    /// The file is written piece by piece so many photos don't all sit in memory at once.
    static func writeExport(_ data: AppData, includePhotos: Bool, now: Date = Date()) throws -> URL {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory
        // Older exports in the temporary folder are not needed any more.
        if let old = try? fm.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil) {
            for u in old where u.lastPathComponent.hasPrefix("رشاقة-نسخة-") {
                try? fm.removeItem(at: u)
            }
        }
        let url = tmp.appendingPathComponent(fileName(now))
        let appJSON: Data
        do {
            appJSON = try JSONEncoder().encode(data)
        } catch {
            throw BackupError.write
        }
        guard fm.createFile(atPath: url.path, contents: nil) else { throw BackupError.write }
        do {
            let h = try FileHandle(forWritingTo: url)
            defer { try? h.close() }
            let stamp = ISO8601DateFormatter().string(from: now)
            let head = "{\"app\":\"rashaqa\",\"version\":\(version),\"exported\":\(jsonString(stamp)),\"data\":"
            try h.write(contentsOf: Data(head.utf8))
            try h.write(contentsOf: appJSON)
            try h.write(contentsOf: Data(",\"photos\":{".utf8))
            if includePhotos {
                var first = true
                for file in photoFiles() {
                    guard let bytes = try? Data(contentsOf: file), !bytes.isEmpty else { continue }
                    let comma = first ? "" : ","
                    let key = "\(comma)\(jsonString(file.lastPathComponent)):\""
                    try h.write(contentsOf: Data(key.utf8))
                    try h.write(contentsOf: bytes.base64EncodedData())
                    try h.write(contentsOf: Data("\"".utf8))
                    first = false
                }
            }
            try h.write(contentsOf: Data("}}".utf8))
        } catch {
            try? fm.removeItem(at: url)
            throw BackupError.write
        }
        return url
    }

    static func jsonString(_ s: String) -> String {
        var out = "\""
        for u in s.unicodeScalars {
            switch u {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if u.value < 0x20 {
                    out += String(format: "\\u%04x", u.value)
                } else {
                    out.unicodeScalars.append(u)
                }
            }
        }
        return out + "\""
    }

    // MARK: import

    /// Reads a picked file (security-scoped, possibly still in iCloud Drive) and checks it.
    static func read(_ url: URL) throws -> BackupPreview {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        var raw: Data? = nil
        var coordinatorError: NSError? = nil
        NSFileCoordinator().coordinate(readingItemAt: url, options: [.withoutChanges], error: &coordinatorError) { u in
            raw = try? Data(contentsOf: u)
        }
        if raw == nil { raw = try? Data(contentsOf: url) }
        guard let bytes = raw, !bytes.isEmpty else { throw BackupError.unreadable }
        return try parse(bytes)
    }

    static func parse(_ raw: Data) throws -> BackupPreview {
        let decoder = JSONDecoder()
        let head: BackupHead
        do {
            head = try decoder.decode(BackupHead.self, from: raw)
        } catch {
            throw BackupError.notRashaqa
        }
        if let app = head.app {
            guard app == "rashaqa" else { throw BackupError.notRashaqa }
            guard let data = head.data else { throw BackupError.damaged }
            guard hasContent(data) else { throw BackupError.empty }
            let photos = (head.photos ?? [:]).filter { isPhotoName($0.key) }
            return BackupPreview(data: data, photos: photos, exported: head.exported.flatMap { BackupFile.isoDate($0) },
                                 wrapped: true, version: head.version ?? version)
        }
        // A bare AppData file, like the app's own saved file.
        guard let data = try? decoder.decode(AppData.self, from: raw) else { throw BackupError.notRashaqa }
        guard hasContent(data) else { throw BackupError.notRashaqa }
        return BackupPreview(data: data, photos: [:], exported: nil, wrapped: false, version: 0)
    }

    static func isoDate(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: s)
    }

    /// AppData decodes from any JSON object, so a real backup must hold some of her data.
    static func hasContent(_ d: AppData) -> Bool {
        d.profile != nil || !d.log.isEmpty || !d.weights.isEmpty || !d.sessions.isEmpty
            || !d.measurements.isEmpty || !d.setLogs.isEmpty || !d.water.isEmpty || !d.customFoods.isEmpty
    }

    /// A plain file name ending in .jpg or .jpeg: no folders, nothing hidden.
    static func isPhotoName(_ name: String) -> Bool {
        let base = (name as NSString).lastPathComponent
        guard base == name, !base.isEmpty, !base.hasPrefix("."), base.count <= 200,
              !base.contains("/"), !base.contains("\\") else { return false }
        let ext = (base as NSString).pathExtension.lowercased()
        return ext == "jpg" || ext == "jpeg"
    }

    // MARK: restore

    /// The same fixes the store makes when it opens saved data: missing workouts and plan come back.
    static func prepared(_ input: AppData) -> AppData {
        var data = input
        if data.workouts.isEmpty {
            data.workouts = Defaults.workouts.workouts
            data.schedule = Defaults.workouts.schedule
        }
        for w in Defaults.workouts.workouts where !data.workouts.contains(where: { $0.id == w.id }) {
            data.workouts.append(w)
        }
        let wanted = Store.planKind(for: data.profile?.goal)
        if data.plan.isEmpty || (data.planKind == nil && wanted == "gain") {
            data.plan = Store.defaultPlan(wanted, for: data.profile)
        }
        if data.planKind == nil { data.planKind = wanted }
        return data
    }

    /// Writes the photos of a backup into the photos folder. Photos already on the
    /// phone stay; one with the same name is replaced. Returns how many were written.
    static func writePhotos(_ photos: [String: String]) -> Int {
        guard !photos.isEmpty else { return 0 }
        let fm = FileManager.default
        let dir = photosFolder
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        var count = 0
        for (name, text) in photos {
            guard isPhotoName(name),
                  let bytes = Data(base64Encoded: text, options: .ignoreUnknownCharacters),
                  !bytes.isEmpty else { continue }
            do {
                try bytes.write(to: dir.appendingPathComponent(name), options: .atomic)
                count += 1
            } catch {
                continue
            }
        }
        return count
    }

    /// Keeps what is on the phone right before a restore, next to the app's own file.
    static func keepCopyBeforeRestore(_ data: AppData) {
        guard let bytes = try? JSONEncoder().encode(data) else { return }
        let url = Store.fileURL.deletingLastPathComponent().appendingPathComponent("rashaqa-before-restore.json")
        try? bytes.write(to: url, options: .atomic)
    }
}

struct BackupStats {
    var photoCount = 0
    var photoBytes: Int64 = 0
    var dataBytes: Int64 = 0

    /// Base64 makes photos about a third bigger.
    func estimate(includePhotos: Bool) -> Int64 {
        dataBytes + (includePhotos ? photoBytes * 4 / 3 + Int64(photoCount * 40) : 0) + 200
    }
}

/// A checked backup file, waiting for her to confirm the restore.
struct BackupPreview: Identifiable {
    let id = UUID()
    var data: AppData
    /// file name → base64 JPEG
    var photos: [String: String]
    var exported: Date?
    var wrapped: Bool
    var version: Int

    var foodDays: Int { Set(data.log.map { $0.day }).count }

    /// The newest day anything was written down in this backup.
    var lastDay: String? {
        let days = data.log.map { $0.day } + data.weights.map { $0.day } + data.sessions.map { $0.day }
            + data.measurements.map { $0.day }
        return days.max()
    }
}

enum BackupError: Error {
    case unreadable, notRashaqa, damaged, empty, write

    var message: String {
        switch self {
        case .unreadable: return gw("تعذّر فتح الملف. تأكدي أنه محفوظ على الجهاز أو في تطبيق الملفات وحاولي مرة أخرى.", "تعذّر فتح الملف. تأكد أنه محفوظ على الجهاز أو في تطبيق الملفات وحاول مرة أخرى.")
        case .notRashaqa: return gw("هذا الملف ليس نسخة من رشاقة. اختاري الملف الذي يبدأ اسمه بـ «رشاقة-نسخة».", "هذا الملف ليس نسخة من رشاقة. اختر الملف الذي يبدأ اسمه بـ «رشاقة-نسخة».")
        case .damaged: return "النسخة ناقصة أو تالفة، وتعذّرت قراءة البيانات التي فيها."
        case .empty: return "النسخة فارغة، ولا توجد فيها بيانات لاسترجاعها."
        case .write: return gw("تعذّر إنشاء الملف. تأكدي من وجود مساحة كافية في الجهاز وحاولي مرة أخرى.", "تعذّر إنشاء الملف. تأكد من وجود مساحة كافية في الجهاز وحاول مرة أخرى.")
        }
    }

    static func text(_ error: Error) -> String {
        (error as? BackupError)?.message ?? BackupError.unreadable.message
    }
}

/// The top of a backup file. Every field is optional so anything readable gets a clear answer.
private struct BackupHead: Decodable {
    var app: String?
    var version: Int?
    var exported: String?
    var data: AppData?
    var photos: [String: String]?

    enum CodingKeys: String, CodingKey {
        case app, version, exported, data, photos
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        app = try? c.decodeIfPresent(String.self, forKey: .app)
        version = try? c.decodeIfPresent(Int.self, forKey: .version)
        exported = try? c.decodeIfPresent(String.self, forKey: .exported)
        data = try? c.decodeIfPresent(AppData.self, forKey: .data)
        photos = try? c.decodeIfPresent([String: String].self, forKey: .photos)
    }
}

/// The system share sheet, shown over whatever is on screen (also from inside a sheet).
enum BackupShare {
    @MainActor
    static func present(_ items: [Any], completion: ((Bool) -> Void)? = nil) {
        guard let top = topController() else {
            completion?(false)
            return
        }
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        // "Save Image" needs a photo-library usage text in Info.plist; without it, leave it out.
        if Bundle.main.object(forInfoDictionaryKey: "NSPhotoLibraryAddUsageDescription") == nil {
            vc.excludedActivityTypes = [.saveToCameraRoll]
        }
        vc.completionWithItemsHandler = { _, completed, _, _ in
            completion?(completed)
        }
        if let pop = vc.popoverPresentationController {
            pop.sourceView = top.view
            pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 60, width: 1, height: 1)
        }
        top.present(vc, animated: true)
    }

    @MainActor
    static func topController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap { $0.windows }
        let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first
        guard var top = window?.rootViewController else { return nil }
        while let next = top.presentedViewController, !next.isBeingDismissed {
            top = next
        }
        return top
    }
}
