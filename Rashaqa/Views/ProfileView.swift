import SwiftUI
import Charts

struct ProfileView: View {
    @EnvironmentObject var store: Store
    @State private var editing = false
    @State private var addingWeight = false
    @State private var addingMeasure = false
    @State private var confirmReset = false
    @State private var confirmPlan = false
    @State private var confirmWorkouts = false

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    if let p = store.d.profile, let t = store.targets {
                        // grouped: a List block may hold at most 10 views on iOS 16
                        Group {
                            Section {
                                ProfileHeader(profile: p)
                                Button { editing = true } label: { Label("تعديل بياناتي", systemImage: "pencil") }
                            }
                            Section { GuideRow() }
                            Section { WidgetsGalleryRow() }
                            SubscriptionSection()
                            CloudAccountSection(cloud: CloudSync.shared)
                            BackupSection()
                            AppLockSection()
                            CoachSection()
                        }
                        Section {
                            TargetsView(targets: t, profile: p)
                        } header: {
                            Text("احتياجك اليومي")
                        } footer: {
                            Text(gw("محسوب بمعادلة Mifflin-St Jeor وفق وزنكِ وطولكِ وعمركِ ونشاطكِ. أي سعرات تحددها المدربة تُقدَّم على الحساب.", "محسوب بمعادلة Mifflin-St Jeor وفق وزنك وطولك وعمرك ونشاطك. أي سعرات تحددها المدربة تُقدَّم على الحساب."))
                        }
                        Group {
                            GoalPaceSection()
                            CheckInSettingsSection()
                            CycleSection()
                        }
                        Section("تقدم الوزن") {
                            WeightChart(entries: store.d.weights, goal: p.goalWeight)
                                .padding(.vertical, 8)
                            Button { addingWeight = true } label: { Label("تسجيل الوزن", systemImage: "scalemass.fill") }
                            ForEach(Array(store.d.weights.suffix(6).reversed())) { w in
                                HStack {
                                    Text(Fmt.date(w.day).map(Fmt.longDate) ?? w.day)
                                    Spacer()
                                    CycleWeightMark(day: w.day)
                                    Text(Fmt.n(w.kg, digits: 1) + " كغ").monospacedDigit().foregroundStyle(.secondary)
                                }
                                .swipeActions {
                                    Button(role: .destructive) { store.d.weights.removeAll { $0.id == w.id } } label: {
                                        Label("حذف", systemImage: "trash")
                                    }
                                }
                            }
                        }
                        Section {
                            BodyMeasurementsCard(gaining: p.goal == .gain)
                                .id("body")
                            Button { addingMeasure = true } label: { Label("تسجيل القياسات", systemImage: "ruler.fill") }
                            ForEach(Array(store.d.measurements.suffix(4).reversed())) { m in
                                MeasurementRow(m: m)
                                    .swipeActions {
                                        Button(role: .destructive) { store.d.measurements.removeAll { $0.id == m.id } } label: {
                                            Label("حذف", systemImage: "trash")
                                        }
                                    }
                            }
                        } header: {
                            Text("قياسات الجسم")
                        } footer: {
                            Text(gw("الوزن وحده لا يُظهر شكل الجسم. قيسي كل أسبوعين صباحًا قبل الأكل: الخصر من أضيق نقطة، والأرداف والفخذ والذراع من أعرض نقطة.", "الوزن وحده لا يُظهر شكل الجسم. قس كل أسبوعين صباحًا قبل الأكل: الخصر من أضيق نقطة، والأرداف والفخذ والذراع من أعرض نقطة."))
                        }
                        Group {
                            BodyFatSection()
                            MeasureGoalsSection()
                            Section {
                                WeeklyReportRow()
                                AwardsRow()
                                MonthlyReportRow()
                            }
                            ProgressPhotosSection()
                            SleepSection()
                        }
                        Section {
                            RemindersSection()
                        } header: {
                            Text("التذكيرات")
                        }
                        Group {
                        Section("الجدول والتمارين") {
                            Button { store.scalePlan(to: t.kcal) } label: {
                                Label("ضبط كميات الجدول الغذائي على " + Fmt.n(t.kcal) + " سعرة", systemImage: "scalemass")
                            }
                            Button { confirmPlan = true } label: {
                                Label("استرجاع الجدول الغذائي الأصلي", systemImage: "arrow.counterclockwise")
                            }
                            Button { confirmWorkouts = true } label: {
                                Label("استرجاع برامج التمرين الأصلية", systemImage: "arrow.counterclockwise")
                            }
                        }
                        Section {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("رشاقة").font(.headline)
                                Text("النسخة " + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"))
                                    .font(.caption).foregroundStyle(.secondary)
                                Text("الأرقام إرشادية ولا تغني عن استشارة الطبيب أو أخصائي التغذية، خصوصاً مع الحمل أو الرضاعة أو أي حالة صحية.")
                                    .font(.caption).foregroundStyle(.secondary)
                                Text("بيانات منتجات السوبرماركت من Open Food Facts، برخصة Open Database License (ODbL).")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                        Section {
                            Button(role: .destructive) { confirmReset = true } label: {
                                Label("مسح كل البيانات والبدء من جديد", systemImage: "trash")
                            }
                        }
                        }
                    }
                }
                .onAppear {
                    if Screens.take("body") {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { proxy.scrollTo("body", anchor: .top) }
                    }
                    if Screens.take("account") {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { proxy.scrollTo("account", anchor: .top) }
                    }
                    if Screens.take("backup") {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { proxy.scrollTo("backup", anchor: .top) }
                    }
                    ProfileExtrasScreens.scroll(proxy)
                    if Screens.take("goal") {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { proxy.scrollTo("goal", anchor: .top) }
                    }
                    if Screens.take("reminders") {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { proxy.scrollTo("reminders", anchor: .top) }
                    }
                }
            }
            .navigationTitle("حسابي")
            .modifier(ProgressPhotosScreens())
            .modifier(GuideScreens())
            .sheet(isPresented: $editing) { ProfileEditor() }
            .sheet(isPresented: $addingWeight) { WeightSheet() }
            .sheet(isPresented: $addingMeasure) { MeasurementSheet() }
            .modifier(CloudPresenter(cloud: CloudSync.shared))
            .modifier(WeeklyReportScreenHook())
            .modifier(WidgetsGalleryScreenHook())
            .confirmationDialog("مسح كل البيانات؟", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("مسح كل شيء", role: .destructive) { store.resetAll() }
            } message: {
                Text(gw("سيُحذف سجل الأكل والوزن والتمارين، وتعودين إلى شاشة البداية.", "سيُحذف سجل الأكل والوزن والتمارين، وتعود إلى شاشة البداية."))
            }
            .confirmationDialog("استرجاع الجدول الغذائي الأصلي؟", isPresented: $confirmPlan, titleVisibility: .visible) {
                Button("استرجاع", role: .destructive) { store.resetPlan() }
            }
            .confirmationDialog("استرجاع برامج التمرين الأصلية؟", isPresented: $confirmWorkouts, titleVisibility: .visible) {
                Button("استرجاع", role: .destructive) { store.resetWorkouts() }
            } message: {
                Text("تعود التمارين والأيام والفيديوهات كما كانت، ويبقى سجل الأوزان.")
            }
        }
    }
}

