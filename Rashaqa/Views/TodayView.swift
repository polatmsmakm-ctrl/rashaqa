import SwiftUI

struct TodayView: View {
    @EnvironmentObject var store: Store
    @Binding var tab: RootTab
    @State private var path: [String] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 16) {
                    Group {
                        SubscriptionReminderCard()
                        HeroCard()
                    }
                    MotivationCard()
                    CheckInCard()
                    CycleTodayCard()
                    WaterCard()
                    Group {
                        RamadanTodayCard()
                        ProteinEveningCard()
                    }
                    StepsCard()
                    TodayWorkoutCard { path.append($0) }
                    NextMealCard(tab: $tab)
                    WeekCard()
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 84)   // room under the last card for the floating assistant button
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle(title)
            .navigationDestination(for: String.self) { WorkoutDetailView(workoutId: $0) }
        }
    }

    private var title: String {
        let name = store.d.profile?.name.trimmingCharacters(in: .whitespaces) ?? ""
        return Fmt.greeting(Date()) + (name.isEmpty ? "" : "، " + name)
    }
}

// MARK: - Calories

private struct HeroCard: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var counter = StepCounter.shared
    @AppStorage(WalkBonus.key) private var addWalk = true

    var body: some View {
        let day = Fmt.dayKey(Date())
        let t = store.targets
        let eaten = store.totals(day)
        let walk: Double = addWalk ? WalkBonus.today(counter, person: WalkBody(store)) : 0
        let target = (t?.kcal ?? 2000) + walk
        let left = target - eaten.kcal

        VStack(alignment: .leading, spacing: 18) {
            Text(Fmt.longDate(Date()))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))

            HStack(spacing: 20) {
                ZStack {
                    Ring(progress: eaten.kcal / max(target, 1), color: .white,
                         track: .white.opacity(0.25), width: 14)
                    VStack(spacing: 2) {
                        Text(Fmt.n(abs(left)))
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                        Text(left >= 0 ? "سعرة متبقية" : "سعرة زائدة")
                            .font(.caption.weight(.medium))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                }
                .frame(width: 140, height: 140)

                VStack(alignment: .leading, spacing: 12) {
                    HeroStat(title: HeroCard.goalTitle(walk), value: Fmt.n(target) + " سعرة")
                    HeroStat(title: gw("أكلتِ", "أكلت"), value: Fmt.n(eaten.kcal) + " سعرة")
                    HeroStat(title: "تمرين اليوم", value: store.workout(on: Date())?.title ?? "راحة")
                }
                Spacer(minLength: 0)
            }

            VStack(spacing: 10) {
                HeroMacro(title: "بروتين", value: eaten.p, target: t?.protein ?? 100)
                HeroMacro(title: "نشويات", value: eaten.c, target: t?.carbs ?? 200)
                HeroMacro(title: "دهون", value: eaten.f, target: t?.fat ?? 60)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.hero, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

extension HeroCard {
    static func goalTitle(_ walk: Double) -> String {
        guard walk > 0 else { return "هدف اليوم" }
        let w: String = Fmt.n(walk)
        return "هدف اليوم · +" + w + " مشي"
    }
}

private struct HeroStat: View {
    let title: String
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.white.opacity(0.75))
            Text(value).font(.headline).foregroundStyle(.white).monospacedDigit()
        }
    }
}

private struct HeroMacro: View {
    let title: String
    let value: Double
    let target: Double
    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 48, alignment: .leading)
            Bar(progress: target > 0 ? value / target : 0, color: .white, track: .white.opacity(0.25), height: 7)
            Text(Fmt.n(value) + "/" + Fmt.n(target) + " غ")
                .font(.caption.weight(.medium))
                .foregroundStyle(.white.opacity(0.9))
                .monospacedDigit()
                .frame(width: 78, alignment: .trailing)
        }
    }
}

// MARK: - Water

private struct WaterCard: View {
    @EnvironmentObject var store: Store

