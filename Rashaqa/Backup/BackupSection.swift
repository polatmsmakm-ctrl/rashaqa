import SwiftUI
import UniformTypeIdentifiers

/// «نسخة احتياطية بملف» in «حسابي»: save everything to a file she keeps, and bring it back.
/// No account needed. Presents its own share sheet, file picker, confirmation and alerts.
@MainActor
struct BackupSection: View {
    @EnvironmentObject var store: Store
    @AppStorage(BackupFile.includePhotosKey) private var includePhotos = true
    @State private var stats = BackupStats()
    @State private var exporting = false
    @State private var picking = false
    @State private var lastExport: Date? = nil
    @State private var notice: BackupNotice? = nil

    var body: some View {
        Section {
            exportRow
                .id("backup")
                .onAppear { refresh() }
            photosToggle
            Button { picking = true } label: {
                Label("استرجاع من ملف", systemImage: "square.and.arrow.down")
            }
            .disabled(exporting)
            .modifier(BackupRestoreFlow(picking: $picking, onRestored: { refresh() }))
            BackupLastExportRow(lastExport: lastExport)
        } header: {
            Text("نسخة احتياطية في ملف")
        } footer: {
            Text(gw("احفظي النسخة في تطبيق الملفات أو أرسليها إلى نفسكِ عبر واتساب. إذا حُذف التطبيق أو انتهت صلاحيته، تعود كل بياناتكِ من الملف دون حساب.", "احفظ النسخة في تطبيق الملفات أو أرسلها إلى نفسك عبر واتساب. إذا حُذف التطبيق أو انتهت صلاحيته، تعود كل بياناتك من الملف دون حساب."))
        }
    }

    private var exportRow: some View {
        Button {
            export()
        } label: {
            HStack(spacing: 12) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(exporting ? "جارٍ تجهيز الملف…" : "حفظ نسخة في ملف")
                        Text("الحجم تقريبًا " + BackupFile.sizeText(stats.estimate(includePhotos: includePhotos)))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                } icon: {
                    Image(systemName: "square.and.arrow.up")
                }
                Spacer(minLength: 0)
                if exporting { ProgressView() }
            }
        }
        .disabled(exporting)
        .alert(notice?.title ?? "", isPresented: noticeShown) {
            Button("حسنًا", role: .cancel) {}
        } message: {
            Text(notice?.text ?? "")
        }
    }

    private var photosToggle: some View {
        Toggle(isOn: $includePhotos) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("مع صور التقدم")
                    Text(photosCaption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            } icon: {
                Image(systemName: "photo.on.rectangle")
            }
        }
    }

    private var photosCaption: String {
        if stats.photoCount == 0 { return "لا توجد صور بعد" }
        let n = stats.photoCount
        let count: String
        switch n {
        case 1: count = "صورة واحدة"
        case 2: count = "صورتان"
        case 3...10: count = Fmt.int(n) + " صور"
        default: count = Fmt.int(n) + " صورة"
        }
        return count + " · " + BackupFile.sizeText(stats.photoBytes * 4 / 3)
    }

    private var noticeShown: Binding<Bool> {
        Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })
    }

    private func refresh() {
        // The CI screenshot shows the monthly reminder.
        let saved = BackupFile.lastExport
        lastExport = store.demo ? (saved ?? Fmt.addDays(Date(), -40)) : saved
        let data = store.d
        Task {
            let s = await Task.detached(priority: .utility) { () -> BackupStats in
                BackupFile.stats(for: data)
            }.value
            stats = s
        }
    }

    private func export() {
        guard !exporting else { return }
        exporting = true
        let data = store.d
        let photos = includePhotos
        Task {
            do {
                let url = try await Task.detached(priority: .userInitiated) { () throws -> URL in
                    try BackupFile.writeExport(data, includePhotos: photos)
                }.value
                exporting = false
                BackupShare.present([url]) { done in
                    guard done else { return }
                    BackupFile.markExported()
                    refresh()
                }
            } catch {
                exporting = false
                notice = BackupNotice(title: "لم تُحفظ النسخة", text: BackupError.text(error))
            }
        }
    }
}

/// «آخر نسخة: …», with the monthly nudge when it is over 30 days old.
private struct BackupLastExportRow: View {
    let lastExport: Date?