private struct ProfileHeader: View {
    let profile: Profile

    var body: some View {
        HStack(spacing: 14) {
            Text(String(profile.name.trimmingCharacters(in: .whitespaces).first ?? "ر"))
                .font(.title.bold())
                .foregroundStyle(.white)
                .frame(width: 60, height: 60)
                .background(Theme.hero, in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(profile.name.isEmpty ? "حسابي" : profile.name).font(.title3.bold())
                Text([Fmt.int(profile.age) + " سنة", Fmt.n(profile.height) + " سم", Fmt.n(profile.weight, digits: 1) + " كغ"].joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(.secondary)
                Text(profile.goal.title + " · الهدف " + Fmt.n(profile.goalWeight, digits: 1) + " كغ")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.primary)
            }
        }
        .padding(.vertical, 6)
    }
}

struct TargetsView: View {
    let targets: Targets
    let profile: Profile
    var showHeadline = true

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if showHeadline {
                headline
            }
            HStack(spacing: 10) {
                macro("بروتين", targets.protein, Theme.protein)
                macro("نشويات", targets.carbs, Theme.carbs)
                macro("دهون", targets.fat, Theme.fat)
            }
            VStack(spacing: 10) {
                row("الحرق أثناء الراحة (BMR)", Fmt.n(targets.bmr) + " سعرة")
                row("الحرق اليومي مع النشاط", Fmt.n(targets.tdee) + " سعرة")
                row("مؤشر كتلة الجسم", Fmt.n(targets.bmi, digits: 1) + " · " + Nutrition.bmiLabel(targets.bmi))
                row("الماء", Fmt.n(targets.water / 1000, digits: 1) + " لتر يوميًا")
                if abs(targets.weeklyChange) >= 0.05 {
                    row(targets.weeklyChange < 0 ? "الانخفاض المتوقع" : "الزيادة المتوقعة",
                        "نحو " + Fmt.n(abs(targets.weeklyChange), digits: 1) + " كغ أسبوعيًا")
                }
            }
        }
        .padding(.vertical, 6)
    }

    private var headline: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(Fmt.n(targets.kcal))
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.primary)
                .monospacedDigit()
            Text("سعرة في اليوم").font(.headline).foregroundStyle(.secondary)
            if profile.customKcal != nil {
                Text("من المدربة")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Theme.soft, in: Capsule())
                    .foregroundStyle(Theme.primary)
            }
        }
    }

    private func macro(_ title: String, _ grams: Double, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(Fmt.n(grams) + " غ").font(.title3.bold()).foregroundStyle(color).monospacedDigit()
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 58)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.subheadline)
            Spacer()
            Text(value).font(.subheadline.weight(.semibold)).monospacedDigit()
        }
    }
}

