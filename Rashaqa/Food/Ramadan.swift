import SwiftUI

// MARK: - Dates

/// Ramadan dates from the Umm al-Qura calendar (the calendar used in the Gulf). The real start
/// follows the moon sighting, so she can move the dates by a day in the settings.
enum RamadanCalendar {
    static var islamic: Calendar {
        var c = Calendar(identifier: .islamicUmmAlQura)
        c.timeZone = TimeZone.current
        return c
    }

    /// The Ramadan going on now, or the next one.
    static func next(from date: Date = Date()) -> (start: Date, end: Date) {
        let cal = islamic
        let today = Fmt.dayKey(date)
        let year = cal.component(.year, from: date)
        for y in [year, year + 1] {
            guard let start = cal.date(from: DateComponents(year: y, month: 9, day: 1)),
                  let shawwal = cal.date(from: DateComponents(year: y, month: 10, day: 1)) else { continue }
            let end = Fmt.addDays(shawwal, -1)
            if Fmt.dayKey(end) >= today { return (start, end) }
        }
        return (date, Fmt.addDays(date, 29))
    }

    /// "اليوم 5 من رمضان" counting from her start date; nil outside Ramadan.
    static func dayNumber(_ r: RamadanSettings, on date: Date = Date()) -> Int? {
        guard r.isActive(date), let s = Fmt.date(r.range.start) else { return nil }
        let from = Fmt.calendar.startOfDay(for: s)
        let to = Fmt.calendar.startOfDay(for: date)
        guard let n = Fmt.calendar.dateComponents([.day], from: from, to: to).day else { return nil }
        return n + 1
    }

    static func time(_ hour: Int, _ minute: Int) -> String {
        String(format: "%02d:%02d", hour, minute)
    }
}

// MARK: - Today card

/// The Ramadan card on the Today tab: iftar and suhoor times, the calorie and protein split,
/// water and training tips. Shown only while Ramadan mode is on (or Ramadan is near).
struct RamadanTodayCard: View {
    @EnvironmentObject var store: Store
    @State private var settings = false

    var body: some View {
        let r = store.d.ramadan
        Group {
            if r.isActive(Date()) {
                activeCard(r)
            } else if let days = r.daysUntilStart(Date()) {
                upcomingCard(days)
            }
        }
        .sheet(isPresented: $settings) { RamadanSettingsView(inSheet: true) }
        .onAppear {
            if Screens.take("ramadansettings") { settings = true }
        }
    }

