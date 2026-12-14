import SwiftUI

// MARK: - Profile section

/// «الدورة الشهرية» for the profile list. Shows nothing when the profile is male.
struct CycleSection: View {
    @EnvironmentObject var store: Store
    @State private var picking: CycleDayPick? = nil

    var body: some View {
        if store.showsCycle {
            Section {
                CycleSummaryRow()
                    .id("cycle")
                if !store.d.cycle.periods.isEmpty {
                    CycleStrip()
                        .padding(.vertical, 4)
                }
                CycleActionsRow { picking = $0 }
                    .sheet(item: $picking) { pick in
                        CycleDaySheet(pick: pick)
                            .environmentObject(store)
                    }
                if !store.d.cycle.periods.isEmpty {
                    CycleSymptomsRow(day: Fmt.dayKey(Date()))
                    NavigationLink {
                        CycleHistoryView()
                    } label: {
                        Label("سجل الدورة والإعدادات", systemImage: "calendar")
                    }
                }
            } header: {
                Text("الدورة الشهرية")
            } footer: {
                Text("تبقى بيانات الدورة على هاتفكِ فقط (وفي نسخكِ الاحتياطية الخاصة)، ولا تدخل في ملف المشاركة مع المدرّبة. التوقعات حسابية تقريبية، وليست وسيلة لمنع الحمل.")
            }
        }
    }
}

/// Which day sheet is open: the first or the last day of a period.
struct CycleDayPick: Identifiable {
    enum Kind { case start, end }
    let kind: Kind
    var id: String { kind == .start ? "start" : "end" }
}

private struct CycleSummaryRow: View {
    @EnvironmentObject var store: Store

