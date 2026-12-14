import UIKit

/// Drawn stand-in photos for the screenshots (`-demo YES`). They are made in memory when
/// shown and never written to her photo folder.
enum ProgressPhotoDemo {
    /// Three sets, six, three and one week ago, with the demo weights of those days.
    static func photos(weights: [WeightEntry]) -> [ProgressPhoto] {
        let weeksBack = [42, 21, 7]
        var out: [ProgressPhoto] = []
        for (i, back) in weeksBack.enumerated() {
            let day = Fmt.dayKey(Fmt.addDays(Date(), -back))
            let kg = ProgressPhotoDates.weight(on: day, in: weights)
            for pose in ProgressPose.allCases {
                let file = "demo-" + day + "-" + pose.rawValue + "-" + String(i) + ".jpg"
                out.append(ProgressPhoto(day: day, pose: pose.rawValue, file: file, weight: kg))
            }
        }
        return out
    }

    /// The picture for a name made by `photos(weights:)`: "demo-<day>-<pose>-<step>.jpg".
    static func image(_ file: String) -> UIImage? {
        guard file.hasPrefix("demo-"), file.hasSuffix(".jpg") else { return nil }
        let core = String(file.dropFirst(5).dropLast(4))
        guard core.count > 11 else { return nil }
        let day = String(core.prefix(10))
        let parts: [Substring] = core.dropFirst(11).split(separator: "-")
        guard let first = parts.first, let pose = ProgressPose(rawValue: String(first)) else { return nil }
        let step = parts.count > 1 ? (Int(String(parts[1])) ?? 0) : 0
        return render(day: day, pose: pose, progress: CGFloat(min(max(step, 0), 2)) / 2)
    }

    /// A soft silhouette on a gradient, labelled with the date. `progress` 0…1 narrows the
    /// waist and rounds the hips a little, so before/after looks like real progress.
    static func render(day: String, pose: ProgressPose, progress t: CGFloat) -> UIImage {
        let size = CGSize(width: 600, height: 800)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            let colors = [UIColor(hex: 0xF8E9EE).cgColor, UIColor(hex: 0xE8CDD7).cgColor] as CFArray
            let locations: [CGFloat] = [0, 1]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: locations) {
                cg.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: size.height), options: [])
            }
            UIColor(hex: 0xDDBCC8).setFill()
            cg.fill(CGRect(x: 0, y: 740, width: size.width, height: 60))

            let tone: UInt32 = pose == .back ? 0xA9566F : 0xC4657F
            UIColor(hex: tone).withAlphaComponent(0.88).setFill()
            figure(pose, t: t).fill()

            drawLabel(ProgressPhotoDates.long(day) + " · " + pose.title, width: size.width)
        }
    }

    private static func figure(_ pose: ProgressPose, t: CGFloat) -> UIBezierPath {
        let cx: CGFloat = 300
        let path: UIBezierPath
        let head: UIBezierPath
        if pose == .side {
            let glute: CGFloat = 10 + 18 * t
            let belly: CGFloat = 40 - 5 * t
            let front: [CGPoint] = [
                CGPoint(x: 18, y: 182), CGPoint(x: 30, y: 232), CGPoint(x: 62, y: 318), CGPoint(x: 46, y: 368),
                CGPoint(x: 36 - 4 * t, y: 430), CGPoint(x: belly, y: 482), CGPoint(x: 44, y: 540),
                CGPoint(x: 46, y: 610), CGPoint(x: 34, y: 670), CGPoint(x: 30, y: 728), CGPoint(x: 62, y: 772),
                CGPoint(x: -20, y: 778),
            ]
            let back: [CGPoint] = [
                CGPoint(x: -24, y: 748), CGPoint(x: -32, y: 700), CGPoint(x: -26, y: 660),
                CGPoint(x: -42, y: 612), CGPoint(x: -52 - glute * 0.5, y: 578), CGPoint(x: -62 - glute, y: 530),
                CGPoint(x: -36, y: 446), CGPoint(x: -44, y: 330), CGPoint(x: -42, y: 244), CGPoint(x: -18, y: 182),
            ]
            path = smooth((front + back).map { CGPoint(x: cx + $0.x, y: $0.y) })
            head = UIBezierPath(ovalIn: CGRect(x: cx - 40, y: 74, width: 88, height: 104))
        } else {
            let waist: CGFloat = 66 - 8 * t
            let hips: CGFloat = 104 + 12 * t
            let right: [CGPoint] = [
                CGPoint(x: 24, y: 178), CGPoint(x: 26, y: 205), CGPoint(x: 92, y: 232), CGPoint(x: 84, y: 300),
                CGPoint(x: 86, y: 340), CGPoint(x: waist, y: 430), CGPoint(x: hips, y: 530),
                CGPoint(x: hips - 8, y: 600), CGPoint(x: 58, y: 660), CGPoint(x: 55, y: 720),
                CGPoint(x: 36, y: 772), CGPoint(x: 14, y: 776), CGPoint(x: 12, y: 740), CGPoint(x: 16, y: 660),
                CGPoint(x: 10, y: 600),
            ]
            let left: [CGPoint] = right.reversed().map { CGPoint(x: -$0.x, y: $0.y) }
            let outline: [CGPoint] = right + [CGPoint(x: 0, y: 588)] + left
            path = smooth(outline.map { CGPoint(x: cx + $0.x, y: $0.y) })
            head = UIBezierPath(ovalIn: CGRect(x: cx - 44, y: 74, width: 88, height: 104))
            if pose == .back {
                head.append(UIBezierPath(ovalIn: CGRect(x: cx - 24, y: 52, width: 48, height: 44)))
            }
        }
        path.append(head)
        return path
    }

    /// A closed Catmull-Rom curve through the points.
    private static func smooth(_ pts: [CGPoint]) -> UIBezierPath {
        let path = UIBezierPath()
        let n = pts.count
        guard n > 2 else { return path }
        path.move(to: pts[0])
        for i in 0..<n {
            let p0 = pts[(i - 1 + n) % n]
            let p1 = pts[i]
            let p2 = pts[(i + 1) % n]
            let p3 = pts[(i + 2) % n]
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            path.addCurve(to: p2, controlPoint1: c1, controlPoint2: c2)
        }
        path.close()
        return path
    }

    private static func drawLabel(_ text: String, width: CGFloat) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 28, weight: .semibold),
            .foregroundColor: UIColor.white,
            .paragraphStyle: style,
        ]
        let band = CGRect(x: 70, y: 14, width: width - 140, height: 50)
        UIColor.black.withAlphaComponent(0.28).setFill()
        UIBezierPath(roundedRect: band, cornerRadius: 25).fill()
        let string = NSString(string: text)
        let height = string.size(withAttributes: attrs).height
        string.draw(in: CGRect(x: band.minX, y: band.midY - height / 2, width: band.width, height: height),
                    withAttributes: attrs)
    }
}
