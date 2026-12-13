import SwiftUI
import Charts

struct ProfileView: View {
    @EnvironmentObject var store: Store
    @State private var editing = false
    @State private var addingWeight = false
    @State private var confirmReset = false
    @State private var confirmPlan = false
    @State private var confirmWorkouts = false

    var body: some View {
        NavigationStack {
            List {
                if let p = store.d.profile, let t = store.targets {
                    Section {
                        ProfileHeader(profile: p)
                        Button { editing = true } label: { Label("تعديل بياناتي", systemImage: "pencil") }
                    }
                    Section {
                        TargetsView(targets: t, profile: p)
                    } header: {
                        Text("احتياجك اليومي")
                    } footer: {
                        Text("محسوب بمعادلة Mifflin-St Jeor حسب وزنك وطولك وعمرك ونشاطك. أي سعرات تحددها المدربة تتقدم على الحساب.")
                    }
                    Section("تقدم الوزن") {
                        WeightChart(entries: store.d.weights, goal: p.goalWeight)
                            .padding(.vertical, 8)
                        Button { addingWeight = true } label: { Label("تسجيل الوزن", systemImage: "scalemass.fill") }
                        ForEach(Array(store.d.weights.suffix(6).reversed())) { w in
                            HStack {
                                Text(Fmt.date(w.day).map(Fmt.longDate) ?? w.day)
                                Spacer()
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
                        RemindersSection()
                    } header: {
                        Text("التذكيرات")
                    }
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
            .navigationTitle("حسابي")
            .sheet(isPresented: $editing) { ProfileEditor() }
            .sheet(isPresented: $addingWeight) { WeightSheet() }
            .confirmationDialog("مسح كل البيانات؟", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("مسح كل شيء", role: .destructive) { store.resetAll() }
            } message: {
                Text("ينمسح سجل الأكل والوزن والتمارين، وترجعين لشاشة البداية.")
            }
            .confirmationDialog("استرجاع الجدول الغذائي الأصلي؟", isPresented: $confirmPlan, titleVisibility: .visible) {
                Button("استرجاع", role: .destructive) { store.resetPlan() }
            }
            .confirmationDialog("استرجاع برامج التمرين الأصلية؟", isPresented: $confirmWorkouts, titleVisibility: .visible) {
                Button("استرجاع", role: .destructive) { store.resetWorkouts() }
            } message: {
                Text("ترجع التمارين والأيام والفيديوهات مثل ما كانت. سجل الأوزان يبقى.")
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
                macro("كارب", targets.carbs, Theme.carbs)
                macro("دهون", targets.fat, Theme.fat)
            }
            VStack(spacing: 10) {
                row("الحرق وقت الراحة (BMR)", Fmt.n(targets.bmr) + " سعرة")
                row("الحرق اليومي مع النشاط", Fmt.n(targets.tdee) + " سعرة")
                row("مؤشر كتلة الجسم", Fmt.n(targets.bmi, digits: 1) + " · " + Nutrition.bmiLabel(targets.bmi))
                row("الماء", Fmt.n(targets.water / 1000, digits: 1) + " لتر باليوم")
                if abs(targets.weeklyChange) >= 0.05 {
                    row(targets.weeklyChange < 0 ? "النزول المتوقع" : "الزيادة المتوقعة",
                        "حوالي " + Fmt.n(abs(targets.weeklyChange), digits: 1) + " كغ بالأسبوع")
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
            Text("سعرة باليوم").font(.headline).foregroundStyle(.secondary)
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
                Text(change <= 0 ? "نزلتِ " + Fmt.n(-change, digits: 1) + " كغ منذ البداية"
                                 : "زدتِ " + Fmt.n(change, digits: 1) + " كغ منذ البداية")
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
            Text("سجّلي وزنك مرة بالأسبوع، نفس اليوم ونفس الوقت، عشان يطلع لك رسم تقدمك هنا.")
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
        Toggle(isOn: binding(\.workout)) {
            Label("تذكير بأيام التمرين", systemImage: "dumbbell.fill")
        }
        if store.d.reminders.workout {
            DatePicker("وقت التذكير", selection: timeBinding, displayedComponents: .hourAndMinute)
        }
        if denied {
            Text("الإشعارات مقفلة. فعّليها من الإعدادات ← رشاقة ← الإشعارات.")
                .font(.footnote)
                .foregroundStyle(Theme.carbs)
        }
    }

    private func binding(_ key: WritableKeyPath<Reminders, Bool>) -> Binding<Bool> {
        Binding(
            get: { store.d.reminders[keyPath: key] },
            set: { on in
                if on {
                    Notifier.requestAuth { ok in
                        denied = !ok
                        if ok { store.d.reminders[keyPath: key] = true }
                    }
                } else {
                    store.d.reminders[keyPath: key] = false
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
                    Text("كيلوغرام. أفضل وقت: الصبح بعد الحمام وقبل الفطور.")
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
                        LabeledRow(title: "السعرات باليوم") {
                            NumberField(placeholder: "1500", value: $coachKcal, digits: 0)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                } footer: {
                    Text("لو المدربة حددت لك رقم، فعّلي هذا الخيار والتطبيق يمشي عليه بدل الحساب.")
                }
                Section {
                    let t = Nutrition.targets(edited)
                    HStack {
                        Text("احتياجك الجديد")
                        Spacer()
                        Text(Fmt.n(t.kcal) + " سعرة").font(.headline).foregroundStyle(Theme.primary)
                    }
                } footer: {
                    Text("كميات الجدول الغذائي تتعدل تلقائياً على الرقم الجديد.")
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
                coachKcal = current.customKcal ?? Nutrition.targets(current).kcal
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
