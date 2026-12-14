import SwiftUI

// MARK: - Today card

/// The weekly check-in on the Today screen. Shows only while a check-in is due and not answered.
struct CheckInCard: View {
    @EnvironmentObject var store: Store

    var body: some View {
        if let result = shown {
            CheckInCardContent(result: result)
        }
    }

    private var shown: CheckInResult? {
        // The demo screenshots keep their look; only the check-in screen shows the card.
        if store.demo && Screens.name != "checkin" { return nil }
        return store.dueCheckIn
    }
}

private struct CheckInCardContent: View {
    @EnvironmentObject var store: Store
    let result: CheckInResult

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CheckInHeader(rate: result.rate)
            if result.weeks.compactMap({ $0 }).count >= 2 {
                WeekAveragesLine(weeks: result.weeks)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(CheckInText.title(result))
                    .font(.headline)
                Text(CheckInText.message(result))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if result.nearGoal && result.goal != .maintain {
                goalHint
            }
            buttons
        }
        .card()
    }

    private var goalHint: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(CheckInText.nearGoal(result), systemImage: "flag.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.good)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                withAnimation { store.switchGoalToMaintain(after: result) }
            } label: {
                Text("تحويل هدفي إلى تثبيت الوزن")
            }
            .buttonStyle(SoftButton(color: Theme.good))
        }
    }

    @ViewBuilder private var buttons: some View {
        if result.kind == .change {
            HStack(spacing: 10) {
                Button { answer(true) } label: { Text(gw("طبّقي التعديل", "طبّق التعديل")) }
                    .buttonStyle(FilledButton())
                Button { answer(false) } label: { Text(gw("أبقيه كما هو", "أبقِه كما هو")) }
                    .buttonStyle(SoftButton())
            }
        } else {
            Button { answer(false) } label: { Text("حسنًا") }
                .buttonStyle(SoftButton())
        }
    }

    private func answer(_ apply: Bool) {
        withAnimation { store.answerCheckIn(result, apply: apply) }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

private struct CheckInHeader: View {
    let rate: Double?

    var body: some View {
        HStack(spacing: 8) {
            Label("مراجعة الأسبوع", systemImage: "chart.line.uptrend.xyaxis")
                .font(.headline)
                .foregroundStyle(Theme.primary)
            Spacer(minLength: 4)
            if let r = rate {
                HStack(spacing: 4) {
                    Image(systemName: r > 0.03 ? "arrow.up" : (r < -0.03 ? "arrow.down" : "equal"))
                    Text(Fmt.n(abs(r), digits: 2) + " كغ/أسبوع")
                }
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Theme.field, in: Capsule())
            }
        }
    }
}

// MARK: - Weekly averages

/// A small line of the weekly weigh-in averages, oldest on the left like the weight chart.
struct WeekAveragesLine: View {
    /// Oldest first: two weeks ago, last week, this week; nil for a week without weigh-ins.
    let weeks: [Double?]

    private struct Slot {
        let label: String
        let kg: Double
    }

    private var slots: [Slot] {
        let labels = ["قبل أسبوعين", "الأسبوع الماضي", "هذا الأسبوع"]
        var out: [Slot] = []
        for (i, w) in weeks.enumerated() {
            guard let kg = w else { continue }
            out.append(Slot(label: i < labels.count ? labels[i] : "", kg: kg))
        }
        return out
    }