    var body: some View {
        if let info = store.cycleInfo() {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 14) {
                    CycleDayBadge(day: info.day, length: info.length)
                    VStack(alignment: .leading, spacing: 4) {
                        Label(info.phase.title, systemImage: info.phase.icon)
                            .font(.headline)
                            .foregroundStyle(Theme.primary)
                        Text(CycleText.next(info))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("المتوسط: دورة " + CycleMath.count(info.length) + "، وحيض " + CycleMath.count(info.periodLength))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                Text(info.phase.tip)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 6)
        } else {
            Text("سجّلي أول يوم من دورتكِ الأخيرة ليعرض التطبيق يومكِ في الدورة وموعد الدورة القادمة. وإذا ارتفع الوزن قبل الدورة أو أثناءها، فلن تقترح المراجعة الأسبوعية إنقاص السعرات بسببه.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.vertical, 4)
        }
    }
}

/// A ring with the day of the cycle in it.
struct CycleDayBadge: View {
    let day: Int
    let length: Int
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            Ring(progress: Double(day) / Double(max(length, 1)), color: Theme.primary, width: 6)
            VStack(spacing: 0) {
                Text(String(day))
                    .font(.system(size: size * 0.34, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text("اليوم")
                    .font(.system(size: size * 0.16))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
    }
}

private struct CycleActionsRow: View {
    @EnvironmentObject var store: Store
    var pick: (CycleDayPick) -> Void

    var body: some View {
        let today = Fmt.dayKey(Date())
        let running = store.cycleInfo()?.openPeriod
        HStack(spacing: 10) {
            if running != nil {
                Button {
                    store.endPeriod(on: today)
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                } label: {
                    Label("انتهت اليوم", systemImage: "checkmark.circle.fill")
                }
                .buttonStyle(SoftButton())
                Button { pick(CycleDayPick(kind: .end)) } label: { Text("يوم آخر…") }
                    .buttonStyle(SoftButton(color: .secondary))
            } else {
                Button {
                    store.startPeriod(on: today)
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                } label: {
                    Label("بدأت الدورة اليوم", systemImage: "drop.fill")
                }
                .buttonStyle(SoftButton())
                Button { pick(CycleDayPick(kind: .start)) } label: { Text("يوم آخر…") }
                    .buttonStyle(SoftButton(color: .secondary))
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }
}

/// Fifteen days around today: logged and predicted period days, the days before it and the
/// estimated ovulation.
struct CycleStrip: View {
    @EnvironmentObject var store: Store

    var body: some View {
        let today = Date()
        let days: [Date] = (-7...7).map { Fmt.addDays(today, $0) }
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 3) {
                ForEach(days, id: \.self) { date in
                    CycleStripDay(date: date, mark: store.d.cycle.mark(date, today: today),
                                  isToday: Fmt.dayKey(date) == Fmt.dayKey(today))
                }
            }
            HStack(spacing: 12) {
                legend(Theme.primary, "الدورة")
                legend(Theme.primary.opacity(0.35), "متوقعة")
                legend(Theme.carbs.opacity(0.5), "قبلها")
                legend(Theme.fat.opacity(0.6), "إباضة تقديرية")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }

    private func legend(_ color: Color, _ title: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title)
        }
    }
}

private struct CycleStripDay: View {
    let date: Date
    let mark: CycleLog.Mark
    let isToday: Bool

    var body: some View {
        VStack(spacing: 4) {
            Text(String(Fmt.weekdaysShort[Fmt.weekday(date) - 1].prefix(1)))
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Text(String(Fmt.calendar.component(.day, from: date)))
                .font(.system(size: 12, weight: isToday ? .bold : .regular))
                .monospacedDigit()
                .foregroundStyle(mark == .period ? Color.white : Color.primary)
                .frame(width: 22, height: 22)
                .background(Circle().fill(fill))
                .overlay(Circle().stroke(isToday ? Theme.primary : Color.clear, lineWidth: 1.5))
        }
        .frame(maxWidth: .infinity)
    }

    private var fill: Color {
        switch mark {
        case .period: return Theme.primary
        case .predicted: return Theme.primary.opacity(0.35)
        case .premenstrual: return Theme.carbs.opacity(0.5)
        case .ovulation: return Theme.fat.opacity(0.6)
        case .none: return Color.clear
        }
    }
}

/// The symptom tags of a day.
struct CycleSymptomsRow: View {
    @EnvironmentObject var store: Store
    let day: String

    var body: some View {
        let chosen = store.cycleSymptoms(day)
        VStack(alignment: .leading, spacing: 8) {
            Text(day == Fmt.dayKey(Date()) ? gw("كيف تشعرين اليوم؟", "كيف تشعر اليوم؟")
                                            : (Fmt.date(day).map(Fmt.longDate) ?? day))
                .font(.subheadline.weight(.semibold))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], alignment: .leading, spacing: 8) {
                ForEach(CycleSymptom.allCases) { s in
                    Chip(title: s.title, icon: s.icon, selected: chosen.contains(s.rawValue)) {
                        store.toggleSymptom(s, day: day)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

enum CycleText {
    /// «المتوقع بعد 16 يومًا · 30 ديسمبر», «المتوقع اليوم», «متأخرة 3 أيام».
    static func next(_ i: CycleInfo) -> String {
        if i.daysUntil < 0 { return "متأخرة " + CycleMath.count(-i.daysUntil) + " عن المتوقع" }
        if i.daysUntil == 0 { return "الدورة القادمة متوقعة اليوم" }
        return "الدورة القادمة " + CycleMath.after(i.daysUntil) + " · " + Fmt.shortDate(i.nextStart)
    }

    /// «اليوم 12 من الدورة · المتوقع بعد 16 يومًا»
    static func todayLine(_ i: CycleInfo) -> String {
        let head = "اليوم " + String(i.day) + " من الدورة"
        if i.daysUntil < 0 { return head + " · متأخرة " + CycleMath.count(-i.daysUntil) }
        if i.daysUntil == 0 { return head + " · المتوقع اليوم" }
        return head + " · المتوقع " + CycleMath.after(i.daysUntil)
    }
}

// MARK: - Picking a day

struct CycleDaySheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let pick: CycleDayPick
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker(pick.kind == .start ? "أول يوم" : "آخر يوم", selection: $date,
                               in: ...Date(), displayedComponents: .date)
                        .datePickerStyle(.graphical)
                } footer: {
                    Text(pick.kind == .start ? "أول يوم نزل فيه الدم، وليس أيام الإفرازات الخفيفة قبله."
                                             : "آخر يوم من أيام الحيض.")
                }
            }
            .navigationTitle(pick.kind == .start ? "بداية الدورة" : "نهاية الدورة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        let day = Fmt.dayKey(date)
                        if pick.kind == .start { store.startPeriod(on: day) } else { store.endPeriod(on: day) }
                        dismiss()
                    }
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
}

// MARK: - History and settings

struct CycleHistoryView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        List {
            Section {
                Stepper(value: lengthBinding, in: 21...45) {
                    row("متوسط طول الدورة", CycleMath.count(store.d.cycle.cycleLength))
                }
                Stepper(value: periodBinding, in: 2...10) {
                    row("متوسط أيام الحيض", CycleMath.count(store.d.cycle.periodLength))
                }
            } header: {
                Text("الإعدادات")
            } footer: {
                Text("يبدأ المتوسط من 28 يومًا، ثم يُحسب تلقائيًا من الدورات التي تسجّلينها، ويمكنكِ تعديله.")
            }
            Section("الدورات المسجّلة") {
                if store.d.cycle.periods.isEmpty {
                    Text("لا توجد دورات مسجّلة بعد.").foregroundStyle(.secondary)
                }
                ForEach(Array(store.d.cycle.sortedPeriods.reversed())) { p in
                    CyclePeriodRow(period: p, next: nextStart(after: p))
                        .swipeActions {
                            Button(role: .destructive) { store.deletePeriod(p.id) } label: {
                                Label("حذف", systemImage: "trash")
                            }
                        }
                }
            }
            if !symptomDays.isEmpty {
                Section("الأعراض المسجّلة") {
                    ForEach(symptomDays, id: \.self) { day in
                        CycleSymptomHistoryRow(day: day)
                    }
                }
            }
        }
        .navigationTitle("سجل الدورة")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var symptomDays: [String] {
        Array(store.d.cycle.symptoms.filter { !$0.value.isEmpty }.keys.sorted(by: >).prefix(30))
    }

    private func nextStart(after p: CyclePeriod) -> String? {
        store.d.cycle.sortedPeriods.first(where: { $0.start > p.start })?.start
    }

    private var lengthBinding: Binding<Int> {
        Binding(get: { store.d.cycle.cycleLength }, set: { store.d.cycle.cycleLength = $0 })
    }

    private var periodBinding: Binding<Int> {
        Binding(get: { store.d.cycle.periodLength }, set: { store.d.cycle.periodLength = $0 })
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary).monospacedDigit()
        }
    }
}

private struct CyclePeriodRow: View {
    let period: CyclePeriod
    let next: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(Fmt.date(period.start).map(Fmt.longDate) ?? period.start)
                .font(.subheadline.weight(.semibold))
            Text(details)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var details: String {
        var parts: [String] = []
        if let e = period.end, let n = CycleMath.days(period.start, e) {
            parts.append("الحيض " + CycleMath.count(n + 1))
        } else {
            parts.append("لم تُحدَّد نهايتها")
        }
        if let nx = next, let n = CycleMath.days(period.start, nx) {
            parts.append("الدورة " + CycleMath.count(n))
        }
        return parts.joined(separator: " · ")
    }
}

private struct CycleSymptomHistoryRow: View {
    @EnvironmentObject var store: Store
    let day: String

