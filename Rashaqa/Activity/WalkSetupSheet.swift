import SwiftUI

/// «مشية جديدة»: before the walk starts, its kind (free, treadmill with incline, intervals,
/// stairs), extra weight, a goal for this walk, the Arabic voice coach, the step rhythm and the
/// route. The choices are kept for next time.
struct WalkSetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var plan: WalkPlan
    let start: (WalkPlan) -> Void

    var body: some View {
        NavigationStack {
            Form {
                WalkSetupPresets(plan: $plan)
                WalkSetupMode(plan: $plan)
                if plan.mode == .treadmill { WalkSetupTreadmill(plan: $plan) }
                if plan.mode == .intervals { WalkSetupIntervals(plan: $plan) }
                WalkSetupGoal(plan: $plan)
                WalkSetupCoach(plan: $plan)
                WalkSetupMore(plan: $plan)
            }
            .navigationTitle("مشية جديدة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    start(plan)
                    dismiss()
                } label: {
                    Label(gw("ابدئي المشي", "ابدأ المشي"), systemImage: "play.fill")
                }
                .buttonStyle(FilledButton(color: Theme.good))
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.bar)
            }
        }
    }
}

private struct WalkSetupPresets: View {
    @Binding var plan: WalkPlan

    var body: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    preset("12-3-30", "ميلان 12 · 4.8 كم/س · 30 د", "figure.walk.treadmill", Theme.primary) {
                        var p = WalkPlan.twelveThreeThirty
                        p.voice = plan.voice
                        plan = p
                    }
                    preset("متقطع 3×3", "سريع وبطيء · 5 جولات", "repeat.circle.fill", Theme.carbs) {
                        plan = WalkPlan.japaneseIntervals
                    }
                    preset("مشي سريع 30", "إيقاع 125 · مسار", "hare.fill", Theme.good) {
                        var p = WalkPlan()
                        p.goal = WalkGoal(kind: .minutes, value: 30)
                        p.metronome = true
                        p.cadence = 125
                        p.voice = true
                        plan = p
                    }
                    preset("درج 10 د", "صعود ونزول", "figure.stairs", Theme.water) {
                        var p = WalkPlan()
                        p.mode = .stairs
                        p.route = false
                        p.goal = WalkGoal(kind: .minutes, value: 10)
                        plan = p
                    }
                }
                .padding(.vertical, 4)
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
        } header: {
            Text("برامج جاهزة")
        }
    }

    private func preset(_ title: String, _ detail: String, _ icon: String, _ color: Color,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(color)
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: 128, alignment: .leading)
            .padding(10)
            .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

private struct WalkSetupMode: View {
    @Binding var plan: WalkPlan

