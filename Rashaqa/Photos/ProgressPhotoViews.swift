import SwiftUI
import UIKit

/// A progress photo, loaded in the background at the size it is shown.
/// Callers give it a frame and clip it (it fills by default).
struct ProgressPhotoImage: View {
    let file: String
    var maxPixel: Int = 400
    var fill = true
    /// Small tiles: a shorter placeholder.
    var compact = false
    /// False for the faint guide photo: nothing is shown while loading or when the file is missing.
    var placeholder = true

    @State private var image: UIImage? = nil
    @State private var missing = false

    var body: some View {
        ZStack {
            if let image = image {
                if fill {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Image(uiImage: image).resizable().scaledToFit()
                }
            } else if !placeholder {
                Color.clear
            } else if missing {
                ProgressPhotoMissing(compact: compact)
            } else {
                Theme.field
                ProgressView()
            }
        }
        .task(id: file + "@" + String(maxPixel)) {
            await load()
        }
    }

    private func load() async {
        if let hit = ProgressPhotoCache.shared.cached(file, maxPixel: maxPixel) {
            image = hit
            missing = false
            return
        }
        image = nil
        missing = false
        let loaded = await ProgressPhotoCache.shared.image(file, maxPixel: maxPixel)
        image = loaded
        missing = loaded == nil
    }
}

/// Shown when only the photo's details came over (e.g. restored from the cloud on another phone).
struct ProgressPhotoMissing: View {
    var compact = false

    var body: some View {
        ZStack {
            Theme.field
            VStack(spacing: 6) {
                Image(systemName: "iphone")
                    .font(compact ? .body : .title2)
                Text("الصورة محفوظة على جهاز آخر")
                    .font(compact ? .caption2 : .subheadline)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(.secondary)
            .padding(6)
        }
    }
}

/// An empty 3:4 slot for a pose with no photo.
struct ProgressPoseSlot: View {
    let pose: ProgressPose

    var body: some View {
        ZStack {
            Theme.field
            VStack(spacing: 4) {
                Image(systemName: "figure.stand")
                    .font(.title3)
                Text("لا توجد صورة")
                    .font(.caption2)
            }
            .foregroundStyle(.secondary)
        }
    }
}

/// A 3:4 photo tile with the pose under it.
struct ProgressPoseTile: View {
    let photo: ProgressPhoto?
    let pose: ProgressPose
    var maxPixel: Int = 360
    var showLabel = true
    var corner: CGFloat = 12

    var body: some View {
        VStack(spacing: 4) {
            Color.clear
                .aspectRatio(3.0 / 4.0, contentMode: .fit)
                .overlay {
                    if let photo = photo {
                        ProgressPhotoImage(file: photo.file, maxPixel: maxPixel, compact: true)
                    } else {
                        ProgressPoseSlot(pose: pose)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            if showLabel {
                Text(pose.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// "69.8 كغ", or nil.
func progressPhotoWeight(_ kg: Double?) -> String? {
    kg.map { Fmt.n($0, digits: 1) + " كغ" }
}