struct WeightChart: View {
    let entries: [WeightEntry]
    var goal: Double?

    private struct Point: Identifiable {
        let id: Int
        let date: Date
        let kg: Double
    }

    var body: some View {
        let points: [Point] = entries.enumerated().compactMap { i, e in
            Fmt.date(e.day).map { Point(id: i, date: $0, kg: e.kg) }
        }
        if points.count >= 2 {
            let values = points.map { $0.kg } + (goal.map { [$0] } ?? [])
            let lo = (values.min() ?? 50) - 1
            let hi = (values.max() ?? 80) + 1
            let change = points.last!.kg - points.first!.kg
            VStack(alignment: .leading, spacing: 8) {
                Text(change <= 0 ? gw("خسرتِ ", "خسرت ") + Fmt.n(-change, digits: 1) + " كغ منذ البداية"
                                 : gw("زدتِ ", "زدت ") + Fmt.n(change, digits: 1) + " كغ منذ البداية")
                    .font(.headline)
                    .foregroundStyle(change <= 0 ? Theme.good : Theme.carbs)
                Chart {
                    ForEach(points) { pt in
                        AreaMark(x: .value("التاريخ", pt.date), yStart: .value("", lo), yEnd: .value("الوزن", pt.kg))
                            .foregroundStyle(LinearGradient(colors: [Theme.primary.opacity(0.25), Theme.primary.opacity(0.02)],
                                                            startPoint: .top, endPoint: .bottom))
                            .interpolationMethod(.catmullRom)
                        LineMark(x: .value("التاريخ", pt.date), y: .value("الوزن", pt.kg))
                            .foregroundStyle(Theme.primary)
                            .interpolationMethod(.catmullRom)
                            .lineStyle(StrokeStyle(lineWidth: 3))
                        PointMark(x: .value("التاريخ", pt.date), y: .value("الوزن", pt.kg))
                            .foregroundStyle(Theme.primary)
                    }
                    if let goal {
                        RuleMark(y: .value("الهدف", goal))
                            .foregroundStyle(Theme.good)
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                            .annotation(position: .top, alignment: .leading) {
                                Text("الهدف " + Fmt.n(goal, digits: 1))
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Theme.good)
                            }
                    }
                }
                .chartYScale(domain: lo...hi)
                .frame(height: 190)
                .environment(\.layoutDirection, .leftToRight)
            }
        } else {
            Text(gw("سجّلي وزنكِ مرة في الأسبوع، في اليوم نفسه والوقت نفسه، ليظهر لكِ رسم تقدّمكِ هنا.", "سجّل وزنك مرة في الأسبوع، في اليوم نفسه والوقت نفسه، ليظهر لك رسم تقدّمك هنا."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}

private struct RemindersSection: View {
    @EnvironmentObject var store: Store
    @State private var denied = false

    var body: some View {
        Toggle(isOn: binding(\.water)) {
            Label("تذكير الماء كل ساعتين", systemImage: "drop.fill")
        }
        .id("reminders")
        Toggle(isOn: binding(\.workout)) {
            Label("تذكير بأيام التمرين", systemImage: "dumbbell.fill")
        }
        if store.d.reminders.workout {
            DatePicker("وقت التذكير", selection: timeBinding, displayedComponents: .hourAndMinute)
        }
        TimedReminderRows(kind: .breakfast, value: reminder(.breakfast), on: switchFor(.breakfast))
        TimedReminderRows(kind: .lunch, value: reminder(.lunch), on: switchFor(.lunch))
        TimedReminderRows(kind: .dinner, value: reminder(.dinner), on: switchFor(.dinner))
        TimedReminderRows(kind: .weighIn, value: reminder(.weighIn), on: switchFor(.weighIn))
        TimedReminderRows(kind: .protein, value: reminder(.protein), on: switchFor(.protein))
        RamadanSettingsLink()
        if denied {
            Text(gw("الإشعارات معطّلة. فعّليها من الإعدادات ← رشاقة ← الإشعارات.", "الإشعارات معطّلة. فعّلها من الإعدادات ← رشاقة ← الإشعارات."))
                .font(.footnote)
                .foregroundStyle(Theme.carbs)
        }
    }

    private func binding(_ key: WritableKeyPath<Reminders, Bool>) -> Binding<Bool> {
        permissioned(get: { store.d.reminders[keyPath: key] },
                     set: { on in store.d.reminders[keyPath: key] = on })
    }

    /// The switch of a meal, weigh-in or protein reminder.
    private func switchFor(_ kind: ReminderKind) -> Binding<Bool> {
        permissioned(get: { store.d.reminders[kind].on },
                     set: { on in store.d.reminders[kind].on = on })
    }

    private func reminder(_ kind: ReminderKind) -> Binding<TimedReminder> {
        Binding(get: { store.d.reminders[kind] },
                set: { r in store.d.reminders[kind] = r })
    }

    /// Turning a reminder on first asks for notification permission.
    private func permissioned(get: @escaping () -> Bool, set: @escaping (Bool) -> Void) -> Binding<Bool> {
        Binding(
            get: get,
            set: { on in
                if on {
                    Notifier.requestAuth { ok in
                        denied = !ok
                        if ok { set(true) }
                    }
                } else {
                    set(false)
                }
            }
        )
    }

    private var timeBinding: Binding<Date> {
        Binding(
            get: {
                Fmt.calendar.date(bySettingHour: store.d.reminders.hour, minute: store.d.reminders.minute, second: 0, of: Date()) ?? Date()
            },
            set: { d in
                let c = Fmt.calendar.dateComponents([.hour, .minute], from: d)
                store.d.reminders.hour = c.hour ?? 17
                store.d.reminders.minute = c.minute ?? 0
            }
        )
    }
}

private struct WeightSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var kg = 0.0
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NumberField(placeholder: "0", value: $kg)
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .padding(.vertical, 8)
                } footer: {
                    Text("كيلوغرام. أفضل وقت: الصباح بعد دخول الحمّام وقبل الفطور.")
                }
                Section {
                    DatePicker("التاريخ", selection: $date, in: ...Date(), displayedComponents: .date)
                }
            }
            .navigationTitle("تسجيل الوزن")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        store.addWeight(kg, day: Fmt.dayKey(date))
                        dismiss()
                    }
                    .disabled(kg < 25 || kg > 300)
                }
            }
            .onAppear { if kg == 0 { kg = store.d.weights.last?.kg ?? store.d.profile?.weight ?? 60 } }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Body measurements

