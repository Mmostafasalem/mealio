import SwiftUI
import TipKit

/// The dashboard hero: calorie ring + today's total + macro breakdown.
struct CalorieSummaryCard: View {
    let vm: HomeViewModel
    /// The microphone sits beside Log food (speaking is another way to log).
    var showsVoice = false
    var onLog: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showCalorieDetail = false
    private let logFoodTip = LogFoodTip()

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            // At accessibility sizes Insights goes under the title: beside it, the title
            // read "Calori…" and Insights broke letter by letter.
            let headerLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.md))
                : AnyLayout(HStackLayout(alignment: .center))
            headerLayout {
                VStack(alignment: .leading, spacing: 2) {
                    HomeCardTitle(title: "Calories today", symbol: "flame.fill")
                    Text(vm.consumed > vm.goal
                         ? String(localized: "\((vm.consumed - vm.goal).formatted()) kcal over", bundle: .app)
                         : String(localized: "\((vm.goal - vm.consumed).formatted()) kcal left", bundle: .app))
                        .font(.footnote.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Color.labelSecondary)
                        .contentTransition(.numericText())
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                        // Never below the 11 pt floor (13 pt footnote × 0.85).
                        .minimumScaleFactor(0.85)
                        .padding(.leading, HomeGrid.textInset)
                }
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Spacing.sm) }
                NavigationLink { CalorieInsightsView() } label: {
                    HStack(spacing: Spacing.xs) {
                        Image(systemName: "chart.bar.fill")
                        Text("Insights").lineLimit(1)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.labelPrimary)
                    .padding(.horizontal, Spacing.md)
                    .frame(minHeight: 44)
                    .background(Color.brandLight, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(ScalePressStyle())
                .accessibilityLabel("Calorie insights")
                .accessibilityHint("Your calories against your target over 7 and 30 days")
                .accessibilityIdentifier("home.insights")
                .tourTarget(.insights)
            }

            // Rings beside their figures (owner, 28 Nov 2026: "make this smaller, it's taking
            // a lot of space"); stacked only when the text is very large.
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.md))
                : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.lg))
            layout {
                rings
                // Four equal rows, together exactly as tall as the rings beside them.
                VStack(alignment: .leading, spacing: 0) {
                    figure(label: "Calories", value: "\(vm.consumed.formatted())/\(vm.goal.formatted())", unit: "kcal", color: .ringCalories,
                           spoken: String(localized: "Calories: \(vm.consumed) of \(vm.goal) kilocalories", bundle: .app), tooltip: nil)
                    macroFigure(label: "Protein", current: vm.proteinCurrent, goal: vm.proteinGoal, color: .ringProtein,
                                tooltip: String(localized: "Protein builds and repairs muscle. Your target is \(Self.grams(vm.proteinGoal)) g a day: 30% of your daily calories (25% on a keto diet).", bundle: .app))
                    macroFigure(label: "Carbs", current: vm.carbsCurrent, goal: vm.carbsGoal, color: .ringCarbs,
                                tooltip: "Carbohydrates are your body's primary fuel. Choose complex sources like oats, rice, and legumes.")
                    macroFigure(label: "Fat", current: vm.fatCurrent, goal: vm.fatGoal, color: .ringFat,
                                tooltip: "Healthy fats support hormones and brain function. Include olive oil, nuts, and fatty fish.")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(reduceMotion ? nil : .snappyValue, value: vm.consumed)
            }

            // The last seven days against the target; tap for the full history.
            NavigationLink { CalorieInsightsView() } label: {
                let week = CalorieInsights(entries: FoodLogStore.shared.allEntries, target: vm.goal, days: 7, now: vm.now)
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    // Stacked at accessibility sizes, so "avg 1,918 kcal" doesn't break word by word.
                    let header = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
                        : AnyLayout(HStackLayout())
                    header {
                        Text("Last 7 days").font(.footnote.weight(.semibold)).foregroundStyle(Color.labelPrimary)
                        if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                        HStack {
                            Text(week.averageKcal.map { String(localized: "avg \(($0).formatted()) kcal", bundle: .app) } ?? "Nothing logged yet")
                                .font(.footnote.monospacedDigit()).foregroundStyle(Color.labelSecondary)
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                                .foregroundStyle(Color.labelTertiary)
                        }
                    }
                    // Nothing logged in the week: the line alone, not an empty chart.
                    if week.averageKcal != nil {
                        WeekCaloriesMiniChart(insights: week, height: 44)
                    }
                }
                .padding(.horizontal, Spacing.md)
                .padding(.vertical, Spacing.md)
                .frame(minHeight: 44)
                .background(Color.surfaceSecondary.opacity(0.7), in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(ScalePressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens calorie insights")
            .accessibilityIdentifier("home.weekChart")

            // Inline, so it never covers the figures; gone once food is logged.
            TipView(logFoodTip, arrowEdge: .bottom)

            HStack(spacing: Spacing.md) {
                PrimaryButton(title: "Log food", systemImage: "plus", action: onLog)
                    .accessibilityIdentifier("home.logFood")
                    .tourTarget(.logFood)
                if showsVoice {
                    // One tap to speak a command (the same sheet as Nourlo › Log by voice).
                    Button { NotificationCenter.default.post(name: .openVoice, object: nil) } label: {
                        Image(systemName: "mic.fill")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(Color.labelPrimary)
                            .frame(width: 52, height: 52)
                            .background(Color.brandLight, in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(ScalePressStyle())
                    .accessibilityLabel("Log by voice")
                    .accessibilityHint("Say what you ate or want, like two eggs for breakfast. The sheet shows examples.")
                    .accessibilityIdentifier("home.voice")
                    .tourTarget(.voice)
                }
            }
        }
        .padding(Spacing.lg)
        // The three macro "i" buttons share one travelling tooltip bubble.
        .morphTooltipHost()
        .premiumCard(surface: .hero)
        .tourTarget(.calories)
    }

    private static let ringSize: CGFloat = 112

    private var rings: some View {
        Button { showCalorieDetail.toggle() } label: {
            NutritionRingsView(rings: [
                .init(id: "kcal", fraction: Self.fraction(Double(vm.consumed), Double(vm.goal)), color: .ringCalories),
                .init(id: "protein", fraction: Self.fraction(vm.proteinCurrent, vm.proteinGoal), color: .ringProtein),
                .init(id: "carbs", fraction: Self.fraction(vm.carbsCurrent, vm.carbsGoal), color: .ringCarbs),
                .init(id: "fat", fraction: Self.fraction(vm.fatCurrent, vm.fatGoal), color: .ringFat)
            ], size: Self.ringSize, lineWidth: 9, gap: 2.5)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.calorieDetails")
        .popover(isPresented: $showCalorieDetail, attachmentAnchor: .point(.center), arrowEdge: .top) {
            CalorieDetailPopover(vm: vm)
        }
        .accessibilityLabel(String(localized: "Calories: \(vm.consumed) of \(vm.goal) kilocalories", bundle: .app))
        .accessibilityHint("Tap for calorie breakdown")
    }

    static func fraction(_ current: Double, _ goal: Double) -> Double {
        goal > 0 && current.isFinite ? current / goal : 0
    }

    /// Whole grams, rounded to nearest (29.9 g reads 30 g, not 29 g).
    static func grams(_ value: Double) -> Int {
        value.isFinite ? Int(value.rounded()) : 0
    }

    static func macroText(current: Double, goal: Double) -> String {
        "\(grams(current)) / \(grams(goal)) g"
    }

    static func macroAccessibilityText(label: String, current: Double, goal: Double) -> String {
        String(localized: "\(label): \(grams(current)) of \(grams(goal)) grams", bundle: .app)
    }

    private func macroFigure(label: String, current: Double, goal: Double, color: Color, tooltip: String) -> some View {
        figure(label: label, value: "\(Self.grams(current).formatted())/\(Self.grams(goal).formatted())", unit: "g", color: color,
               spoken: Self.macroAccessibilityText(label: label, current: current, goal: goal), tooltip: tooltip)
    }

    /// One line: the ring's colour as a dot, the name, then "eaten/goal" at the trailing end.
    private func figure(label: String, value: String, unit: String, color: Color,
                        spoken: String, tooltip: String?) -> some View {
        // At accessibility sizes the name gets its own line above the figure: side by side
        // the figure squeezed "Protein" down to nothing and "Fat" to "…".
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            HStack(spacing: 0) {
            Circle().fill(color)
                .frame(width: 8, height: 8)
                .padding(.trailing, Spacing.sm)
                .accessibilityHidden(true)
            Text(label)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.labelSecondary)
                .lineLimit(1)
                .accessibilityHidden(true)
            if let tooltip {
                // Keeps its 44pt tap target without stretching the row.
                InfoTooltip(text: tooltip)
                    .padding(.leading, -8)
                    .frame(height: 20)
            }
            }
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Spacing.xs) }
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Text(value)
                    .font(.system(.subheadline, design: .rounded).weight(.bold).monospacedDigit())
                    .foregroundStyle(Color.labelPrimary)
                    .contentTransition(.numericText())
                // Every unit gets the width of the widest one ("kcal"), so the
                // numbers of all four rows end on one line.
                ZStack(alignment: .leading) {
                    Text("kcal").hidden()
                    Text(unit)
                }
                .font(.caption2.weight(.bold))
                .foregroundStyle(Color.labelSecondary)
            }
            .lineLimit(1)
            // 15 pt × 0.75 stays above the 11 pt floor.
            .minimumScaleFactor(0.75)
            .layoutPriority(1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
        }
        .frame(minHeight: Self.ringSize / 4)
    }
}

