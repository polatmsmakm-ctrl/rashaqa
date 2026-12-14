import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var store: Store
    @State private var step = Screens.name == "result" ? 5 : 0
    @State private var p: Profile = {
        var x = Profile()
        if Screens.name == "result" {
            x.name = "نورة"
            x.age = 29
            x.height = 163
            x.weight = 69.4
        }
        return x
    }()

    private let last = 5

    var body: some View {
        VStack(spacing: 0) {
            if step > 0 {
                HStack(spacing: 14) {
                    Button { withAnimation { step -= 1 } } label: {
                        Image(systemName: "chevron.backward").font(.headline).frame(width: 44, height: 44)
                    }
                    Bar(progress: Double(step) / Double(last), color: Theme.primary, height: 6)
                    Text(Fmt.int(step) + "/" + Fmt.int(last))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }

            ScrollView {
                Group {
                    switch step {
                    case 0: Welcome()
                    case 1: AboutStep(p: $p)
                    case 2: BodyStep(p: $p)
                    case 3: ActivityStep(p: $p)
                    case 4: GoalStep(p: $p)
                    default: ResultStep(p: $p)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            // the texts follow the sex she or he picks
            .onChange(of: p.sex) { sex in Gender.isMale = sex == .male }
            .onAppear { Gender.isMale = p.sex == .male }

            Button(action: next) {
                Text(step == 0 ? "هيا نبدأ" : (step == last ? gw("ابدئي رحلتك", "ابدأ رحلتك") : "التالي"))
            }
            .buttonStyle(FilledButton())
            .disabled(step == 2 && !bodyValid)
            .opacity(step == 2 && !bodyValid ? 0.5 : 1)
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
            .frame(maxWidth: 560)

            if step == 0 { CloudOnboardingLink(cloud: CloudSync.shared) }
            if step == 0 { BackupOnboardingLink() }
        }
        .background(Theme.bg.ignoresSafeArea())
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("تم") { hideKeyboard() }
            }
        }
        .modifier(CloudPresenter(cloud: CloudSync.shared))
    }

    private var bodyValid: Bool {
        p.height >= 120 && p.height <= 230 && p.weight >= 30 && p.weight <= 300 && p.goalWeight >= 30
    }

    private func next() {
        hideKeyboard()
        if step >= last {
            store.complete(p)
        } else {
            withAnimation(.easeInOut(duration: 0.25)) { step += 1 }
        }
    }
}

private struct StepTitle: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 30, weight: .bold))
            Text(subtitle).font(.body).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 8)
    }
}

private struct Welcome: View {
    var body: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle().fill(Theme.hero).frame(width: 170, height: 170)
                Circle().stroke(.white.opacity(0.3), lineWidth: 12).frame(width: 120, height: 120)
                Circle()
                    .trim(from: 0, to: 0.72)
                    .stroke(.white, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 120, height: 120)
                Image(systemName: "dumbbell.fill").font(.system(size: 38, weight: .bold)).foregroundStyle(.white)
            }
            .padding(.top, 16)
            VStack(spacing: 10) {
                Text("رشاقة").font(.system(size: 46, weight: .heavy))
                Text(gw("جدولكِ الغذائي، وحاسبة سعراتكِ، وتمارينكِ مع فيديو لكل تمرين. كلها في مكان واحد.", "جدولك الغذائي، وحاسبة سعراتك، وتمارينك مع فيديو لكل تمرين. كلها في مكان واحد."))
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 16) {
                feature("flame.fill", Theme.primary, "حاسبة سعرات", "أكثر من 380 أكلة خليجية وعربية ومن المطاعم، وباركود للمنتجات.")
                feature("fork.knife", Theme.carbs, "جدول غذائي أسبوعي", gw("وجبات بكميات محسوبة على هدفكِ، ويمكنكِ تعديلها.", "وجبات بكميات محسوبة على هدفك، ويمكنك تعديلها."))
                feature("dumbbell.fill", Theme.upper, "تمارين علوية وسفلية", "4 أيام في الأسبوع، ولكل تمرين فيديو على يوتيوب.")
            }
            .card(18)
        }
    }

    private func feature(_ icon: String, _ color: Color, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

private struct AboutStep: View {
    @Binding var p: Profile
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            StepTitle(title: gw("دعينا نتعرّف عليكِ", "دعنا نتعرّف عليك"), subtitle: gw("نحسب احتياجكِ من السعرات بناءً على بياناتكِ.", "نحسب احتياجك من السعرات بناءً على بياناتك."))
            VStack(alignment: .leading, spacing: 8) {
                Text("الاسم").font(.subheadline.weight(.semibold))
                TextField("اسمك", text: $p.name)
                    .font(.title3)
                    .padding(14)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("الجنس").font(.subheadline.weight(.semibold))
                Picker("الجنس", selection: $p.sex) {
                    ForEach(Sex.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            ValueRow(title: "العمر", unit: "سنة", value: Binding(get: { Double(p.age) }, set: { p.age = Int($0) }),
                     step: 1, range: 12...90, digits: 0)
        }
    }
}

private struct BodyStep: View {
    @Binding var p: Profile
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            StepTitle(title: "طولك ووزنك", subtitle: gw("اضغطي على الرقم لكتابته، أو استخدمي + و −.", "اضغط على الرقم لكتابته، أو استخدم + و −."))
            ValueRow(title: "الطول", unit: "سم", value: $p.height, step: 1, range: 120...230, digits: 0)
            ValueRow(title: "الوزن الحالي", unit: "كغ", value: $p.weight, step: 0.5, range: 30...300, digits: 1)
            ValueRow(title: "الوزن المستهدف", unit: "كغ", value: $p.goalWeight, step: 0.5, range: 30...300, digits: 1)
            let bmi = p.weight / pow(p.height / 100, 2)
            if bmi.isFinite && bmi > 0 {
                HStack {
                    Text("مؤشر كتلة الجسم")
                    Spacer()
                    Text(Fmt.n(bmi, digits: 1) + " · " + Nutrition.bmiLabel(bmi)).font(.headline)
                }
                .card()
            }
        }
    }
}

