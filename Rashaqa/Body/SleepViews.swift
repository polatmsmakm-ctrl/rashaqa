import SwiftUI
import Charts

/// «النوم» for the profile list: the last 7 nights, the average, a gentle note under 7 hours,
/// logging a night and the optional bedtime reminder.
struct SleepSection: View {
    @EnvironmentObject var store: Store
    @State private var adding = false
    @State private var denied = false

    var body: some View {
        Section {
            SleepSummaryRow()
                .id("sleep")
            if store.sleepNights() > 0 {
                SleepWeekChart()
                    .padding(.vertical, 4)
            }
            if let avg = store.sleepAverage(), avg < 7, store.sleepNights() >= 3 {
                SleepAdviceRow(average: avg)
            }
            Button { adding = true } label: {
                Label(gw("سجّلي نوم الليلة الماضية", "سجّل نوم الليلة الماضية"), systemImage: "bed.double.fill")
            }
            .sheet(isPresented: $adding) {
                SleepSheet().environmentObject(store)
            }
            Toggle(isOn: reminderBinding) {
                Label("تذكير بوقت النوم", systemImage: "moon.zzz.fill")
            }
            if store.d.sleep.reminderOn {
                DatePicker("وقت التذكير", selection: timeBinding, displayedComponents: .hourAndMinute)
            }
            if denied {
                Text(gw("الإشعارات معطّلة. فعّليها من الإعدادات ← رشاقة ← الإشعارات.",
                        "الإشعارات معطّلة. فعّلها من الإعدادات ← رشاقة ← الإشعارات."))
                    .font(.footnote)
                    .foregroundStyle(Theme.carbs)
            }
        } header: {
            Text("النوم")
        } footer: {
            Text("يُنصح البالغون بالنوم 7 إلى 9 ساعات ليلًا. قلة النوم تزيد الجوع والرغبة في الحلويات وتضعف الأداء في التمرين.")
        }
    }

    private var reminderBinding: Binding<Bool> {
        Binding(
            get: { store.d.sleep.reminderOn },
            set: { on in
                if on {
                    Notifier.requestAuth { ok in
                        denied = !ok
                        guard ok else { return }
                        store.d.sleep.reminderOn = true
                        SleepReminder.apply(store.d.sleep, demo: store.demo)
                    }
                } else {
                    store.d.sleep.reminderOn = false
                    SleepReminder.apply(store.d.sleep, demo: store.demo)
                }
            }
        )
    }

    private var timeBinding: Binding<Date> {
        Binding(
            get: {
                Fmt.calendar.date(bySettingHour: store.d.sleep.hour, minute: store.d.sleep.minute, second: 0, of: Date()) ?? Date()
            },
            set: { d in
                let c = Fmt.calendar.dateComponents([.hour, .minute], from: d)
                store.d.sleep.hour = c.hour ?? 22
                store.d.sleep.minute = c.minute ?? 30
                SleepReminder.apply(store.d.sleep, demo: store.demo)
            }
        )
    }
}

private struct SleepSummaryRow: View {
    @EnvironmentObject var store: Store

    var body: some View {
        if let avg = store.sleepAverage() {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: 48, height: 48)
                    .background(Theme.water, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("متوسط آخر 7 أيام").font(.caption).foregroundStyle(.secondary)
                    Text(SleepText.hours(avg))
                        .font(.title3.bold())
                        .monospacedDigit()
                        .foregroundStyle(avg >= 7 ? Theme.good : Theme.carbs)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4)
        } else {
            Text(gw("سجّلي ساعات نومكِ كل صباح ليظهر متوسط الأسبوع. النوم جزء من خطتكِ مثل الأكل والتمرين.",
                    "سجّل ساعات نومك كل صباح ليظهر متوسط الأسبوع. النوم جزء من خطتك مثل الأكل والتمرين."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.vertical, 4)
        }
    }

    private var detail: String {
        var parts: [String] = [Fmt.int(store.sleepNights()) + " من 7 ليالٍ مسجّلة"]
        if let q = store.sleepQualityAverage() {
            parts.append("الجودة " + SleepQuality.title(Int(q.rounded())))
        }
        return parts.joined(separator: " · ")
    }
}

enum SleepText {
    /// "7 ساعات", "6.5 ساعة"
    static func hours(_ h: Double) -> String {
        let r = (h * 4).rounded() / 4
        if r == r.rounded() {
            let n = Int(r)
            if n >= 3 && n <= 10 { return String(n) + " ساعات" }
        }
        return Fmt.n(r, digits: 2) + " ساعة"
    }

