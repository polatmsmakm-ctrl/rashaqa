import SwiftUI
import UIKit

/// Every progress photo, newest day first, with a filter by pose.
struct ProgressPhotoGallery: View {
    @EnvironmentObject var store: Store
    @State private var filter: ProgressPose? = nil
    @State private var viewing: ProgressPhoto? = nil
    @State private var deleting: ProgressPhoto? = nil

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                filterBar
                if store.d.photos.isEmpty {
                    Text(gw("لا توجد صور بعد. من «صور جديدة» صوّري أول مجموعة.", "لا توجد صور بعد. من «صور جديدة» صوّر أول مجموعة."))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .card()
                } else if let pose = filter {
                    ProgressPoseGrid(pose: pose, onOpen: { viewing = $0 }, onDelete: { deleting = $0 })
                } else {
                    ForEach(store.photoDays, id: \.self) { day in
                        ProgressDayCard(day: day, onOpen: { viewing = $0 }, onDelete: { deleting = $0 })
                    }
                }
            }
            .padding(16)
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle("كل الصور")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $viewing) { photo in
            ProgressPhotoViewer(photo: photo)
        }
        .confirmationDialog("حذف الصورة؟", isPresented: deletingShown, titleVisibility: .visible, presenting: deleting) { photo in
            Button("حذف", role: .destructive) { store.deletePhoto(photo) }
        } message: { _ in
            Text(gw("ستُحذف الصورة من جهازكِ ولا يمكن استرجاعها.", "ستُحذف الصورة من جهازك ولا يمكن استرجاعها."))
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(title: "الكل", selected: filter == nil) { filter = nil }
                ForEach(ProgressPose.allCases) { pose in
                    Chip(title: pose.title, selected: filter == pose) { filter = pose }
                }
            }
        }
    }

    private var deletingShown: Binding<Bool> {
        Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
    }
}

/// One day's set: date and weight, then front, side and back.
private struct ProgressDayCard: View {
    @EnvironmentObject var store: Store
    let day: String
    let onOpen: (ProgressPhoto) -> Void
    let onDelete: (ProgressPhoto) -> Void

    var body: some View {
        let photos = store.photos(on: day)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(ProgressPhotoDates.long(day)).font(.headline)
                Spacer()
                if let kg = progressPhotoWeight(photos.compactMap({ $0.weight }).first) {
                    Text(kg)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            HStack(spacing: 8) {
                ForEach(ProgressPose.allCases) { pose in
                    ProgressGalleryCell(photo: photos.first(where: { $0.pose == pose.rawValue }), pose: pose,
                                        caption: pose.title, onOpen: onOpen, onDelete: onDelete)
                }
            }
        }
        .card()
    }
}

/// One pose across all days, newest first, with the date under each photo.
private struct ProgressPoseGrid: View {
    @EnvironmentObject var store: Store
    let pose: ProgressPose
    let onOpen: (ProgressPhoto) -> Void
    let onDelete: (ProgressPhoto) -> Void

    private let columns: [GridItem] = [
        GridItem(.flexible(), spacing: 10, alignment: .top),
        GridItem(.flexible(), spacing: 10, alignment: .top),
        GridItem(.flexible(), spacing: 10, alignment: .top),
    ]

    var body: some View {
        let photos = store.d.photos.filter { $0.pose == pose.rawValue }.sorted { $0.day > $1.day }
        if photos.isEmpty {
            Text("لا توجد صور «" + pose.title + "» بعد.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .card()
        } else {
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(photos) { photo in
                    ProgressGalleryCell(photo: photo, pose: pose, caption: caption(photo),
                                        onOpen: onOpen, onDelete: onDelete)
                }
            }
            .card(12)
        }
    }

    private func caption(_ p: ProgressPhoto) -> String {
        var s = ProgressPhotoDates.short(p.day)
        if let kg = progressPhotoWeight(p.weight) { s += "\n" + kg }
        return s
    }
}