    var body: some View {
        let day = Fmt.dayKey(Date())
        let ml = store.water(day)
        let target = Int(store.targets?.water ?? 2000)
        let cups = min(max(1, target / 250), 14)
        let filled = ml / 250

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("الماء", systemImage: "drop.fill")
                    .font(.headline)
                    .foregroundStyle(Theme.water)
                Spacer()
                Text(Fmt.n(Double(ml) / 1000, digits: 2) + " من " + Fmt.n(Double(target) / 1000, digits: 1) + " لتر")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            HStack(spacing: 4) {
                ForEach(0..<cups, id: \.self) { i in
                    Button {
                        let next = (i == filled - 1) ? i * 250 : (i + 1) * 250
                        store.setWater(next, day: day)
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        Image(systemName: i < filled ? "drop.fill" : "drop")
                            .font(.title3)
                            .foregroundStyle(Theme.water.opacity(i < filled ? 1 : 0.45))
                            .frame(maxWidth: .infinity, minHeight: 40)
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack {
                Text("كل قطرة = كوب 250 مل")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button { store.setWater(ml - 250, day: day) } label: { Image(systemName: "minus") }
                    .buttonStyle(SoftButton(color: Theme.water))
                    .disabled(ml == 0)
                Button { store.setWater(ml + 250, day: day) } label: { Label("كوب", systemImage: "plus") }
                    .buttonStyle(SoftButton(color: Theme.water))
            }
        }
        .card()
    }
}

// MARK: - Training

struct WorkoutBadge: View {
    let workout: Workout?
    var size: CGFloat = 52

    var body: some View {
        let color: Color = workout == nil ? .gray : (workout!.isLower ? Theme.primary : Theme.upper)
        Image(systemName: workout == nil ? "figure.walk" : (workout!.isLower ? "figure.step.training" : "figure.strengthtraining.traditional"))
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color, in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}

private struct TodayWorkoutCard: View {
    @EnvironmentObject var store: Store
    var open: (String) -> Void

    var body: some View {
        let day = Fmt.dayKey(Date())
        if let w = store.workout(on: Date()) {
            Button { open(w.id) } label: {
                HStack(spacing: 14) {
                    WorkoutBadge(workout: w)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("تمرين اليوم").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(w.title + " · " + w.subtitle).font(.headline)
                        Text(Fmt.int(w.exercises.count) + " تمارين · " + Fmt.int(w.minutes) + " دقيقة تقريباً")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if store.isFinished(w.id, day: day) {
                        Image(systemName: "checkmark.seal.fill").font(.title2).foregroundStyle(Theme.good)
                    } else {
                        Image(systemName: "chevron.forward").foregroundStyle(.tertiary)
                    }
                }
                .card()
            }
            .buttonStyle(.plain)
        } else {
            HStack(spacing: 14) {
                WorkoutBadge(workout: nil)
                VStack(alignment: .leading, spacing: 4) {
                    Text("يوم راحة").font(.headline)
                    Text("مشي خفيف 30 دقيقة أو 8000 خطوة يكفي اليوم، فالعضلات تُبنى أثناء الراحة.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .card()
        }
    }
}

// MARK: - Meal plan

private struct NextMealCard: View {
    @EnvironmentObject var store: Store
    @Binding var tab: RootTab

    var body: some View {
        let day = Fmt.dayKey(Date())
        let index = Fmt.weekday(Date()) - 1
        let meals = store.d.plan.indices.contains(index) ? store.d.plan[index].meals : []
        let next = meals.first { !store.isLogged($0, day: day) }

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(gw("وجبتكِ التالية", "وجبتك التالية"), systemImage: "fork.knife")
                    .font(.headline)
                    .foregroundStyle(Theme.primary)
                Spacer()
                Button("الجدول كاملًا") { tab = .plan }
                    .font(.subheadline.weight(.semibold))
            }
            if let m = next {
                let macros = store.planMacros(m)
                HStack {
                    Text(m.title).font(.title3.bold())
                    Spacer()
                    Text(Fmt.n(macros.kcal) + " سعرة").font(.subheadline.weight(.semibold)).monospacedDigit()
                }
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(m.items) { it in
                        if let f = store.food(it.food) {
                            HStack {
                                Text(f.name)
                                Spacer()
                                Text(Store.amountLabel(f, it.grams)).foregroundStyle(.secondary)
                            }
                            .font(.subheadline)
                        }
                    }
                }
                Button {
                    store.logPlanMeal(m, day: day)
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                } label: {
                    Label(gw("أكلتها، سجّليها", "أكلتها، سجّلها"), systemImage: "checkmark.circle.fill")
                }
                .buttonStyle(FilledButton())
            } else if meals.isEmpty {
                Text("لا يوجد جدول لهذا اليوم.").foregroundStyle(.secondary)
            } else {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.good).font(.title2)
                    Text(gw("سجّلتِ كل وجبات اليوم. أحسنتِ!", "سجّلت كل وجبات اليوم. أحسنت!")).font(.subheadline.weight(.semibold))
                }
            }
        }
        .card()
    }
}

// MARK: - Last 7 days

private struct WeekCard: View {
    @EnvironmentObject var store: Store

    var body: some View {
        let target = store.targets?.kcal ?? 2000
        let days: [Date] = (0..<7).map { Fmt.addDays(Date(), $0 - 6) }

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("آخر 7 أيام").font(.headline)
                Spacer()
                Text("تمارين الأسبوع: " + Fmt.int(store.sessionsThisWeek()) + " من " + Fmt.int(store.plannedPerWeek))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(days, id: \.self) { date in
                    let key = Fmt.dayKey(date)
                    let kcal = store.totals(key).kcal
                    let ratio = min(kcal / max(target, 1), 1.3)
                    VStack(spacing: 6) {
                        Text(kcal > 0 ? Fmt.n(kcal) : "")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 6).fill(Theme.field)
                            RoundedRectangle(cornerRadius: 6)
                                .fill(kcal > target * 1.05 ? Theme.carbs : Theme.primary)
                                .frame(height: CGFloat(ratio / 1.3) * 90)
                        }
                        .frame(height: 90)
                        Image(systemName: store.trained(on: key) ? "dumbbell.fill" : "circle")
                            .font(.system(size: 9))
                            .foregroundStyle(store.trained(on: key) ? Theme.good : Color.secondary.opacity(0.4))
                        Text(Fmt.weekdaysShort[Fmt.weekday(date) - 1])
                            .font(.system(size: 11, weight: key == Fmt.dayKey(Date()) ? .bold : .regular))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            HStack(spacing: 14) {
                Label("ضمن الهدف", systemImage: "square.fill").foregroundStyle(Theme.primary)
                Label("فوق الهدف", systemImage: "square.fill").foregroundStyle(Theme.carbs)
                Label("يوم تمرين", systemImage: "dumbbell.fill").foregroundStyle(Theme.good)
            }
            .font(.caption)
        }
        .card()
    }
}