/// Calorie breakdown shown in the ring's popover.
private struct CalorieDetailPopover: View {
    let vm: HomeViewModel

    var body: some View {
        let remaining = max(vm.goal - vm.consumed, 0)
        let over = max(vm.consumed - vm.goal, 0)
        // Not capped: over the goal reads 115%, matching "kcal over" on the card.
        let pct = vm.goal > 0 ? Int((Double(vm.consumed) / Double(vm.goal) * 100).rounded()) : 0
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("Calorie summary").font(.headline)
            Divider()
            row("Consumed", value: String(localized: "\((vm.consumed).formatted()) kcal", bundle: .app), color: .labelPrimary)
            row("Daily goal", value: String(localized: "\((vm.goal).formatted()) kcal", bundle: .app), color: .labelSecondary)
            row(over > 0 ? "Over by" : "Remaining",
                value: String(localized: "\((over > 0 ? over : remaining).formatted()) kcal", bundle: .app),
                color: over > 0 ? .brandDanger : .brandPrimary)
            Divider()
            Text(String(localized: "\(pct)% of daily goal", bundle: .app)).font(.caption).foregroundStyle(Color.labelSecondary)
        }
        .font(.subheadline)
        .padding(Spacing.lg)
        .frame(minWidth: 210)
        .presentationCompactAdaptation(.popover)
    }

    private func row(_ label: String, value: String, color: Color) -> some View {
        HStack {
            Text(label).foregroundStyle(Color.labelSecondary)
            Spacer()
            Text(value).bold().monospacedDigit().foregroundStyle(color)
        }
    }
}