/// A tile that opens the photo full screen; long press to delete.
private struct ProgressGalleryCell: View {
    let photo: ProgressPhoto?
    let pose: ProgressPose
    let caption: String
    let onOpen: (ProgressPhoto) -> Void
    let onDelete: (ProgressPhoto) -> Void

    var body: some View {
        if let photo = photo {
            Button { onOpen(photo) } label: { tile }
                .buttonStyle(.plain)
                .contextMenu {
                    Button(role: .destructive) { onDelete(photo) } label: {
                        Label("حذف الصورة", systemImage: "trash")
                    }
                }
        } else {
            tile
        }
    }

    private var tile: some View {
        VStack(spacing: 4) {
            ProgressPoseTile(photo: photo, pose: pose, showLabel: false)
            Text(caption)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Full screen

/// One photo on black, with pinch and double-tap zoom, and delete.
struct ProgressPhotoViewer: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let photo: ProgressPhoto
    @State private var confirmDelete = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            ProgressZoomablePhoto(file: photo.file)
            VStack {
                topBar
                Spacer()
                Text(caption)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.black.opacity(0.45), in: Capsule())
                    .padding(.bottom, 12)
            }
        }
        .confirmationDialog("حذف الصورة؟", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("حذف", role: .destructive) {
                store.deletePhoto(photo)
                dismiss()
            }
        } message: {
            Text(gw("ستُحذف الصورة من جهازكِ ولا يمكن استرجاعها.", "ستُحذف الصورة من جهازك ولا يمكن استرجاعها."))
        }
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.headline)
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.15), in: Circle())
            }
            Spacer()
            Button { confirmDelete = true } label: {
                Image(systemName: "trash")
                    .font(.headline)
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.15), in: Circle())
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var caption: String {
        var parts = [photo.kind.title, ProgressPhotoDates.long(photo.day)]
        if let kg = progressPhotoWeight(photo.weight) { parts.append(kg) }
        return parts.joined(separator: " · ")
    }
}

/// Pinch to zoom (up to 5×), drag when zoomed, double-tap to zoom in or back out.
private struct ProgressZoomablePhoto: View {
    let file: String
    @State private var image: UIImage? = nil
    @State private var missing = false
    @State private var scale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @GestureState private var pinch: CGFloat = 1
    @GestureState private var drag: CGSize = .zero

    var body: some View {
        GeometryReader { g in
            content
                .frame(width: g.size.width, height: g.size.height)
        }
        .environment(\.layoutDirection, .leftToRight)
        .task(id: file) {
            let loaded = await ProgressPhotoCache.shared.image(file, maxPixel: 2000)
            image = loaded
            missing = loaded == nil
        }
    }

    @ViewBuilder
    private var content: some View {
        if let image = image {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .scaleEffect(scale * pinch)
                .offset(x: offset.width + drag.width, y: offset.height + drag.height)
                .contentShape(Rectangle())
                .gesture(zoom.simultaneously(with: pan))
                .onTapGesture(count: 2) { toggleZoom() }
        } else if missing {
            ProgressPhotoMissing()
                .frame(width: 240, height: 320)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        } else {
            ProgressView().tint(.white)
        }
    }

    private var zoom: some Gesture {
        MagnificationGesture()
            .updating($pinch) { value, state, _ in
                state = value
            }
            .onEnded { value in
                let s = min(max(scale * value, 1), 5)
                scale = s
                if s <= 1 { offset = .zero }
            }
    }

    private var pan: some Gesture {
        DragGesture()
            .updating($drag) { value, state, _ in
                state = value.translation
            }
            .onEnded { value in
                guard scale > 1 else {
                    offset = .zero
                    return
                }
                offset = CGSize(width: offset.width + value.translation.width,
                                height: offset.height + value.translation.height)
            }
    }

    private func toggleZoom() {
        withAnimation(.easeInOut(duration: 0.25)) {
            if scale > 1 {
                scale = 1
                offset = .zero
            } else {
                scale = 2.5
            }
        }
    }
}