    var body: some View {
        let items = slots
        VStack(spacing: 4) {
            GeometryReader { g in
                let pts = points(items, in: g.size)
                ZStack {
                    Path { path in
                        for i in pts.indices {
                            if i == 0 { path.move(to: pts[i]) } else { path.addLine(to: pts[i]) }
                        }
                    }
                    .stroke(Theme.primary, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    ForEach(0..<pts.count, id: \.self) { i in
                        Circle()
                            .fill(i == pts.count - 1 ? Theme.primary : Theme.card)
                            .overlay(Circle().stroke(Theme.primary, lineWidth: 2))
                            .frame(width: 9, height: 9)
                            .position(pts[i])
                    }
                }
            }
            .frame(height: 36)
            HStack(spacing: 0) {
                ForEach(0..<items.count, id: \.self) { i in
                    VStack(spacing: 1) {
                        Text(Fmt.n(items[i].kg, digits: 1) + " كغ")
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                        Text(items[i].label)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func points(_ items: [Slot], in size: CGSize) -> [CGPoint] {
        guard !items.isEmpty else { return [] }
        let values = items.map { $0.kg }
        let lo = values.min() ?? 0
        let hi = values.max() ?? 0
        // Less than 0.4 kg apart looks flat on purpose: water swings are bigger than that.
        let span = max(hi - lo, 0.4)
        let bottom = (lo + hi) / 2 - span / 2
        let inset: CGFloat = 6
        let height = max(size.height - inset * 2, 1)
        let column = size.width / CGFloat(items.count)
        var out: [CGPoint] = []
        for (i, v) in values.enumerated() {
            let x = column * (CGFloat(i) + 0.5)
            let y = inset + (1 - CGFloat((v - bottom) / span)) * height
            out.append(CGPoint(x: x, y: y))
        }
        return out
    }
}

// MARK: - History

/// Past check-ins and the target changes they made.
struct CheckInHistoryView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        List {
            Section {
                CheckInSummaryRows()
            }
            if store.d.checkIns.isEmpty {
                Section {
                    Text("لا توجد مراجعات بعد. تظهر أول مراجعة بعد أسبوعين من تسجيل الوزن، ثم كل أسبوع.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } else {
                Section("المراجعات") {
                    ForEach(Array(store.d.checkIns.reversed())) { c in
                        CheckInHistoryRow(checkIn: c)
                    }
                }
            }
        }
        .navigationTitle("مراجعات السعرات")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct CheckInSummaryRows: View {
    @EnvironmentObject var store: Store

    var body: some View {
        row(gw("هدفكِ الآن", "هدفك الآن"), store.targets.map { Fmt.n($0.kcal) + " سعرة" } ?? "—")
        if store.coachSetsKcal {
            row("السعرات", "محددة من المدربة")
        } else {
            row("الحساب الأصلي", store.baseKcal.map { Fmt.n($0) + " سعرة" } ?? "—")
            row("تعديل المراجعات", CheckInText.adjustment(store.d.kcalAdjust))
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

private struct CheckInHistoryRow: View {
    let checkIn: CheckIn

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(CheckInText.historyTitle(checkIn))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(color)
                Spacer()
                Text(Fmt.date(checkIn.day).map(Fmt.shortDate) ?? checkIn.day)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !details.isEmpty {
                Text(details)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            if !checkIn.note.isEmpty {
                Text(checkIn.note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
    }

    private var color: Color {
        switch checkIn.kindValue {
        case .change, .reset: return checkIn.applied ? Theme.primary : Color.primary
        case .keep: return Theme.good
        default: return Theme.carbs
        }
    }

    private var details: String {
        var parts: [String] = []
        if let r = checkIn.rate { parts.append(CheckInText.rate(r)) }
        if let w = checkIn.avgWeight, w > 0 { parts.append("متوسط " + Fmt.n(w, digits: 1) + " كغ") }
        if abs(checkIn.newKcal - checkIn.oldKcal) >= 1 {
            parts.append("من " + Fmt.n(checkIn.oldKcal) + " إلى " + Fmt.n(checkIn.newKcal) + " سعرة")
        } else if checkIn.oldKcal > 0 {
            parts.append(Fmt.n(checkIn.oldKcal) + " سعرة")
        }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Profile settings

/// The check-in settings, as a Section for the Profile list: the weekly check-in switch,
/// the current adjustment, the history and the way back to the original calculation.
struct CheckInSettingsSection: View {
    @EnvironmentObject var store: Store
    @State private var showHistory = false
    @State private var confirmReset = false

    var body: some View {
        Section {
            if store.coachSetsKcal {
                coachRow
            } else {
                Toggle(isOn: $store.d.autoAdjust) {
                    Label("تعديل السعرات تلقائيًا", systemImage: "wand.and.stars")
                }
                value("التعديل الحالي", CheckInText.adjustment(store.d.kcalAdjust))
                if store.d.autoAdjust {
                    value("المراجعة التالية", nextText)
                }
            }
            historyButton
            if !store.coachSetsKcal && abs(store.d.kcalAdjust) >= 1 {
                resetButton
            }
        } header: {
            Text("المراجعة الأسبوعية")
        } footer: {
            Text(footer)
        }
    }

    private var coachRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("السعرات محددة من المدربة", systemImage: "person.fill.checkmark")
                .font(.subheadline.weight(.semibold))
            Text(gw("المراجعة الأسبوعية لا تغيّر رقم المدربة. إذا حذفتِه من «تعديل بياناتي» تعود إلى العمل.", "المراجعة الأسبوعية لا تغيّر رقم المدربة. إذا حذفته من «تعديل بياناتي» تعود إلى العمل."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private var historyButton: some View {
        Button { showHistory = true } label: {
            HStack {
                Label("سجل المراجعات", systemImage: "clock.arrow.circlepath")
                Spacer()
                if !store.d.checkIns.isEmpty {
                    Text(String(store.d.checkIns.count))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
        .sheet(isPresented: $showHistory) {
            NavigationStack {
                CheckInHistoryView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("تم") { showHistory = false }
                        }
                    }
            }
        }
        .onAppear {
            if Screens.take("checkins") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { showHistory = true }
            }
        }
    }

    private var resetButton: some View {
        Button(role: .destructive) { confirmReset = true } label: {
            Label("العودة إلى الحساب الأصلي", systemImage: "arrow.uturn.backward")
        }
        .confirmationDialog(gw("هل تعودين إلى الحساب الأصلي؟", "هل تعود إلى الحساب الأصلي؟"), isPresented: $confirmReset, titleVisibility: .visible) {
            Button("العودة إلى الحساب الأصلي", role: .destructive) { store.resetKcalAdjust() }
        } message: {
            Text(resetMessage)
        }
    }

    private func value(_ title: String, _ text: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(text).foregroundStyle(.secondary).monospacedDigit()
        }
    }

    private var nextText: String {
        guard let next = store.nextCheckInDate else { return "بعد أسبوعين من تسجيل الوزن" }
        if Fmt.dayKey(next) <= Fmt.dayKey(Date()) { return "اليوم" }
        return Fmt.longDate(next)
    }

    private var resetMessage: String {
        let base = store.baseKcal.map { Fmt.n($0) } ?? ""
        return gw("يعود هدفكِ إلى ", "يعود هدفك إلى ") + base + " سعرة في اليوم، دون تعديلات المراجعات."
    }

    private var footer: String {
        let weight = store.d.weights.last?.kg ?? store.d.profile?.weight ?? 60
        return CheckInText.footer(store.d.profile?.goal, weight: weight,
                                  pace: store.d.profile.flatMap { GoalPace.of($0) })
    }
}