private struct ValueRow: View {
    let title: String
    let unit: String
    @Binding var value: Double
    let step: Double
    let range: ClosedRange<Double>
    var digits = 1

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(unit).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button { value = max(range.lowerBound, value - step) } label: {
                Image(systemName: "minus").frame(width: 40, height: 40)
            }
            .buttonStyle(SoftButton())
            NumberField(placeholder: "0", value: $value, digits: digits)
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .multilineTextAlignment(.center)
                .frame(width: 92)
            Button { value = min(range.upperBound, value + step) } label: {
                Image(systemName: "plus").frame(width: 40, height: 40)
            }
            .buttonStyle(SoftButton())
        }
        .card(14)
    }
}

private struct ActivityStep: View {
    @Binding var p: Profile
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            StepTitle(title: "نشاطك اليومي", subtitle: gw("اختاري الأقرب إلى أسبوعكِ المعتاد مع التمارين الجديدة.", "اختر الأقرب إلى أسبوعك المعتاد مع التمارين الجديدة."))
            ForEach(Activity.allCases) { a in
                OptionCard(title: a.title, detail: a.detail, icon: icon(a), selected: p.activity == a) {
                    p.activity = a
                }
            }
        }
    }

    private func icon(_ a: Activity) -> String {
        switch a {
        case .sedentary: return "chair.lounge.fill"
        case .light: return "figure.walk"
        case .moderate: return "figure.strengthtraining.traditional"
        case .active: return "figure.run"
        case .athlete: return "bolt.heart.fill"
        }
    }
}

private struct GoalStep: View {
    @Binding var p: Profile
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            StepTitle(title: gw("ما هدفكِ؟", "ما هدفك؟"), subtitle: gw("نضبط السعرات والبروتين وفق هدفكِ، ويمكنكِ تغييره في أي وقت.", "نضبط السعرات والبروتين وفق هدفك، ويمكنك تغييره في أي وقت."))
            ForEach(Goal.allCases) { g in
                OptionCard(title: g.title, detail: g.detail, icon: g.icon, selected: p.goal == g) {
                    p.goal = g
                }
            }
        }
    }
}

private struct OptionCard: View {
    let title: String
    let detail: String
    let icon: String
    let selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(selected ? Color.white : Theme.primary)
                    .frame(width: 44, height: 44)
                    .background(selected ? Theme.primary : Theme.soft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).foregroundStyle(Color.primary)
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? Theme.primary : Color.secondary.opacity(0.5))
            }
            .padding(14)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(selected ? Theme.primary : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct ResultStep: View {
    @Binding var p: Profile
    var body: some View {
        let t = Nutrition.targets(p)
        VStack(alignment: .leading, spacing: 16) {
            StepTitle(title: "خطتك جاهزة" + (p.name.isEmpty ? "" : " يا " + p.name),
                      subtitle: gw("هذا احتياجكِ اليومي. ضُبط جدول الوجبات عليه، ويمكنكِ تعديل كل شيء من «حسابي».", "هذا احتياجك اليومي. ضُبط جدول الوجبات عليه، ويمكنك تعديل كل شيء من «حسابي»."))
            VStack(spacing: 6) {
                Text(Fmt.n(t.kcal))
                    .font(.system(size: 64, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                Text("سعرة في اليوم").font(.headline).foregroundStyle(.white.opacity(0.85))
                if abs(t.weeklyChange) >= 0.05 {
                    Text((t.weeklyChange < 0 ? "انخفاض متوقع بنحو " : "زيادة متوقعة بنحو ")
                         + Fmt.n(abs(t.weeklyChange), digits: 1) + " كغ أسبوعيًا")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.white.opacity(0.18), in: Capsule())
                        .padding(.top, 6)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 28)
            .background(Theme.hero, in: RoundedRectangle(cornerRadius: 28, style: .continuous))

            GoalPaceCard(profile: $p)
            TargetsView(targets: t, profile: p, showHeadline: false).card()
        }
    }
}
