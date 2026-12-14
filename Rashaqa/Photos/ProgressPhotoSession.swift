import SwiftUI
import UIKit

/// A new set of progress photos: front, side and back, one step each, then save all.
struct ProgressPhotoSession: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var step: ProgressPose = .front
    @State private var shots: [ProgressPose: ProgressPhotoShot] = [:]
    @State private var picking = false
    @State private var source: UIImagePickerController.SourceType = .camera
    @State private var preparing = false
    @State private var ghost = true
    @State private var date = Date()
    @State private var confirmDiscard = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    ProgressStepBar(step: $step, done: Set(shots.keys))
                    stepCard
                    saveCard
                }
                .padding(16)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("صور جديدة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") {
                        if shots.isEmpty { dismiss() } else { confirmDiscard = true }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") { save() }
                        .disabled(shots.isEmpty || preparing)
                }
            }
            .fullScreenCover(isPresented: $picking) {
                AssistantCameraPicker(source: source) { image in
                    picking = false
                    if let image = image { use(image) }
                }
                .ignoresSafeArea()
            }
            .confirmationDialog(gw("هل تتركين الصور دون حفظ؟", "هل تترك الصور دون حفظ؟"), isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("تجاهل الصور", role: .destructive) { dismiss() }
            }
            .alert("تعذّر حفظ الصور", isPresented: $failed) {
                Button("حسنًا", role: .cancel) {}
            } message: {
                Text(gw("تأكدي من وجود مساحة كافية في الجوال وحاولي مرة أخرى.", "تأكد من وجود مساحة كافية في الجوال وحاول مرة أخرى."))
            }
        }
        .interactiveDismissDisabled(!shots.isEmpty)
    }

    // MARK: step

    private var stepCard: some View {
        let previous = store.lastPhoto(step)
        return VStack(alignment: .leading, spacing: 12) {
            Text("الصورة " + Fmt.int(step.order + 1) + " من 3: " + step.title)
                .font(.headline)
            Text(step.tip)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            Label("المكان والإضاءة نفسهما، والملابس نفسها، والجوال بمستوى البطن", systemImage: "lightbulb.fill")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ProgressStepFrame(shot: shots[step], previous: ghost ? previous : nil, preparing: preparing,
                              onCamera: { pick(.camera) }, onLibrary: { pick(.photoLibrary) })
            if previous != nil {
                Toggle(gw("أظهري الصورة السابقة كمرجع", "أظهر الصورة السابقة كمرجع"), isOn: $ghost)
                    .font(.subheadline)
            }
            if shots[step] != nil {
                HStack(spacing: 10) {
                    Button { pick(.camera) } label: {
                        Label("إعادة التصوير", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(SoftButton())
                    Button { pick(.photoLibrary) } label: {
                        Label("من الصور", systemImage: "photo.on.rectangle")
                    }
                    .buttonStyle(SoftButton())
                }
                if let next = nextPose {
                    Button { step = next } label: {
                        Text("التالي: " + next.title)
                    }
                    .buttonStyle(FilledButton())
                }
            }
        }
        .card()
    }

    private var nextPose: ProgressPose? {
        let later = ProgressPose.allCases.first(where: { $0.order > step.order && shots[$0] == nil })
        return later ?? ProgressPose.allCases.first(where: { shots[$0] == nil })
    }

    // MARK: save

    private var saveCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            DatePicker("تاريخ الصور", selection: $date, in: ...Date(), displayedComponents: .date)
            if let kg = progressPhotoWeight(store.photoWeight(on: Fmt.dayKey(date))) {
                Text("الوزن الذي يُحفظ مع الصور: " + kg)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button { save() } label: {
                Text(shots.count == 3 ? "حفظ الصور" : "حفظ الصور (" + Fmt.int(shots.count) + " من 3)")
            }
            .buttonStyle(FilledButton())
            .disabled(shots.isEmpty || preparing)
            .opacity(shots.isEmpty ? 0.5 : 1)
        }
        .card()
    }

    // MARK: actions

    private func pick(_ kind: UIImagePickerController.SourceType) {
        if store.demo {
            // The screenshots never open the camera: a drawn photo stands in.
            use(ProgressPhotoDemo.render(day: Fmt.dayKey(date), pose: step, progress: 1))
            return
        }
        source = kind
        picking = true
    }

    private func use(_ image: UIImage) {
        let pose = step
        preparing = true
        Task {
            let shot = await ProgressPhotoShot.make(image)
            preparing = false
            guard let shot = shot else {
                failed = true
                return
            }
            shots[pose] = shot
        }
    }

    private func save() {
        let day = Fmt.dayKey(date)
        let weight = store.photoWeight(on: day)
        var added: [ProgressPhoto] = []
        for pose in ProgressPose.allCases {
            guard let shot = shots[pose],
                  let file = ProgressPhotoFiles.save(shot.jpeg, day: day, pose: pose.rawValue, demo: store.demo) else { continue }
            added.append(ProgressPhoto(day: day, pose: pose.rawValue, file: file, weight: weight))
        }
        store.addPhotos(added)
        if added.count < shots.count {
            // keep the ones that did not save so she can try again
            for p in added { shots[p.kind] = nil }
            failed = true
        } else {
            dismiss()
        }
    }
}

/// Front / side / back, with a tick for each photo taken.
private struct ProgressStepBar: View {
    @Binding var step: ProgressPose
    let done: Set<ProgressPose>

    var body: some View {
        HStack(spacing: 8) {
            ForEach(ProgressPose.allCases) { pose in
                Button { step = pose } label: {
                    HStack(spacing: 6) {
                        Image(systemName: done.contains(pose) ? "checkmark.circle.fill" : "circle")
                        Text(pose.title)
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .foregroundStyle(step == pose ? Color.white : Color.primary)
                    .background(step == pose ? Theme.primary : Theme.card, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// The 3:4 frame of a step: the new photo, or the previous one of this pose at 30% as a guide
/// behind the camera and library buttons.
private struct ProgressStepFrame: View {
    let shot: ProgressPhotoShot?
    let previous: ProgressPhoto?
    let preparing: Bool
    let onCamera: () -> Void
    let onLibrary: () -> Void

    var body: some View {
        Color.clear
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .frame(maxHeight: 460)
            .overlay { content }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    @ViewBuilder
    private var content: some View {
        if let shot = shot {
            Image(uiImage: shot.preview)
                .resizable()
                .scaledToFill()
                .overlay { if preparing { busy } }
        } else {
            ZStack {
                Theme.field
                if let previous = previous {
                    ProgressPhotoImage(file: previous.file, maxPixel: 900, placeholder: false)
                        .opacity(0.3)
                }
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "figure.stand")
                        .font(.system(size: 54))
                        .foregroundStyle(Theme.primary.opacity(0.7))
                    if let previous = previous {
                        Text(gw("صورتكِ السابقة كمرجع · ", "صورتك السابقة كمرجع · ") + ProgressPhotoDates.short(previous.day))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    buttons
                }
                .padding(14)
                if preparing { busy }
            }
        }
    }

    private var buttons: some View {
        VStack(spacing: 10) {
            Button(action: onCamera) {
                Label(gw("صوّري بالكاميرا", "صوّر بالكاميرا"), systemImage: "camera.fill")
            }
            .buttonStyle(FilledButton())
            Button(action: onLibrary) {
                Label(gw("اختاري من الصور", "اختر من الصور"), systemImage: "photo.on.rectangle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SoftButton())
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .disabled(preparing)
    }

    private var busy: some View {
        ZStack {
            Color.black.opacity(0.25)
            ProgressView().tint(.white)
        }
    }
}