    var body: some View {
        HStack {
            Text(Fmt.date(day).map(Fmt.shortDate) ?? day).font(.subheadline)
            Spacer()
            Text(titles).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var titles: String {
        let raw = store.d.cycle.symptoms[day] ?? []
        return raw.compactMap { CycleSymptom(rawValue: $0)?.title }.joined(separator: "، ")
    }
}

// MARK: - Hooks for other screens

/// The small Today card: «اليوم 12 من الدورة · المتوقع بعد 16 يومًا». Female profiles with a
/// logged period only.
struct CycleTodayCard: View {
    @EnvironmentObject var store: Store

    var body: some View {
        if let info = store.cycleInfo() {
            HStack(spacing: 12) {
                Image(systemName: info.phase.icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.primary)
                    .frame(width: 36, height: 36)
                    .background(Theme.soft, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(CycleText.todayLine(info))
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                    Text(info.phase.title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .card(12)
        }
    }
}

/// A small drop next to a weigh-in that falls in the ~5 days before her period or during it.
/// Shows nothing otherwise (and always nothing for a male profile).
struct CycleWeightMark: View {
    @EnvironmentObject var store: Store
    let day: String

    var body: some View {
        if store.isCycleWaterDay(day) {
            Image(systemName: "drop.fill")
                .font(.caption2)
                .foregroundStyle(Theme.primary.opacity(0.7))
                .accessibilityLabel("قريب من الدورة: قد يكون ماءً")
        }
    }
}