    var body: some View {
        if let last = lastExport {
            let days = BackupFile.daysSince(last)
            if days > 30 {
                Label("آخر نسخة: " + BackupFile.agoText(days) + gw(" — احفظي نسخة جديدة", " — احفظ نسخة جديدة"),
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.carbs)
            } else {
                Label("آخر نسخة: " + BackupFile.agoText(days), systemImage: "checkmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } else {
            Label(gw("لم تحفظي نسخة في ملف بعد", "لم تحفظ نسخة في ملف بعد"), systemImage: "exclamationmark.triangle.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.carbs)
        }
    }
}

struct BackupNotice {
    var title: String
    var text: String
}

/// The file picker, the check of the picked file, the confirmation and the restore.
/// Attach to the button that sets `picking`.
@MainActor
struct BackupRestoreFlow: ViewModifier {
    @EnvironmentObject var store: Store
    @Binding var picking: Bool
    var onRestored: () -> Void
    @State private var preview: BackupPreview? = nil
    @State private var working = false
    @State private var notice: BackupNotice? = nil

    init(picking: Binding<Bool>, onRestored: @escaping () -> Void = {}) {
        _picking = picking
        self.onRestored = onRestored
    }

    func body(content: Content) -> some View {
        content
            .disabled(working)
            .overlay(alignment: .trailing) {
                if working { ProgressView() }
            }
            .fileImporter(isPresented: $picking, allowedContentTypes: [UTType.json, UTType.plainText]) { (result: Result<URL, Error>) in
                picked(result)
            }
            .sheet(item: $preview) { p in
                BackupRestoreSheet(preview: p, current: store.d) { restore(p) }
            }
            .alert(notice?.title ?? "", isPresented: noticeShown) {
                Button("حسنًا", role: .cancel) {}
            } message: {
                Text(notice?.text ?? "")
            }
    }

    private var noticeShown: Binding<Bool> {
        Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })
    }

    private func picked(_ result: Result<URL, Error>) {
        switch result {
        case .failure:
            notice = BackupNotice(title: "تعذّر فتح الملف", text: BackupError.unreadable.message)
        case .success(let url):
            working = true
            Task {
                do {
                    let p = try await Task.detached(priority: .userInitiated) { () throws -> BackupPreview in
                        try BackupFile.read(url)
                    }.value
                    working = false
                    // Let the file picker finish closing before the confirmation slides up.
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    preview = p
                } catch {
                    working = false
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    notice = BackupNotice(title: "تعذّر الاسترجاع", text: BackupError.text(error))
                }
            }
        }
    }

    private func restore(_ p: BackupPreview) {
        preview = nil
        working = true
        let photos = p.photos
        let demo = store.demo
        Task {
            var written = 0
            if !demo {
                written = await Task.detached(priority: .userInitiated) { () -> Int in
                    BackupFile.writePhotos(photos)
                }.value
            }
            if !store.demo { BackupFile.keepCopyBeforeRestore(store.d) }
            store.d = BackupFile.prepared(p.data)
            store.saveNow()
            working = false
            onRestored()
            try? await Task.sleep(nanoseconds: 450_000_000)
            var text = gw("استُعيدت كل بياناتكِ من النسخة", "استُعيدت كل بياناتك من النسخة")
            if let d = p.exported { text += gw(" التي حفظتِها ", " التي حفظتها ") + BackupFile.dateText(d) }
            text += "."
            if written > 0 { text += " واستُعيدت معها " + Fmt.int(written) + " من صور التقدم." }
            notice = BackupNotice(title: "تم الاسترجاع", text: text)
        }
    }
}

/// What is in the picked backup, and the warning before it replaces the phone's data.
struct BackupRestoreSheet: View {
    let preview: BackupPreview
    let current: AppData
    let onRestore: () -> Void
    @Environment(\.dismiss) private var dismiss

    init(preview: BackupPreview, current: AppData, onRestore: @escaping () -> Void) {
        self.preview = preview
        self.current = current
        self.onRestore = onRestore
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    BackupRestoreHeader(preview: preview)
                }
                Section("محتوى النسخة") {
                    BackupCountRow(title: "أيام سجل الطعام", value: Fmt.int(preview.foodDays), icon: "fork.knife")
                    BackupCountRow(title: "تسجيلات الوزن", value: Fmt.int(preview.data.weights.count), icon: "scalemass.fill")
                    BackupCountRow(title: "التمارين المنجزة", value: Fmt.int(preview.data.sessions.count), icon: "dumbbell.fill")
                    BackupCountRow(title: "القياسات", value: Fmt.int(preview.data.measurements.count), icon: "ruler.fill")
                    if !preview.photos.isEmpty {
                        BackupCountRow(title: "صور التقدم", value: Fmt.int(preview.photos.count), icon: "photo.on.rectangle")
                    }
                    if let day = preview.lastDay {
                        BackupCountRow(title: "آخر تسجيل فيها", value: Fmt.date(day).map(Fmt.shortDate) ?? day, icon: "calendar")
                    }
                }
                Section {
                    Label("ستُستبدل كل البيانات التي على الجهاز بهذه النسخة", systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.carbs)
                    Text(currentText)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section {
                    Button(role: .destructive) {
                        onRestore()
                    } label: {
                        Label("استرجاع النسخة", systemImage: "arrow.counterclockwise")
                            .font(.headline)
                    }
                }
            }
            .navigationTitle("استرجاع من ملف")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
            }
        }
    }

    private var currentText: String {
        let days = Set(current.log.map { $0.day }).count
        return "على الجهاز الآن: " + Fmt.int(days) + " يوم أكل، " + Fmt.int(current.weights.count)
            + " وزن، " + Fmt.int(current.sessions.count) + " تمرين."
    }
}

private struct BackupRestoreHeader: View {
    let preview: BackupPreview

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "doc.text.fill")
                .font(.title2)
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(Theme.hero, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(dateLine).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var title: String {
        let name = preview.data.profile?.name.trimmingCharacters(in: .whitespaces) ?? ""
        return name.isEmpty ? "نسخة رشاقة" : "نسخة " + name
    }

    private var dateLine: String {
        guard let d = preview.exported else {
            return preview.wrapped ? "تاريخ النسخة غير معروف" : "ملف بيانات رشاقة"
        }
        return "محفوظة " + BackupFile.dateText(d)
    }
}

private struct BackupCountRow: View {
    let title: String
    let value: String
    let icon: String

    var body: some View {
        HStack {
            Label(title, systemImage: icon)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }
}

/// For the first screen of onboarding: after a reinstall she can bring her data back
/// from a file instead of starting over. Styled like `CloudOnboardingLink`.
@MainActor
struct BackupOnboardingLink: View {
    @State private var picking = false

    var body: some View {
        Button { picking = true } label: {
            Label("لديّ نسخة في ملف — استرجاع بياناتي", systemImage: "square.and.arrow.down")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 40)
        }
        .foregroundStyle(Theme.primary)
        .modifier(BackupRestoreFlow(picking: $picking))
        .padding(.horizontal, 20)
        .padding(.bottom, 6)
        .frame(maxWidth: 560)
    }
}