private struct BodyMeasurementsCard: View {
    @EnvironmentObject var store: Store
    /// When gaining, hips, thighs and arms going up is the good direction.
    let gaining: Bool

    var body: some View {
        if store.d.measurements.isEmpty {
            Text(gw("لم تسجّلي أي قياسات بعد. سجّلي أول قياس لتري التغيّر مع الوقت.", "لم تسجّل أي قياسات بعد. سجّل أول قياس لترى التغيّر مع الوقت."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.vertical, 4)
        } else {
            VStack(spacing: 12) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    tile("الخصر", \.waist, upIsGood: false)
                    tile("الأرداف", \.hips, upIsGood: gaining)
                    tile("الفخذ", \.thigh, upIsGood: gaining)
                    tile("الذراع", \.arm, upIsGood: gaining)
                }
                if let now = store.latestMeasurement({ $0.waistToHip }) {
                    let first = store.firstMeasurement({ $0.waistToHip }) ?? now
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("نسبة الخصر إلى الأرداف").font(.subheadline.weight(.semibold))
                            Text("كلما صغُرت، بدا الخصر أنحف والأرداف أبرز.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(Fmt.n(now, digits: 2)).font(.title3.bold()).monospacedDigit()
                            if abs(now - first) >= 0.005 {
                                Text((now < first ? "أقل بـ " : "أعلى بـ ") + Fmt.n(abs(now - first), digits: 2))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(now < first ? Theme.good : Theme.carbs)
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 6)
        }
    }

    private func tile(_ title: String, _ key: KeyPath<BodyMeasurement, Double?>, upIsGood: Bool) -> some View {
        let now = store.latestMeasurement({ $0[keyPath: key] })
        let first = store.firstMeasurement({ $0[keyPath: key] })
        let change = (now ?? 0) - (first ?? 0)
        return VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(now.map { Fmt.n($0, digits: 1) + " سم" } ?? "—")
                .font(.headline)
                .monospacedDigit()
            if now != nil, abs(change) >= 0.1 {
                Text((change > 0 ? "زاد " : "نقص ") + Fmt.n(abs(change), digits: 1) + " سم")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle((change > 0) == upIsGood ? Theme.good : Theme.carbs)
            } else {
                Text(now == nil ? "لم يُسجَّل" : "من أول قياس")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct MeasurementRow: View {
    let m: BodyMeasurement

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(Fmt.date(m.day).map(Fmt.longDate) ?? m.day).font(.subheadline)
            Text(parts.joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    private var parts: [String] {
        var out: [String] = []
        if let v = m.waist { out.append("خصر " + Fmt.n(v, digits: 1)) }
        if let v = m.hips { out.append("أرداف " + Fmt.n(v, digits: 1)) }
        if let v = m.thigh { out.append("فخذ " + Fmt.n(v, digits: 1)) }
        if let v = m.arm { out.append("ذراع " + Fmt.n(v, digits: 1)) }
        if let v = m.neck { out.append("رقبة " + Fmt.n(v, digits: 1)) }
        return out
    }
}

private struct MeasurementSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var waist = 0.0
    @State private var hips = 0.0
    @State private var thigh = 0.0
    @State private var arm = 0.0
    @State private var neck = 0.0
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    row("الخصر", "أضيق نقطة، فوق السرة", $waist, last: store.latestMeasurement({ $0.waist }))
                    row("الأرداف", "أعرض نقطة", $hips, last: store.latestMeasurement({ $0.hips }))
                    row("الفخذ", "أعرض نقطة، رِجل واحدة", $thigh, last: store.latestMeasurement({ $0.thigh }))
                    row("الذراع", "منتصف الذراع، يد واحدة", $arm, last: store.latestMeasurement({ $0.arm }))
                    NeckField(value: $neck, last: store.latestMeasurement({ $0.neck }))
                } footer: {
                    Text(gw("بالسنتيمتر. اجعلي شريط القياس ملاصقًا للجلد دون شدّه، وقيسي دائمًا في المكان نفسه.", "بالسنتيمتر. اجعل شريط القياس ملاصقًا للجلد دون شدّه، وقس دائمًا في المكان نفسه."))
                }
                Section {
                    DatePicker("التاريخ", selection: $date, in: ...Date(), displayedComponents: .date)
                }
            }
            .navigationTitle("تسجيل القياسات")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        store.addMeasurement(BodyMeasurement(day: Fmt.dayKey(date), waist: value(waist),
                                                             hips: value(hips), thigh: value(thigh), arm: value(arm), neck: value(neck)))
                        dismiss()
                    }
                    .disabled([waist, hips, thigh, arm, neck].allSatisfy { value($0) == nil })
                }
            }
        }
    }

    /// Anything outside a body's range counts as not measured.
    private func value(_ v: Double) -> Double? { v >= 10 && v <= 250 ? v : nil }

    private func row(_ title: String, _ hint: String, _ value: Binding<Double>, last: Double?) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(hint).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            NumberField(placeholder: last.map { Fmt.n($0, digits: 1) } ?? "سم", value: value)
                .multilineTextAlignment(.center)
                .frame(width: 80)
                .padding(.vertical, 6)
                .background(Theme.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }
}

