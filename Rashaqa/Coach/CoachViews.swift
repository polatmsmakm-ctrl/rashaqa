import SwiftUI
import Charts

// MARK: - Profile section

/// «المدرّبة» for the profile list: sharing her progress with her coach, and the coach mode
/// (for a coach who uses the app to follow the people she trains).
struct CoachSection: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var coach = CoachStore.shared
    @AppStorage(CoachStore.modeKey) private var savedMode = false
    @State private var demoMode = false
    @State private var showCoach = false
    @State private var working = false
    @State private var problem: String? = nil

    private var coachMode: Bool { store.demo ? demoMode : savedMode }

    var body: some View {
        Section {
            Button { share(pdf: false) } label: {
                Label(gw("ملف تقدّمي للمدرّبة", "ملف تقدّمي للمدرّب"), systemImage: "square.and.arrow.up")
            }
            .id("coach")
            .disabled(working)
            .sheet(isPresented: $showCoach) {
                CoachModeView().environmentObject(store)
            }
            .onAppear {
                coach.load(demo: store.demo)
                if Screens.take("coach") {
                    demoMode = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { showCoach = true }
                }
            }
            Button { share(pdf: true) } label: {
                Label("ملخص PDF", systemImage: "doc.richtext")
            }
            .disabled(working)
            if let p = problem {
                Text(p).font(.footnote).foregroundStyle(Theme.carbs)
            }
            Toggle(isOn: modeBinding) {
                Label(gw("وضع المدرّبة", "وضع المدرّب"), systemImage: "person.2.fill")
            }
            if coachMode {
                Button { showCoach = true } label: {
                    HStack {
                        Label("المتدرّبون", systemImage: "list.bullet.rectangle.portrait")
                        Spacer()
                        Text(Fmt.int(coach.trainees.count)).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
            }
        } header: {
            Text(gw("المشاركة مع المدرّبة", "المشاركة مع المدرّب"))
        } footer: {
            Text(footer)
        }
    }

    private var footer: String {
        let first = gw("يُنشأ الملف من جديد عند كل مشاركة، للقراءة فقط: بياناتكِ الأساسية والأوزان والقياسات ومجاميع أكل آخر 4 أسابيع والتمارين والمراجعات. لا يشمل الصور ولا الدورة ولا النوم. أرسليه عبر واتساب أو البريد، وتفتحه المدرّبة في رشاقة أو تقرأ ملخص PDF.",
                       "يُنشأ الملف من جديد عند كل مشاركة، للقراءة فقط: بياناتك الأساسية والأوزان والقياسات ومجاميع أكل آخر 4 أسابيع والتمارين والمراجعات. لا يشمل الصور ولا النوم. أرسله عبر واتساب أو البريد، ويفتحه المدرّب في رشاقة أو يقرأ ملخص PDF.")
        let second = gw("«وضع المدرّبة» لمن تدرّب غيرها: افتحي ملفات المتدرّبين لمتابعة أوزانهم والتزامهم.",
                        "«وضع المدرّب» لمن يدرّب غيره: افتح ملفات المتدرّبين لمتابعة أوزانهم والتزامهم.")
        return first + "\n" + second
    }

    private var modeBinding: Binding<Bool> {
        Binding(
            get: { coachMode },
            set: { on in
                if store.demo { demoMode = on } else { savedMode = on }
            }
        )
    }

    private func share(pdf: Bool) {
        guard !working else { return }
        problem = nil
        working = true
        do {
            let s = try store.makeCoachShare()
            let url: URL = try (pdf ? CoachExport.writePDF(s) : CoachExport.writeJSON(s))
            working = false
            BackupShare.present([url])
        } catch {
            working = false
            problem = CoachShareError.text(error)
        }
    }
}

// MARK: - Coach mode

struct CoachModeView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var coach = CoachStore.shared
    @State private var importing = false

    var body: some View {
        NavigationStack {
            List {
                if coach.trainees.isEmpty {
                    Section {
                        Text(gw("لا يوجد متدرّبون بعد. اطلبي من المتدرّبة أن ترسل لكِ «ملف تقدّمي» من رشاقة، ثم افتحيه من هنا أو من الملفات أو من واتساب.",
                                "لا يوجد متدرّبون بعد. اطلب من المتدرّب أن يرسل لك «ملف تقدّمي» من رشاقة، ثم افتحه من هنا أو من الملفات أو من واتساب."))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 4)
                    }
                } else {
                    Section {
                        ForEach(coach.trainees) { t in
                            NavigationLink {
                                CoachTraineeView(share: t)
                            } label: {
                                CoachTraineeRow(share: t)
                            }
                            .swipeActions {
                                Button(role: .destructive) { coach.remove(t.id) } label: {
                                    Label("حذف", systemImage: "trash")
                                }
                            }
                        }
                    } footer: {
                        Text("الالتزام = أيام تسجيل الأكل والتمارين في آخر 4 أسابيع مقارنةً بالخطة.")
                    }
                }
                if let p = coach.problem {
                    Section {
                        Text(p).font(.footnote).foregroundStyle(Theme.carbs)
                    }
                }
            }
            .navigationTitle(gw("وضع المدرّبة", "وضع المدرّب"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { importing = true } label: {
                        Label("فتح ملف", systemImage: "tray.and.arrow.down.fill")
                    }
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: CoachStore.importTypes) { (result: Result<URL, Error>) in
                switch result {
                case .success(let url):
                    coach.problem = nil
                    coach.importFile(url)
                case .failure:
                    coach.problem = CoachShareError.unreadable.message
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .onAppear { coach.load(demo: store.demo) }
    }
}

struct CoachTraineeRow: View {
    let share: CoachShare

    var body: some View {
        HStack(spacing: 12) {
            Text(String(share.displayName.first ?? "م"))
                .font(.headline)
                .foregroundStyle(Color.white)
                .frame(width: 42, height: 42)
                .background(Theme.hero, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(share.displayName).font(.headline)
                Text(line).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                Text(updated).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            CoachAdherenceRing(value: share.adherence)
        }
        .padding(.vertical, 4)
    }

    private var line: String {
        var parts: [String] = []
        if let w = share.latestWeight { parts.append(Fmt.n(w, digits: 1) + " كغ") }
        if let w = share.latestWeight, let f = share.firstWeight, abs(w - f) >= 0.1 {
            parts.append((w < f ? "نقص " : "زاد ") + Fmt.n(abs(w - f), digits: 1))
        }
        parts.append(share.goalTitle)
        return parts.joined(separator: " · ")
    }

    private var updated: String {
        guard let d = share.exportedDate else { return "" }
        let n = CycleMath.days(d, Date())
        if n <= 0 { return "حُدِّث اليوم" }
        return "حُدِّث قبل " + CycleMath.count(n)
    }
}

struct CoachAdherenceRing: View {
    let value: Double

    var body: some View {
        ZStack {
            Ring(progress: value, color: value >= 0.7 ? Theme.good : Theme.carbs, width: 5)
            Text(Fmt.n(value * 100) + "%")
                .font(.system(size: 11, weight: .bold))
                .monospacedDigit()
        }
        .frame(width: 44, height: 44)
    }
}

// MARK: - One trainee

struct CoachTraineeView: View {
    let share: CoachShare

    var body: some View {
        List {
            Section { CoachTraineeHeader(share: share) }
            Section("الوزن") {
                CoachWeightChart(share: share)
                    .padding(.vertical, 6)
            }
            Section("الالتزام في آخر 4 أسابيع") {
                CoachAdherenceRows(share: share)
            }
            if !share.measurements.isEmpty {
                Section("القياسات") {
                    ForEach(Array(share.measurements.sorted { $0.day > $1.day }.prefix(6)), id: \.self) { m in
                        CoachMeasureRow(m: m)
                    }
                }
            }
            if !share.checkIns.isEmpty {
                Section("المراجعات الأسبوعية") {
                    ForEach(Array(share.checkIns.reversed()), id: \.self) { c in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(Fmt.date(c.day).map(Fmt.shortDate) ?? c.day).font(.subheadline.weight(.semibold))
                            if !c.note.isEmpty {
                                Text(c.note).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            Section {
                Text("ملف للقراءة فقط من رشاقة. لتحديثه اطلب ملفًا جديدًا؛ النسخة الأحدث تحلّ محل القديمة.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(share.displayName)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct CoachTraineeHeader: View {
    let share: CoachShare

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(basics).font(.subheadline).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                stat("الوزن الآن", share.latestWeight.map { Fmt.n($0, digits: 1) + " كغ" } ?? "—")
                stat("الهدف", Fmt.n(share.goalWeight, digits: 1) + " كغ")
                stat("السعرات", Fmt.n(share.kcalTarget))
            }
            if let bf = share.bodyFat {
                Text("نسبة الدهون التقديرية " + Fmt.n(bf, digits: 1) + "% (±3-4%)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var basics: String {
        var parts: [String] = []
        if share.age > 0 { parts.append(Fmt.int(share.age) + " سنة") }
        if share.height > 0 { parts.append(Fmt.n(share.height) + " سم") }
        parts.append(share.goalTitle)
        return parts.joined(separator: " · ")
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.headline).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(title).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 54)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct CoachWeightChart: View {
    let share: CoachShare

    private struct Point: Identifiable {
        let id: Int
        let date: Date
        let kg: Double
    }

    private var points: [Point] {
        var out: [Point] = []
        for (i, w) in share.sortedWeights.enumerated() {
            if let d = Fmt.date(w.day) { out.append(Point(id: i, date: d, kg: w.kg)) }
        }
        return out
    }

    var body: some View {
        let pts = points
        if pts.count >= 2 {
            let values: [Double] = pts.map { $0.kg } + [share.goalWeight]
            let lo = (values.min() ?? 50) - 1
            let hi = (values.max() ?? 80) + 1
            Chart {
                ForEach(pts) { pt in
                    LineMark(x: .value("التاريخ", pt.date), y: .value("الوزن", pt.kg))
                        .foregroundStyle(Theme.primary)
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 2.5))
                    PointMark(x: .value("التاريخ", pt.date), y: .value("الوزن", pt.kg))
                        .foregroundStyle(Theme.primary)
                        .symbolSize(18)
                }
                RuleMark(y: .value("الهدف", share.goalWeight))
                    .foregroundStyle(Theme.good)
                    .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
            }
            .chartYScale(domain: lo...hi)
            .frame(height: 170)
            .environment(\.layoutDirection, .leftToRight)
        } else {
            Text("لا توجد أوزان كافية للرسم.").font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

private struct CoachAdherenceRows: View {
    let share: CoachShare

    var body: some View {
        row("أيام تسجيل الأكل", Fmt.int(share.loggedDays) + " من 28")
        row("متوسط السعرات", share.avgKcal.map { Fmt.n($0) + " من " + Fmt.n(share.kcalTarget) } ?? "—")
        row("متوسط البروتين", share.avgProtein.map { Fmt.n($0) + " من " + Fmt.n(share.proteinTarget) + " غ" } ?? "—")
        row("التمارين", Fmt.int(share.recentSessions) + " من " + Fmt.int(share.plannedPerWeek * 4))
        HStack {
            Text("الالتزام العام")
            Spacer()
            Bar(progress: share.adherence, color: share.adherence >= 0.7 ? Theme.good : Theme.carbs)
                .frame(width: 110)
            Text(Fmt.n(share.adherence * 100) + "%").monospacedDigit().font(.subheadline.weight(.semibold))
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.subheadline)
            Spacer()
            Text(value).font(.subheadline.weight(.semibold)).monospacedDigit()
        }
    }
}

private struct CoachMeasureRow: View {
    let m: CoachShare.Measure

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(Fmt.date(m.day).map(Fmt.longDate) ?? m.day).font(.subheadline)
            Text(parts).font(.caption).foregroundStyle(.secondary).monospacedDigit()
        }
    }

    private var parts: String {
        var out: [String] = []
        if let v = m.waist { out.append("خصر " + Fmt.n(v, digits: 1)) }
        if let v = m.hips { out.append("أرداف " + Fmt.n(v, digits: 1)) }
        if let v = m.thigh { out.append("فخذ " + Fmt.n(v, digits: 1)) }
        if let v = m.arm { out.append("ذراع " + Fmt.n(v, digits: 1)) }
        if let v = m.neck { out.append("رقبة " + Fmt.n(v, digits: 1)) }
        return out.joined(separator: " · ")
    }
}

// MARK: - The PDF page

/// One A4 page (595 × 842 pt) summarising the share, rendered with ImageRenderer.
struct CoachPDFPage: View {
    let share: CoachShare

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("رشاقة · ملخص التقدم").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.primary)
                    Text(share.displayName).font(.system(size: 26, weight: .bold))
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(Color.gray)
                }
                Spacer()
            }
            CoachTraineeHeader(share: share)
            Text("الوزن").font(.system(size: 15, weight: .bold))
            CoachWeightChart(share: share)
            Text("الالتزام في آخر 4 أسابيع").font(.system(size: 15, weight: .bold))
            VStack(spacing: 6) {
                CoachAdherenceRows(share: share)
            }
            if !share.measurements.isEmpty {
                Text("القياسات").font(.system(size: 15, weight: .bold))
                ForEach(Array(share.measurements.sorted { $0.day > $1.day }.prefix(4)), id: \.self) { m in
                    CoachMeasureRow(m: m)
                }
            }
            Spacer(minLength: 0)
            Text("ملخص للقراءة فقط من تطبيق رشاقة. الأرقام إرشادية.")
                .font(.system(size: 10))
                .foregroundStyle(Color.gray)
        }
        .padding(36)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.white)
        .foregroundStyle(Color.black)
    }

    private var subtitle: String {
        var parts: [String] = []
        if let d = share.exportedDate { parts.append(Fmt.longDate(d)) }
        parts.append(share.goalTitle)
        return parts.joined(separator: " · ")
    }
}