    private func activeCard(_ r: RamadanSettings) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            header(r)
            HStack(spacing: 10) {
                RamadanTime(title: "الإفطار", time: RamadanCalendar.time(r.iftarHour, r.iftarMinute), icon: "sunset.fill")
                RamadanTime(title: "السحور", time: RamadanCalendar.time(r.suhoorHour, r.suhoorMinute), icon: "moon.stars.fill")
            }
            RamadanSplitView()
            VStack(alignment: .leading, spacing: 8) {
                RamadanTip(icon: "drop.fill", color: Theme.water, text: RamadanText.water(store.water(Fmt.dayKey(Date()))))
                RamadanTip(icon: "sunset.fill", color: Theme.carbs, text: RamadanText.iftar)
                RamadanTip(icon: "moon.stars.fill", color: Theme.primary, text: RamadanText.suhoor)
                RamadanTip(icon: "dumbbell.fill", color: Theme.good, text: RamadanText.workout)
            }
        }
        .card()
    }

    private func header(_ r: RamadanSettings) -> some View {
        HStack {
            Label("رمضان كريم", systemImage: "moon.haze.fill")
                .font(.headline)
                .foregroundStyle(Theme.primary)
            if let n = RamadanCalendar.dayNumber(r) {
                Text("· اليوم " + Fmt.int(n))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button { settings = true } label: { Image(systemName: "gearshape") }
                .buttonStyle(.borderless)
        }
    }

    private func upcomingCard(_ days: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("رمضان بعد " + Fmt.int(days) + (days > 10 ? " يومًا" : (days > 2 ? " أيام" : " يوم")),
                      systemImage: "moon.haze.fill")
                    .font(.headline)
                    .foregroundStyle(Theme.primary)
                Spacer()
                Button { settings = true } label: { Image(systemName: "gearshape") }
                    .buttonStyle(.borderless)
            }
            Text(gw("سيتغيّر جدولكِ تلقائيًا في أول يوم: أسماء الوجبات، وتوزيع السعرات على الإفطار والسحور، وتذكير الماء في الليل.",
                    "سيتغيّر جدولك تلقائيًا في أول يوم: أسماء الوجبات، وتوزيع السعرات على الإفطار والسحور، وتذكير الماء في الليل."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .card()
    }
}

private struct RamadanTime: View {
    let title: String
    let time: String
    let icon: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).foregroundStyle(Theme.primary)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(time).font(.headline).monospacedDigit()
                    .environment(\.layoutDirection, .leftToRight)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(Theme.soft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// The day's calories and protein split over the Ramadan meals.
struct RamadanSplitView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        let t = store.targets
        let kcal = t?.kcal ?? 2000
        let protein = t?.protein ?? 100
        VStack(alignment: .leading, spacing: 8) {
            Text("توزيع اليوم").font(.subheadline.weight(.semibold))
            ForEach([Meal.breakfast, .lunch, .snack, .dinner]) { m in
                HStack(spacing: 8) {
                    Image(systemName: m.ramadanIcon)
                        .font(.caption)
                        .foregroundStyle(Theme.primary)
                        .frame(width: 18)
                    Text(m.ramadanTitle).font(.subheadline)
                    Spacer(minLength: 6)
                    Text(Fmt.n((kcal * m.ramadanShare.kcal / 10).rounded() * 10) + " سعرة")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                    Text("· " + Fmt.n(protein * m.ramadanShare.protein) + " غ بروتين")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
    }
}

private struct RamadanTip: View {
    let icon: String
    let color: Color
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(color)
                .frame(width: 18)
                .padding(.top, 3)
            Text(text).font(.subheadline)
        }
    }
}

enum RamadanText {
    static func water(_ ml: Int) -> String {
        let cups = ml / 250
        return gw("الماء: 8 أكواب بين الإفطار والسحور، كوبان عند الإفطار ثم كوب كل ساعة. شربتِ الليلة ",
                  "الماء: 8 أكواب بين الإفطار والسحور، كوبان عند الإفطار ثم كوب كل ساعة. شربت الليلة ")
            + Fmt.int(cups) + " من 8."
    }

    static var iftar: String {
        gw("الإفطار: ابدئي بتمرتين وماء وشوربة، ثم صلّي المغرب قبل الطبق الرئيسي، واجعلي نصف صحنكِ خضارًا وربعه بروتينًا.",
           "الإفطار: ابدأ بتمرتين وماء وشوربة، ثم صلِّ المغرب قبل الطبق الرئيسي، واجعل نصف صحنك خضارًا وربعه بروتينًا.")
    }

    static var suhoor: String {
        gw("السحور: أخّريه قدر الإمكان، واختاري بروتينًا ونشويات بطيئة: بيض أو زبادي يوناني أو جبن قريش مع شوفان أو خبز بر، وقلّلي الملح.",
           "السحور: أخّره قدر الإمكان، واختر بروتينًا ونشويات بطيئة: بيض أو زبادي يوناني أو جبن قريش مع شوفان أو خبز بر، وقلّل الملح.")
    }

    static var workout: String {
        gw("التمرين: تمرين خفيف قبل الإفطار بـ 45 دقيقة، أو تمرينكِ الكامل بعد الإفطار بساعتين، ثم وجبة فيها بروتين.",
           "التمرين: تمرين خفيف قبل الإفطار بـ 45 دقيقة، أو تمرينك الكامل بعد الإفطار بساعتين، ثم وجبة فيها بروتين.")
    }
}

// MARK: - Settings

/// Ramadan mode: the switch, the dates, iftar and suhoor times, and the water reminders.
struct RamadanSettingsView: View {
    /// true when presented in a sheet (it adds its own navigation bar and a Done button).
    var inSheet = false
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if inSheet {
            NavigationStack {
                form
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } }
                    }
            }
        } else {
            form
        }
    }

    private var form: some View {
        Form {
            Section {
                Toggle(isOn: binding(\.on)) {
                    Label("وضع رمضان", systemImage: "moon.haze.fill")
                }
                .tint(Theme.primary)
            } footer: {
                Text(gw("في رمضان تصبح الوجبات: الإفطار، وبعد صلاة المغرب، ووجبة خفيفة بعد التراويح، والسحور. تبقى أكلاتكِ وسجلّكِ كما هي.",
                        "في رمضان تصبح الوجبات: الإفطار، وبعد صلاة المغرب، ووجبة خفيفة بعد التراويح، والسحور. تبقى أكلاتك وسجلّك كما هي."))
            }
            if store.d.ramadan.on {
                datesSection
                timesSection
                Section {
                    RamadanSplitView()
                } header: {
                    Text("توزيع السعرات والبروتين")
                } footer: {
                    Text(gw("نصف سعرات اليوم تقريبًا بعد المغرب، والثلث في السحور ليمنحكِ الشبع في النهار.",
                            "نصف سعرات اليوم تقريبًا بعد المغرب، والثلث في السحور ليمنحك الشبع في النهار."))
                }
                Section("التمرين في رمضان") {
                    Text(RamadanText.workout).font(.subheadline)
                }
            }
        }
        .navigationTitle("وضع رمضان")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var datesSection: some View {
        let next = RamadanCalendar.next()
        return Section {
            DatePicker("أول يوم", selection: dateBinding(\.start, fallback: next.start), displayedComponents: .date)
            DatePicker("آخر يوم", selection: dateBinding(\.end, fallback: next.end), displayedComponents: .date)
            if store.d.ramadan.start != Fmt.dayKey(next.start) || store.d.ramadan.end != Fmt.dayKey(next.end) {
                Button("حسب تقويم أم القرى") {
                    var r = store.d.ramadan
                    r.start = nil
                    r.end = nil
                    apply(r)
                }
            }
        } header: {
            Text("التاريخ")
        } footer: {
            Text("التواريخ من تقويم أم القرى، وقد تتغيّر يومًا حسب رؤية الهلال.")
        }
    }

    private var timesSection: some View {
        Section {
            DatePicker("الإفطار (المغرب)", selection: timeBinding(hour: \.iftarHour, minute: \.iftarMinute),
                       displayedComponents: .hourAndMinute)
            DatePicker("السحور", selection: timeBinding(hour: \.suhoorHour, minute: \.suhoorMinute),
                       displayedComponents: .hourAndMinute)
            Toggle(isOn: binding(\.moveWater)) {
                Label("تذكير الماء بين الإفطار والسحور", systemImage: "drop.fill")
            }
            .tint(Theme.primary)
        } header: {
            Text("الأوقات")
        } footer: {
            Text(store.d.reminders.water
                 ? "ينتقل تذكير الماء إلى الليل: خمس مرات بين الإفطار والسحور."
                 : gw("فعّلي «تذكير الماء» في حسابي ← التذكيرات ليعمل في الليل.", "فعّل «تذكير الماء» في حسابي ← التذكيرات ليعمل في الليل."))
        }
    }

    private func apply(_ settings: RamadanSettings) {
        var r = settings
        // keep the dates once it is on, so the calendar is not worked out on every screen
        if r.on, r.start == nil || r.end == nil {
            let next = RamadanCalendar.next()
            if r.start == nil { r.start = Fmt.dayKey(next.start) }
            if r.end == nil { r.end = Fmt.dayKey(next.end) }
        }
        store.d.ramadan = r
        FoodNudges.refreshSoon()
    }

    private func binding(_ key: WritableKeyPath<RamadanSettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { store.d.ramadan[keyPath: key] },
            set: { v in
                var r = store.d.ramadan
                r[keyPath: key] = v
                apply(r)
            }
        )
    }

    private func dateBinding(_ key: WritableKeyPath<RamadanSettings, String?>, fallback: Date) -> Binding<Date> {
        Binding(
            get: {
                if let s = store.d.ramadan[keyPath: key], let d = Fmt.date(s) { return d }
                return fallback
            },
            set: { d in
                var r = store.d.ramadan
                r[keyPath: key] = Fmt.dayKey(d)
                apply(r)
            }
        )
    }

    private func timeBinding(hour: WritableKeyPath<RamadanSettings, Int>,
                             minute: WritableKeyPath<RamadanSettings, Int>) -> Binding<Date> {
        Binding(
            get: {
                let r = store.d.ramadan
                return Fmt.calendar.date(bySettingHour: r[keyPath: hour], minute: r[keyPath: minute],
                                         second: 0, of: Date()) ?? Date()
            },
            set: { d in
                let c = Fmt.calendar.dateComponents([.hour, .minute], from: d)
                var r = store.d.ramadan
                r[keyPath: hour] = c.hour ?? 0
                r[keyPath: minute] = c.minute ?? 0
                apply(r)
            }
        )
    }
}

/// A row that opens the Ramadan settings, for a List inside a NavigationStack (ProfileView).
struct RamadanSettingsLink: View {
    @EnvironmentObject var store: Store

    var body: some View {
        NavigationLink {
            RamadanSettingsView()
        } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("وضع رمضان")
                    Text(store.d.ramadan.on ? "مفعّل" : "الوجبات والماء على أوقات الإفطار والسحور")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: "moon.haze.fill")
            }
        }
    }
}

/// A note at the top of the meal plan while Ramadan mode is active.
struct RamadanPlanBanner: View {
    @EnvironmentObject var store: Store

    var body: some View {
        if store.ramadanActive {
            VStack(alignment: .leading, spacing: 10) {
                Label("جدول رمضان", systemImage: "moon.haze.fill")
                    .font(.headline)
                    .foregroundStyle(Theme.primary)
                Text(gw("أسماء الوجبات على أوقات رمضان. وزّعي الأصناف كما يناسبكِ، والمهم مجموع اليوم:",
                        "أسماء الوجبات على أوقات رمضان. وزّع الأصناف كما يناسبك، والمهم مجموع اليوم:"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                RamadanSplitView()
            }
            .card()
        }
    }
}