    /// Today at this time.
    static func at(_ h: Int, _ m: Int) -> Date {
        Fmt.calendar.date(bySettingHour: h, minute: m, second: 0, of: Date()) ?? Date()
    }
}

/// The last 7 nights as bars, oldest on the left like the other charts, with the 7-hour line.
private struct SleepWeekChart: View {
    @EnvironmentObject var store: Store

    private struct Night: Identifiable {
        let id: Int
        let label: String
        let hours: Double
    }

    private var nights: [Night] {
        let week = store.sleepWeek()
        var out: [Night] = []
        for i in 0..<week.count {
            let item = week[i]
            out.append(Night(id: i, label: Fmt.weekdaysShort[Fmt.weekday(item.date) - 1], hours: item.entry?.hours ?? 0))
        }
        return out
    }

    var body: some View {
        Chart {
            ForEach(nights) { n in
                BarMark(x: .value("اليوم", n.label), y: .value("الساعات", n.hours))
                    .foregroundStyle(n.hours >= 7 ? Theme.water : Theme.carbs)
                    .cornerRadius(5)
            }
            RuleMark(y: .value("7 ساعات", 7))
                .foregroundStyle(Theme.good)
                .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
        }
        .chartYScale(domain: 0...10)
        .frame(height: 140)
        .environment(\.layoutDirection, .leftToRight)
    }
}

private struct SleepAdviceRow: View {
    let average: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(gw("نومكِ أقل من 7 ساعات هذا الأسبوع", "نومك أقل من 7 ساعات هذا الأسبوع"), systemImage: "moon.haze.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.carbs)
            Text(gw("لا بأس، خطوة صغيرة تكفي: حاولي النوم قبل موعدكِ بنصف ساعة.",
                    "لا بأس، خطوة صغيرة تكفي: حاول النوم قبل موعدك بنصف ساعة."))
                .font(.caption)
            VStack(alignment: .leading, spacing: 3) {
                tip("مواعيد نوم واستيقاظ ثابتة قدر الإمكان، حتى في عطلة نهاية الأسبوع.")
                tip(gw("تجنّبي الكافيين في آخر النهار.", "تجنّب الكافيين في آخر النهار."))
                tip(gw("غرفة مظلمة وباردة، وقلّلي الشاشات قبل النوم.", "غرفة مظلمة وباردة، وقلّل الشاشات قبل النوم."))
            }
        }
        .padding(.vertical, 4)
    }

    private func tip(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("•")
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

/// Logging one night: from bedtime and wake-up time, and how it felt.
struct SleepSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var bed = SleepText.at(23, 0)
    @State private var wake = SleepText.at(7, 0)
    @State private var quality = 3
    @State private var date = Date()

    /// Hours from bedtime to wake-up, across midnight.
    private var hours: Double {
        let c = Fmt.calendar
        let b = c.dateComponents([.hour, .minute], from: bed)
        let w = c.dateComponents([.hour, .minute], from: wake)
        let bm = (b.hour ?? 0) * 60 + (b.minute ?? 0)
        var wm = (w.hour ?? 0) * 60 + (w.minute ?? 0)
        if wm <= bm { wm += 24 * 60 }
        return Double(wm - bm) / 60
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("وقت النوم", selection: $bed, displayedComponents: .hourAndMinute)
                    DatePicker("وقت الاستيقاظ", selection: $wake, displayedComponents: .hourAndMinute)
                    HStack {
                        Text("مدة النوم")
                        Spacer()
                        Text(SleepText.hours(hours))
                            .font(.headline)
                            .monospacedDigit()
                            .foregroundStyle(hours >= 7 ? Theme.good : Theme.carbs)
                    }
                }
                Section {
                    Picker("الجودة", selection: $quality) {
                        ForEach(1...5, id: \.self) { q in Text(String(q)).tag(q) }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("جودة النوم")
                } footer: {
                    Text(SleepQuality.title(quality))
                }
                Section {
                    DatePicker("صباح يوم", selection: $date, in: ...Date(), displayedComponents: .date)
                }
            }
            .navigationTitle("تسجيل النوم")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        store.addSleep(hours, quality: quality, day: Fmt.dayKey(date))
                        dismiss()
                    }
                    .disabled(hours < 1 || hours > 16)
                }
            }
            .onAppear {
                if let last = store.d.sleep.entries.last {
                    // start from her usual night
                    let wakeMin = 7 * 60
                    let bedMin = wakeMin - Int((last.hours * 60).rounded())
                    let fixed = (bedMin + 24 * 60) % (24 * 60)
                    bed = SleepText.at(fixed / 60, fixed % 60)
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
}
