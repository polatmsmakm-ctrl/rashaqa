import SwiftUI
import UIKit
import ImageIO

/// One progress photo. The picture is a JPEG file in `ProgressPhotoFiles.folder`; only this
/// description is kept in AppData (and so in the cloud backup, which never carries the picture).
struct ProgressPhoto: Codable, Identifiable, Hashable {
    var id = UUID()
    /// Fmt.dayKey of the day the photo belongs to.
    var day: String
    /// "front", "side" or "back".
    var pose: String
    /// The file name inside the ProgressPhotos folder.
    var file: String
    /// Her latest weight on that day, when she had one.
    var weight: Double? = nil

    var kind: ProgressPose { ProgressPose(rawValue: pose) ?? .front }
}

enum ProgressPose: String, CaseIterable, Identifiable {
    case front, side, back

    var id: String { rawValue }

    var title: String {
        switch self {
        case .front: return "أمام"
        case .side: return "جانب"
        case .back: return "خلف"
        }
    }

    var order: Int {
        switch self {
        case .front: return 0
        case .side: return 1
        case .back: return 2
        }
    }

    var tip: String {
        switch self {
        case .front:
            return gw("قفي مستقيمة في مواجهة الجوال، والذراعان مرتخيتان على جانبيكِ، والقدمان بعرض الكتفين.", "قف مستقيمًا في مواجهة الجوال، والذراعان مرتخيتان على جانبيك، والقدمان بعرض الكتفين.")
        case .side:
            return gw("استديري إلى جانبكِ، والذراعان إلى الأمام قليلًا لكي يظهر الخصر وشكل الأرداف.", "استدر إلى جانبك، والذراعان إلى الأمام قليلًا لكي يظهر الخصر وشكل الأرداف.")
        case .back:
            return gw("أديري ظهركِ للجوال بالوقفة نفسها، والشعر مرفوع لكي يظهر الظهر.", "أدر ظهرك للجوال بالوقفة نفسها، لكي يظهر الظهر.")
        }
    }
}

// MARK: - Files

/// The JPEG files of the progress photos. In demo mode (screenshots) nothing is written to disk:
/// new photos stay in memory and the sample ones are drawn by `ProgressPhotoDemo`.
enum ProgressPhotoFiles {
    static let demo = UserDefaults.standard.bool(forKey: "demo")

    /// Application Support/ProgressPhotos. The file backup copies every *.jpg in this folder,
    /// so keep this path and the .jpg extension.
    static let folder: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("ProgressPhotos", isDirectory: true)

    private static let lock = NSLock()
    private static var memory: [String: Data] = [:]

    /// Only the last path component is used, so a name from synced data cannot point elsewhere.
    static func url(_ file: String) -> URL {
        folder.appendingPathComponent((file as NSString).lastPathComponent, isDirectory: false)
    }

    /// `<dayKey>-<pose>-<short uuid>.jpg`
    static func newName(day: String, pose: String) -> String {
        let short = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8)).lowercased()
        return day + "-" + pose + "-" + short + ".jpg"
    }

    /// Saves a ready JPEG and returns its file name, or nil when it could not be written.
    static func save(_ jpeg: Data, day: String, pose: String, demo: Bool) -> String? {
        let name = newName(day: day, pose: pose)
        if demo {
            lock.lock()
            memory[name] = jpeg
            lock.unlock()
            return name
        }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try jpeg.write(to: url(name), options: .atomic)
            return name
        } catch {
            print("Progress photo save failed: \(error)")
            return nil
        }
    }

    static func delete(_ file: String, demo: Bool) {
        if demo {
            lock.lock()
            memory[file] = nil
            lock.unlock()
            return
        }
        guard !file.isEmpty, file.hasSuffix(".jpg") else { return }
        try? FileManager.default.removeItem(at: url(file))
    }

    static func memoryData(_ file: String) -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return memory[file]
    }
}

// MARK: - Images

/// Downsampled photos, decoded off the main thread with ImageIO and kept in an NSCache.
final class ProgressPhotoCache: @unchecked Sendable {
    static let shared = ProgressPhotoCache()

    private let cache = NSCache<NSString, UIImage>()
    private let queue = DispatchQueue(label: "rashaqa.progress-photos", qos: .userInitiated, attributes: .concurrent)

    init() {
        cache.countLimit = 90
        cache.totalCostLimit = 120 * 1024 * 1024
    }

    private func key(_ file: String, _ maxPixel: Int) -> NSString {
        NSString(string: file + "@" + String(maxPixel))
    }

    func cached(_ file: String, maxPixel: Int) -> UIImage? {
        cache.object(forKey: key(file, maxPixel))
    }

    /// The photo at most `maxPixel` pixels on its long side, or nil when the file is not on this phone.
    func image(_ file: String, maxPixel: Int) async -> UIImage? {
        if let hit = cached(file, maxPixel: maxPixel) { return hit }
        return await withCheckedContinuation { (cont: CheckedContinuation<UIImage?, Never>) in
            queue.async {
                let img = ProgressPhotoCache.decode(file, maxPixel: maxPixel)
                if let img = img {
                    let bytes = img.cgImage.map { $0.bytesPerRow * $0.height } ?? 0
                    self.cache.setObject(img, forKey: self.key(file, maxPixel), cost: bytes)
                }
                cont.resume(returning: img)
            }
        }
    }

