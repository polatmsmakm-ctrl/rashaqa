import SwiftUI

/// The row on the steps screen that opens «تقرير المشي المفصّل».
struct WalkReportEntryCard: View {
    @EnvironmentObject var store: Store
    @ObservedObject var counter: StepCounter
    let person: WalkBody
    @State private var showing = false

    var body: some View {
        Button {
            showing = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "doc.richtext.fill")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(Theme.hero, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("تقارير المشي PDF")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("تقرير يومي مفصّل (أول خطوة وآخرها، السرعة، الحرق بالضبط، فترات المشي) وتقرير أسبوعي وشهري مع المقارنة")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .card()
        .sheet(isPresented: $showing) {
            WalkReportView(counter: counter, person: person)
                .environmentObject(store)
        }
        .onAppear {
            // CI screenshot `-screen walkreport`
            if Screens.take("walkreport") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { showing = true }
            }
        }
    }
}

/// «تقرير المشي»: pick one of the last 7 days, see the main numbers and the pages, then open,
/// save or share the PDF.
@MainActor
struct WalkReportView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var counter: StepCounter
    let person: WalkBody
    @StateObject private var loader = WalkDayLoader()
    @AppStorage(StepGoal.key) private var goal = StepGoal.standard
    @AppStorage(WalkBonus.key) private var addToNeed = true
    @State private var back = 0
    /// 0: one day, 7: the last week, 30: the last month.
    @State private var scope = 0
    @State private var working = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                ScrollView {
                    VStack(spacing: 16) {
                        scopePicker
                        if let period = WalkPeriod(rawValue: scope) {
                            periodContent(period, width: geo.size.width - 32)
                        } else {
                            dayPicker
                            content(width: geo.size.width - 32)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("تقرير المشي")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } }
            }
            .alert("تعذّر تجهيز ملف PDF", isPresented: $failed) {
                Button("حسنًا", role: .cancel) {}
            } message: {
                Text(gw("حاولي مرة أخرى بعد لحظات.", "حاول مرة أخرى بعد لحظات."))
            }
        }
        .onAppear {
            load()
            if store.demo && Screens.name == "walkreport" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { saveForCI() }
            }
        }
        .onChange(of: back) { _ in load() }
    }

    /// CI: keeps the demo PDF in Documents, where the screenshot script picks it up.
    private func saveForCI() {
        guard loader.state == .ready, let url = WalkReportPDF.write(makeReport()),
              let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let target = docs.appendingPathComponent("walk-report.pdf")
        try? FileManager.default.removeItem(at: target)
        try? FileManager.default.copyItem(at: url, to: target)
        if let month = WalkPeriodPDF.write(makePeriod(.month)) {
            let file = docs.appendingPathComponent("walk-month.pdf")
            try? FileManager.default.removeItem(at: file)
            try? FileManager.default.copyItem(at: month, to: file)
        }
        if let week = WalkPeriodPDF.write(makePeriod(.week)) {
            let file = docs.appendingPathComponent("walk-week.pdf")
            try? FileManager.default.removeItem(at: file)
            try? FileManager.default.copyItem(at: week, to: file)
        }
    }

    private var scopePicker: some View {
        Picker("التقرير", selection: $scope) {
            Text("يوم").tag(0)
            Text("أسبوع").tag(7)
            Text("شهر").tag(30)
        }
        .pickerStyle(.segmented)
    }

    private func makePeriod(_ period: WalkPeriod) -> WalkPeriodReport {
        let log: ActivityLog = store.demo ? ActivityDemo.log : store.d.activity
        let history: [StepHistoryDay] = StepHistory.days(60, counter: counter, log: log)
        let saved: [WalkRecord] = store.demo ? WalkTracker.shared.demoWalks + log.walks : log.walks
        let records = WalkRecords.make(walks: saved, log: log, person: person)
        return WalkPeriodReport(period: period, history: history, walks: saved, person: person,
                                goal: StepGoal.clamp(goal), name: store.d.profile?.name ?? "", records: records)
    }

    private func periodContent(_ period: WalkPeriod, width: CGFloat) -> some View {
        let r = makePeriod(period)
        let t = r.totals
        let scale: CGFloat = max(0.3, min(1, width / WalkPaper.size.width))
        let w: CGFloat = WalkPaper.size.width * scale
        let h: CGFloat = WalkPaper.size.height * scale
        let goalText: String = String(t.goalDays) + " من " + String(r.days.count)
        return VStack(spacing: 16) {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    WalkQuickStat(title: "مجموع الخطوات", value: StepFmt.steps(t.steps), color: Theme.primary)
                    WalkQuickStat(title: "المسافة", value: WalkPaper.km(t.metres) + " كم", color: Theme.fat)
                }
                HStack(spacing: 10) {
                    WalkQuickStat(title: "الحرق الصافي", value: WalkPaper.kcal(t.kcal) + " سعرة", color: Theme.carbs)
                    WalkQuickStat(title: "أيام الهدف", value: goalText, color: Theme.good)
                }
            }
            .card(14)
            VStack(spacing: 10) {
                Button {
                    exportPeriod(r, open: true)
                } label: {
                    HStack(spacing: 8) {
                        if working { ProgressView().tint(.white) }
                        Label("فتح التقرير PDF", systemImage: "doc.richtext")
                    }
                }
                .buttonStyle(FilledButton())
                .disabled(working)
                Button {
                    exportPeriod(r, open: false)
                } label: {
                    Label("حفظ أو مشاركة PDF", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SoftButton())
                .disabled(working)
            }
            ForEach(0..<period.pageCount, id: \.self) { page in
                WalkPeriodPage(r: r, page: page)
                    .scaleEffect(scale, anchor: .top)
                    .frame(width: w, height: h, alignment: .top)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .shadow(color: Color.black.opacity(0.12), radius: 6, y: 2)
                    .onTapGesture { exportPeriod(r, open: true) }
            }
        }
    }

    private func exportPeriod(_ r: WalkPeriodReport, open: Bool) {
        working = true
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 60_000_000)
            let url = WalkPeriodPDF.write(r)
            working = false
            guard let file = url else {
                failed = true
                return
            }
            if open {
                WalkPDFPreview.show(file)
            } else {
                BackupShare.present([file])
            }
        }
    }

    private var today: Date { Fmt.calendar.startOfDay(for: Date()) }

    private func load() {
        let day = Fmt.addDays(today, -back)
        var demoSteps = 0
        if store.demo {
            demoSteps = counter.week.first(where: { Fmt.dayKey($0.date) == Fmt.dayKey(day) })?.steps ?? 6420
        }
        loader.load(day: day, demo: store.demo, demoSteps: demoSteps)
    }

    private var dayPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(0..<7, id: \.self) { n in
                    let selected: Bool = n == back
                    Button {
                        back = n
                    } label: {
                        Text(WalkReportView.chip(Fmt.addDays(today, -n), back: n))
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .frame(minHeight: 36)
                            .foregroundStyle(selected ? Color.white : Theme.primary)
                            .background(selected ? Theme.primary : Theme.primary.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    static func chip(_ d: Date, back: Int) -> String {
        if back == 0 { return "اليوم" }
        if back == 1 { return "أمس" }
        let day: String = String(Fmt.calendar.component(.day, from: d))
        return Fmt.weekdaysShort[Fmt.weekday(d) - 1] + " " + day
    }

    @ViewBuilder
    private func content(width: CGFloat) -> some View {
        switch loader.state {
        case .idle, .loading:
            VStack(spacing: 10) {
                ProgressView()
                Text(gw("نقرأ مشيكِ من الهاتف دقيقة بدقيقة…", "نقرأ مشيك من الهاتف دقيقة بدقيقة…"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 50)
        case .unavailable:
            Label(gw("لا يمكن قراءة الخطوات. اسمحي للتطبيق بـ «الحركة واللياقة» من إعدادات الهاتف.",
                     "لا يمكن قراءة الخطوات. اسمح للتطبيق بـ «الحركة واللياقة» من إعدادات الهاتف."),
                  systemImage: "figure.walk.circle")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .card()
        case .ready:
            let report = makeReport()
            WalkReportQuick(r: report)
            actions(report)
            preview(report, width: width)
        }
    }

    private func makeReport() -> WalkReport {
        let log: ActivityLog = store.demo ? ActivityDemo.log : store.d.activity
        let key = Fmt.dayKey(loader.day)
        let history = StepHistory.days(14, counter: counter, log: log).filter { $0.date <= loader.day }
        let saved: [WalkRecord] = store.demo ? WalkTracker.shared.demoWalks + log.walks : log.walks
        let walks = saved.filter { Fmt.dayKey($0.start) == key }.sorted { $0.start < $1.start }
        return WalkReport(day: loader.day, name: store.d.profile?.name ?? "", person: person,
                          goal: StepGoal.clamp(goal), addToNeed: addToNeed, slots: loader.slots,
                          firstStep: loader.firstStep, lastStep: loader.lastStep, walks: walks, history: history,
                          detected: loader.detected)
    }

    private func actions(_ r: WalkReport) -> some View {
        VStack(spacing: 10) {
            Button {
                export(r, open: true)
            } label: {
                HStack(spacing: 8) {
                    if working { ProgressView().tint(.white) }
                    Label("فتح التقرير PDF", systemImage: "doc.richtext")
                }
            }
            .buttonStyle(FilledButton())
            .disabled(working)
            Button {
                export(r, open: false)
            } label: {
                Label("حفظ أو مشاركة PDF", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(SoftButton())
            .disabled(working)
        }
    }

    private func export(_ r: WalkReport, open: Bool) {
        working = true
        Task { @MainActor in
            // let the spinner show before the pages are drawn
            try? await Task.sleep(nanoseconds: 60_000_000)
            let url = WalkReportPDF.write(r)
            working = false
            guard let file = url else {
                failed = true
                return
            }
            if open {
                WalkPDFPreview.show(file)
            } else {
                BackupShare.present([file])
            }
        }
    }

    private func preview(_ r: WalkReport, width: CGFloat) -> some View {
        let scale: CGFloat = max(0.3, min(1, width / WalkPaper.size.width))
        let w: CGFloat = WalkPaper.size.width * scale
        let h: CGFloat = WalkPaper.size.height * scale
        return VStack(spacing: 14) {
            Text("صفحات التقرير")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(0..<WalkPaper.pageCount, id: \.self) { page in
                WalkReportPage(report: r, page: page)
                    .scaleEffect(scale, anchor: .top)
                    .frame(width: w, height: h, alignment: .top)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .shadow(color: Color.black.opacity(0.12), radius: 6, y: 2)
                    .onTapGesture { export(r, open: true) }
            }
        }
    }
}

/// The main numbers, large, above the pages.
private struct WalkReportQuick: View {
    let r: WalkReport

    var body: some View {
        let first: String = r.firstStep.map { WalkFmt.time($0) } ?? "—"
        let last: String = r.lastStep.map { WalkFmt.time($0) } ?? "—"
        let speed: String = WalkPaper.speedText(r.kmh)
        let burn: String = WalkPaper.kcal(r.kcal) + " سعرة"
        let km: String = WalkPaper.km(r.metres) + " كم"
        let added: String = r.addToNeed && r.added > 0 ? "+" + WalkPaper.kcal(r.added) + " سعرة" : "—"
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                WalkQuickStat(title: "الخطوات", value: StepFmt.steps(r.steps), color: Theme.primary)
                WalkQuickStat(title: "المسافة", value: km, color: Theme.fat)
            }
            HStack(spacing: 10) {
                WalkQuickStat(title: "الحرق الصافي", value: burn, color: Theme.carbs)
                WalkQuickStat(title: "وقت المشي الفعلي", value: WalkFmt.duration(r.seconds), color: Theme.water)
            }
            HStack(spacing: 10) {
                WalkQuickStat(title: "متوسط السرعة", value: speed, color: WalkPaper.paceColor(r.kmh.map { WalkPace.of(kmh: $0) }))
                WalkQuickStat(title: "أُضيف لاحتياجك", value: added, color: Theme.primary)
            }
            HStack(spacing: 10) {
                WalkQuickStat(title: "أول خطوة", value: first, color: Theme.good)
                WalkQuickStat(title: "آخر خطوة", value: last, color: Theme.primary)
            }
        }
        .card(14)
    }
}

private struct WalkQuickStat: View {
    let title: String
    let value: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.bold())
                .foregroundStyle(color)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