// MARK: - Edit profile

struct ProfileEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var p = Profile()
    @State private var coach = false
    @State private var coachKcal = 1500.0
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                ProfileFields(p: $p)
                Section {
                    Toggle("سعرات محددة من المدربة", isOn: $coach)
                    if coach {
                        LabeledRow(title: "السعرات اليومية") {
                            NumberField(placeholder: "1500", value: $coachKcal, digits: 0)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                } footer: {
                    Text(gw("إذا حددت لكِ المدربة رقمًا، ففعّلي هذا الخيار ليعتمده التطبيق بدلًا من الحساب.", "إذا حددت لك المدربة رقمًا، ففعّل هذا الخيار ليعتمده التطبيق بدلًا من الحساب."))
                }
                Section {
                    let t = store.adjustedTargets(edited)
                    HStack {
                        Text("احتياجك الجديد")
                        Spacer()
                        Text(Fmt.n(t.kcal) + " سعرة").font(.headline).foregroundStyle(Theme.primary)
                    }
                } footer: {
                    Text("تُعدَّل كميات الجدول الغذائي تلقائيًا وفق الرقم الجديد.")
                }
            }
            .navigationTitle("بياناتي")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        store.updateProfile(edited)
                        dismiss()
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("تم") { hideKeyboard() }
                }
            }
            .onAppear {
                guard !loaded, let current = store.d.profile else { return }
                loaded = true
                p = current
                coach = current.customKcal != nil
                coachKcal = current.customKcal ?? store.adjustedTargets(current).kcal
            }
        }
    }

    private var edited: Profile {
        var x = p
        x.customKcal = coach && coachKcal >= 800 ? coachKcal : nil
        return x
    }
}

/// Fields shared by the profile editor.
struct ProfileFields: View {
    @Binding var p: Profile

    var body: some View {
        Section("عنّي") {
            TextField("الاسم", text: $p.name)
            Picker("الجنس", selection: $p.sex) {
                ForEach(Sex.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            Stepper(value: $p.age, in: 12...90) { Text("العمر: " + Fmt.int(p.age) + " سنة") }
            LabeledRow(title: "الطول (سم)") { NumberField(placeholder: "160", value: $p.height, digits: 0).multilineTextAlignment(.trailing) }
            LabeledRow(title: "الوزن (كغ)") { NumberField(placeholder: "65", value: $p.weight).multilineTextAlignment(.trailing) }
            LabeledRow(title: "الوزن المستهدف (كغ)") { NumberField(placeholder: "60", value: $p.goalWeight).multilineTextAlignment(.trailing) }
        }
        Section("النشاط والهدف") {
            Picker("مستوى النشاط", selection: $p.activity) {
                ForEach(Activity.allCases) { Text($0.title + " · " + $0.detail).tag($0) }
            }
            Picker("الهدف", selection: $p.goal) {
                ForEach(Goal.allCases) { Text($0.title).tag($0) }
            }
        }
    }
}
