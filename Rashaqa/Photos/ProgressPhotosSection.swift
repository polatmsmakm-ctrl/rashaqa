import SwiftUI

/// The «صور التقدم» section of the profile list: the latest set, a new set, all photos
/// and before/after. Lives inside ProfileView's List (which sits in a NavigationStack).
struct ProgressPhotosSection: View {
    @EnvironmentObject var store: Store
    @State private var newSet = false

    var body: some View {
        Section {
            if let day = store.photoDays.first {
                ProgressLatestSet(day: day)
                    .id("photos")
            } else {
                Text(gw("صوّري نفسكِ من الأمام ومن الجانب ومن الخلف كل أسبوعين. تُظهر الصور تغيّر شكل الأرداف والخصر بوضوح أكبر من الميزان.", "صوّر نفسك من الأمام ومن الجانب ومن الخلف كل أسبوعين. تُظهر الصور تغيّر شكل الأرداف والخصر بوضوح أكبر من الميزان."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
                    .id("photos")
            }
            if let days = store.daysSinceLastPhotos, days > 14 {
                Label("مضى " + Fmt.int(days) + " يومًا دون صور. حان وقت صور جديدة؟", systemImage: "clock.arrow.circlepath")
                    .font(.subheadline)
                    .foregroundStyle(Theme.primary)
            }
            Button { newSet = true } label: {
                Label("صور جديدة", systemImage: "camera.fill")
            }
            .sheet(isPresented: $newSet) { ProgressPhotoSession() }
            if !store.d.photos.isEmpty {
                NavigationLink {
                    ProgressPhotoGallery()
                } label: {
                    Label("كل الصور", systemImage: "square.grid.3x3.fill")
                }
                NavigationLink {
                    ProgressPhotoCompare()
                } label: {
                    Label(gw("قارني قبل وبعد", "قارن قبل وبعد"), systemImage: "rectangle.split.2x1")
                }
            }
        } header: {
            Text("صور التقدم")
        } footer: {
            Text(gw("تُحفظ الصور على جهازكِ فقط، ولا تُرسَل إلى أي مكان.", "تُحفظ الصور على جهازك فقط، ولا تُرسَل إلى أي مكان."))
        }
    }
}

/// The three photos of the newest day, with the date and weight.
private struct ProgressLatestSet: View {
    @EnvironmentObject var store: Store
    let day: String

    var body: some View {
        let photos = store.photos(on: day)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("آخر صور").font(.subheadline.weight(.semibold))
                Spacer()
                Text(caption(photos))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            HStack(spacing: 8) {
                ForEach(ProgressPose.allCases) { pose in
                    ProgressPoseTile(photo: photos.first(where: { $0.pose == pose.rawValue }), pose: pose)
                }
            }
        }
        .padding(.vertical, 6)
    }

    private func caption(_ photos: [ProgressPhoto]) -> String {
        var parts = [ProgressPhotoDates.long(day)]
        if let kg = progressPhotoWeight(photos.compactMap({ $0.weight }).first) { parts.append(kg) }
        return parts.joined(separator: " · ")
    }
}

/// For ProfileView (inside its NavigationStack): opens the photo screens for the CI screenshots.
/// `-screen photos` → before/after, `photogallery` → all photos, `photonew` → the new-set sheet.
struct ProgressPhotosScreens: ViewModifier {
    @State private var compare = false
    @State private var gallery = false
    @State private var newSet = false

    func body(content: Content) -> some View {
        content
            .navigationDestination(isPresented: $compare) { ProgressPhotoCompare() }
            .navigationDestination(isPresented: $gallery) { ProgressPhotoGallery() }
            .sheet(isPresented: $newSet) { ProgressPhotoSession() }
            .task {
                let which: Int
                if Screens.take("photos") {
                    which = 1
                } else if Screens.take("photogallery") {
                    which = 2
                } else if Screens.take("photonew") {
                    which = 3
                } else {
                    return
                }
                try? await Task.sleep(nanoseconds: 500_000_000)
                switch which {
                case 1: compare = true
                case 2: gallery = true
                default: newSet = true
                }
            }
    }
}