    static func decode(_ file: String, maxPixel: Int) -> UIImage? {
        if ProgressPhotoFiles.demo {
            if let data = ProgressPhotoFiles.memoryData(file) { return downsample(data: data, maxPixel: maxPixel) }
            return ProgressPhotoDemo.image(file)
        }
        let url = ProgressPhotoFiles.url(file)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options) else { return nil }
        return thumbnail(source, maxPixel: maxPixel)
    }

    static func downsample(data: Data, maxPixel: Int) -> UIImage? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options) else { return nil }
        return thumbnail(source, maxPixel: maxPixel)
    }

    private static func thumbnail(_ source: CGImageSource, maxPixel: Int) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, maxPixel),
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// A photo just taken in the session: the JPEG to save and a smaller picture to show.
struct ProgressPhotoShot {
    let jpeg: Data
    let preview: UIImage

    /// Resizes to at most 1600 px (JPEG quality 0.8) off the main thread.
    static func make(_ image: UIImage) async -> ProgressPhotoShot? {
        await withCheckedContinuation { (cont: CheckedContinuation<ProgressPhotoShot?, Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                guard let data = AssistantImage.jpeg(image, maxSide: 1600, quality: 0.8),
                      let preview = ProgressPhotoCache.downsample(data: data, maxPixel: 900) else {
                    cont.resume(returning: nil)
                    return
                }
                cont.resume(returning: ProgressPhotoShot(jpeg: data, preview: preview))
            }
        }
    }
}

// MARK: - Dates

enum ProgressPhotoDates {
    /// "12 أكتوبر", with the year when it is not this year.
    static func short(_ day: String) -> String {
        guard let d = Fmt.date(day) else { return day }
        let year = Fmt.calendar.component(.year, from: d)
        let now = Fmt.calendar.component(.year, from: Date())
        return Fmt.shortDate(d) + (year == now ? "" : " " + String(year))
    }

    static func long(_ day: String) -> String {
        Fmt.date(day).map(Fmt.longDate) ?? day
    }

    /// Whole days from `a` to `b` (both day keys).
    static func between(_ a: String, _ b: String) -> Int? {
        guard let x = Fmt.date(a), let y = Fmt.date(b) else { return nil }
        return Fmt.calendar.dateComponents([.day], from: x, to: y).day
    }

    /// The weight written on `day`, or else the last one in the two weeks before it.
    static func weight(on day: String, in weights: [WeightEntry]) -> Double? {
        guard let w = weights.filter({ $0.day <= day }).max(by: { $0.day < $1.day }) else { return nil }
        if w.day == day { return w.kg }
        guard let gap = between(w.day, day), gap <= 14 else { return nil }
        return w.kg
    }

    /// "يوم واحد", "يومين", "5 أيام", "16 يوم"
    static func days(_ n: Int) -> String {
        switch n {
        case 1: return "يوم واحد"
        case 2: return "يومان"
        case 3...10: return Fmt.int(n) + " أيام"
        default: return Fmt.int(n) + " يومًا"
        }
    }
}

// MARK: - Store

extension Store {
    /// Days that have photos, newest first.
    var photoDays: [String] {
        Array(Set(d.photos.map { $0.day })).sorted(by: >)
    }

    /// The photos of one day, front, side, back.
    func photos(on day: String) -> [ProgressPhoto] {
        d.photos.filter { $0.day == day }.sorted { $0.kind.order < $1.kind.order }
    }

    func photo(_ pose: ProgressPose, on day: String) -> ProgressPhoto? {
        d.photos.last(where: { $0.day == day && $0.pose == pose.rawValue })
    }

    /// Days with a photo of this pose, oldest first.
    func poseDays(_ pose: ProgressPose) -> [String] {
        Array(Set(d.photos.filter { $0.pose == pose.rawValue }.map { $0.day })).sorted()
    }

    /// The newest photo of a pose, shown faintly as a guide for the next one.
    func lastPhoto(_ pose: ProgressPose) -> ProgressPhoto? {
        d.photos.filter { $0.pose == pose.rawValue }.max(by: { $0.day < $1.day })
    }

    /// Days since her last set of photos; nil when she has none.
    var daysSinceLastPhotos: Int? {
        guard let last = d.photos.map({ $0.day }).max() else { return nil }
        return ProgressPhotoDates.between(last, Fmt.dayKey(Date()))
    }

    /// Her weight for photos of `day`: the weight written that day, or else the last one
    /// in the two weeks before.
    func photoWeight(on day: String) -> Double? {
        ProgressPhotoDates.weight(on: day, in: d.weights)
    }

    /// Adds new photos. A photo of the same day and pose is replaced, and its file deleted.
    func addPhotos(_ new: [ProgressPhoto]) {
        guard !new.isEmpty else { return }
        var list = d.photos
        for p in new {
            for old in list where old.day == p.day && old.pose == p.pose && old.file != p.file {
                ProgressPhotoFiles.delete(old.file, demo: demo)
            }
            list.removeAll { $0.day == p.day && $0.pose == p.pose }
            list.append(p)
        }
        list.sort { ($0.day, $0.kind.order) < ($1.day, $1.kind.order) }
        d.photos = list
    }

    /// Deletes the photo and its file.
    func deletePhoto(_ p: ProgressPhoto) {
        ProgressPhotoFiles.delete(p.file, demo: demo)
        d.photos.removeAll { $0.id == p.id }
    }
}
