import SwiftUI

/// The list rows of one of the newer reminders: its switch, then, while it is on, the weekdays
/// (weigh-in only) and the time. `on` goes through the notification permission request.
struct TimedReminderRows: View {
    let kind: ReminderKind
    @Binding var value: TimedReminder
    @Binding var on: Bool

    var body: some View {
        Toggle(isOn: $on) {
            ReminderLabel(kind: kind)
        }
        if value.on {
            if kind == .weighIn {
                WeekdayPicker(days: daysBinding)
                if daysBinding.wrappedValue.count < 3 {
                    Text("تحتاج المتابعة الأسبوعية إلى 3 أوزان في الأسبوع على الأقل.")
                        .font(.footnote)
                        .foregroundStyle(Theme.carbs)
                }
            }
            DatePicker("الوقت", selection: timeBinding, displayedComponents: .hourAndMinute)
        }
    }

    private var timeBinding: Binding<Date> {
        Binding(
            get: {
                Fmt.calendar.date(bySettingHour: value.hour, minute: value.minute, second: 0, of: Date()) ?? Date()
            },
            set: { d in
                let c = Fmt.calendar.dateComponents([.hour, .minute], from: d)
                var r = value
                r.hour = c.hour ?? kind.defaultValue.hour
                r.minute = c.minute ?? kind.defaultValue.minute
                value = r
            }
        )
    }

    private var daysBinding: Binding<[Int]> {
        Binding(
            get: {
                var r = Reminders()
                r[.weighIn] = value
                return r.weighInDays
            },
            set: { days in
                var r = value
                r.days = days
                value = r
            }
        )
    }
}

private struct ReminderLabel: View {
    let kind: ReminderKind

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(kind.title)
                Text(kind.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: kind.icon)
        }
    }
}

/// Seven weekday buttons, Sunday first; at least one stays chosen.
struct WeekdayPicker: View {
    @Binding var days: [Int]

    var body: some View {
        HStack(spacing: 5) {
            ForEach(Array(1...7), id: \.self) { weekday in
                WeekdayButton(title: Fmt.weekdaysShort[weekday - 1], selected: days.contains(weekday)) {
                    toggle(weekday)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func toggle(_ weekday: Int) {
        var set = Set(days)
        if set.contains(weekday) {
            guard set.count > 1 else { return }
            set.remove(weekday)
        } else {
            set.insert(weekday)
        }
        days = set.sorted()
    }
}

private struct WeekdayButton: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(selected ? Color.white : Color.primary)
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(selected ? Theme.primary : Theme.field, in: Capsule())
        }
        // each button takes its own taps inside a list row
        .buttonStyle(.borderless)
    }
}