    var body: some View {
        Section {
            ForEach(WalkMode.allCases) { m in
                Button {
                    plan.mode = m
                    if m != .free { plan.route = false } else { plan.route = true }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: m.icon)
                            .font(.headline)
                            .foregroundStyle(m.color)
                            .frame(width: 34, height: 34)
                            .background(m.color.opacity(0.13), in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(m.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        if plan.mode == m {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Theme.primary)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        } header: {
            Text("نوع المشية")
        }
    }
}

private struct WalkSetupTreadmill: View {
    @Binding var plan: WalkPlan

    var body: some View {
        let incline: String = "الميلان " + Fmt.n(plan.incline) + "%"
        let speed: String = "السرعة " + Fmt.n(plan.treadmillKmh, digits: 1) + " كم/س"
        let miles: String = Fmt.n(plan.treadmillKmh / 1.609, digits: 1) + " ميل/س"
        return Section {
            Stepper(value: $plan.incline, in: 0...15, step: 1) {
                Text(incline).monospacedDigit()
            }
            Stepper(value: $plan.treadmillKmh, in: 2...7.5, step: 0.1) {
                HStack {
                    Text(speed).monospacedDigit()
                    Spacer()
                    Text(miles)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        } header: {
            Text("المشاية")
        } footer: {
            Text("أدخل نفس أرقام الجهاز. المسافة والحرق يُحسبان من السرعة والميلان بمعادلة ACSM، لأن الهاتف ما يقدر يقيس المسافة على المشاية. الميلان العالي يشغّل الأرداف وأوتار الركبة أكثر، ولا تمسك اليدين.")
        }
    }
}

private struct WalkSetupIntervals: View {
    @Binding var plan: WalkPlan

    var body: some View {
        let total: String = "المجموع " + Fmt.n(plan.intervalSeconds / 60) + " دقيقة"
        return Section {
            Stepper(value: $plan.fastMinutes, in: 1...10) {
                Text("سريع " + String(plan.fastMinutes) + " دقائق").monospacedDigit()
            }
            Stepper(value: $plan.slowMinutes, in: 1...10) {
                Text("بطيء " + String(plan.slowMinutes) + " دقائق").monospacedDigit()
            }
            Stepper(value: $plan.sets, in: 2...10) {
                Text(String(plan.sets) + " جولات").monospacedDigit()
            }
        } header: {
            Text("المشي المتقطع · " + total)
        } footer: {
            Text("السريع: بأسرع ما تقدر وأنت تقدر تتكلم بصعوبة. البطيء: مشي هادي ترجع فيه نفسك. يرنّ التنبيه ويهتز عند كل تبديل ولو كانت الشاشة مقفلة.")
        }
    }
}

private struct WalkSetupGoal: View {
    @Binding var plan: WalkPlan

    var body: some View {
        let hasGoal = Binding<Bool>(
            get: { plan.goal != nil },
            set: { on in plan.goal = on ? WalkGoal(kind: .minutes, value: WalkGoalKind.minutes.standard) : nil }
        )
        return Section {
            Toggle("هدف لهذه المشية", isOn: hasGoal)
                .tint(Theme.primary)
            if let goal = plan.goal {
                Picker("نوع الهدف", selection: Binding<WalkGoalKind>(
                    get: { goal.kind },
                    set: { k in plan.goal = WalkGoal(kind: k, value: k.standard) }
                )) {
                    ForEach(WalkGoalKind.allCases) { k in
                        Text(k.title).tag(k)
                    }
                }
                .pickerStyle(.segmented)
                Stepper(value: Binding<Double>(
                    get: { plan.goal?.value ?? goal.kind.standard },
                    set: { v in plan.goal?.value = v }
                ), in: goal.kind.range, step: goal.kind.step) {
                    Text(goal.kind.text(goal.value) + " " + goal.kind.unit)
                        .font(.headline)
                        .monospacedDigit()
                }
            }
        } header: {
            Text("الهدف")
        } footer: {
            Text("يظهر لك شريط تقدّم أثناء المشية، ونحتفل معك إذا وصلت.")
        }
    }
}

private struct WalkSetupCoach: View {
    @Binding var plan: WalkPlan

    var body: some View {
        Section {
            Toggle(isOn: $plan.voice) {
                Label("المدرّب الصوتي بالعربي", systemImage: "speaker.wave.2.fill")
            }
            .tint(Theme.primary)
            if plan.voice {
                Picker("يتكلم", selection: $plan.voiceEvery) {
                    ForEach(WalkVoiceEvery.allCases) { v in
                        Text(v.title).tag(v)
                    }
                }
                .pickerStyle(.segmented)
            }
            Toggle(isOn: $plan.metronome) {
                Label("إيقاع الخطوات", systemImage: "metronome.fill")
            }
            .tint(Theme.primary)
            if plan.metronome {
                Stepper(value: $plan.cadence, in: 90...150, step: 5) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(plan.cadence) + " خطوة بالدقيقة").monospacedDigit()
                        Text(WalkSetupCoach.cadenceNote(plan.cadence))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } header: {
            Text("المدرّب")
        } footer: {
            Text("يقول لك الوقت والمسافة والسرعة والحرق وأنت تمشي والجوال بجيبك، ويشتغل مع الأغاني. الإيقاع تكتكة تمشي عليها، وينبّهك إذا بطّأت عنها.")
        }
    }

    static func cadenceNote(_ c: Int) -> String {
        if c < 100 { return "مشي هادي" }
        if c < 115 { return "مشي متوسط" }
        if c < 130 { return "مشي سريع، يحرق أكثر" }
        return "سريع جدًا"
    }
}

private struct WalkSetupMore: View {
    @Binding var plan: WalkPlan

    var body: some View {
        let load: String = plan.loadKg > 0 ? "وزن إضافي " + Fmt.n(plan.loadKg) + " كغ" : "بدون وزن إضافي"
        return Section {
            Stepper(value: $plan.loadKg, in: 0...20, step: 1) {
                Label(load, systemImage: "scalemass.fill")
                    .monospacedDigit()
            }
            if plan.mode == .free {
                Toggle(isOn: $plan.route) {
                    Label("رسم المسار على الخريطة", systemImage: "map.fill")
                }
                .tint(Theme.primary)
            }
        } header: {
            Text("إضافات")
        } footer: {
            Text("الوزن الإضافي (شنطة أو سترة أوزان) يزيد الحرق بنسبته من وزنك. المسار يستخدم الـ GPS أثناء المشية فقط، ويحسب وقت كل كيلو والطلعات.")
        }
    }
}
