import SwiftUI

/// Profile › Goals & targets › Change daily targets: the daily calorie goal and
/// the protein, carbs and fat targets, each starting at what is in use now.
/// Save keeps them for Home, Meals, widgets and the planner; "Use recommended"
/// goes back to Nourlo's numbers for the body stats and goal.
struct EditTargetsView: View {
    @Bindable var vm: ProfileViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var calories: Double = 2000
    @State private var protein = 0
    @State private var carbs = 0
    @State private var fat = 0
    /// Once a macro is changed by hand, a new calorie goal no longer re-splits the macros.
    @State private var macrosEdited = false
    @State private var isReady = false

    @ScaledMetric(relativeTo: .body) private var iconColumn: CGFloat = 28
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let calorieRange = Double(TargetOverrides.calorieRange.lowerBound)...Double(TargetOverrides.calorieRange.upperBound)

    private var kcal: Int { Int(calories.rounded()) }
    private var recommendedKcal: Int { vm.recommendedCalories }
    private var recommendedMacros: BMRCalculator.MacroTargets { vm.recommendedMacros(calories: kcal) }
    private var floor: Int { BMRCalculator.safetyFloor(for: vm.profile.gender) }

    var body: some View {
        List {
            Section {
                VStack(spacing: Spacing.sm) {
                    (dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
                                                         : AnyLayout(HStackLayout())) {
                        Label("Daily goal", systemImage: "target")
                        if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                        TypeNumberButton(title: "Daily goal", unit: "kcal", current: "\(kcal)",
                                         hint: String(localized: "Enter calories a day, from \(TargetOverrides.calorieRange.lowerBound) to \(TargetOverrides.calorieRange.upperBound).", bundle: .app),
                                         keyboard: .numberPad, identifier: "targets.calories.type") { text in
                            guard let n = TypedNumber.parse(text) else { return }
                            calories = TypedNumber.fitted(n, range: Self.calorieRange, step: 10)
                        }
                    }
                    Text(String(localized: "\(kcal.formatted()) kcal", bundle: .app))
                        .font(.system(.title, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .animation(.snappyValue, value: kcal)
                        .accessibilityIdentifier("targets.calories.value")
                    RulerPicker(value: $calories, range: Self.calorieRange, step: 10,
                                majorEvery: 10, midEvery: 5, spacing: 8,
                                tickLabel: { "\(Int($0))" },
                                accessibilityName: "Daily calorie goal",
                                spokenValue: { String(localized: "\(Int($0)) kilocalories", bundle: .app) })
                        .frame(height: 96)
                }
                .padding(.vertical, Spacing.xs)
            } header: {
                Text("Calories")
            } footer: {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(String(localized: "Recommended for you: \(recommendedKcal.formatted()) kcal a day.", bundle: .app))
                    if kcal < floor {
                        Label(String(localized: "This is below \((floor).formatted()) kcal, the least Nourlo plans for without a doctor's advice.", bundle: .app),
                              systemImage: "exclamationmark.circle.fill")
                            .foregroundStyle(Color.brandDanger)
                    }
                }
            }

            Section {
                macroRow("Protein", symbol: "fish", value: $protein, recommended: recommendedMacros.proteinG, id: "protein")
                macroRow("Carbs", symbol: "leaf", value: $carbs, recommended: recommendedMacros.carbsG, id: "carbs")
                macroRow("Fat", symbol: "drop", value: $fat, recommended: recommendedMacros.fatG, id: "fat")
            } header: {
                Text("Macros a day")
            } footer: {
                let sum = TargetOverrides.kcal(protein: protein, carbs: carbs, fat: fat)
                Text(String(localized: "These add up to about \(sum.formatted()) kcal (protein and carbs 4 kcal a gram, fat 9).", bundle: .app))
            }

            Section {
                Button {
                    save()
                } label: {
                    Text("Save targets")
                        .primaryButtonLabel()
                        .contentShape(Capsule())
                }
                .buttonStyle(ScalePressStyle())
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                .accessibilityIdentifier("targets.save")
            }

            // Its own card: in the Save button's section the card's square top showed
            // behind the lower half of the pill.
            Section {
                Button {
                    vm.useRecommendedTargets()
                    load()
                } label: {
                    Label("Use recommended", systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .disabled(vm.targetOverrides.isEmpty && !differsFromRecommended)
                .accessibilityIdentifier("targets.useRecommended")
            } footer: {
                Text(vm.targetOverrides.isEmpty
                     ? "You are using the recommended targets."
                     : "You are using your own targets. Use recommended goes back to Nourlo's numbers for your body stats and goal.")
            }
        }
        .listStyle(.insetGrouped)
        .profileCanvas()
        .navigationTitle("Daily targets")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if !isReady { load() } }
        .onChange(of: kcal) { _, _ in
            guard isReady, !macrosEdited else { return }
            let split = recommendedMacros
            protein = split.proteinG; carbs = split.carbsG; fat = split.fatG
        }
    }

    private var differsFromRecommended: Bool {
        kcal != recommendedKcal || protein != recommendedMacros.proteinG
            || carbs != recommendedMacros.carbsG || fat != recommendedMacros.fatG
    }

    private func load() {
        calories = Double(vm.profile.dailyCalorieGoal)
        let current = vm.currentMacros
        protein = current.proteinG; carbs = current.carbsG; fat = current.fatG
        macrosEdited = vm.targetOverrides.hasMacros
        isReady = true
    }

    /// Only what differs from the recommendation is kept as typed, so a later
    /// change of body stats still moves the rest.
    private func save() {
        let split = recommendedMacros
        vm.setTargets(TargetOverrides(
            calories: kcal == recommendedKcal ? nil : kcal,
            proteinG: protein == split.proteinG ? nil : protein,
            carbsG: carbs == split.carbsG ? nil : carbs,
            fatG: fat == split.fatG ? nil : fat))
        dismiss()
    }

    @ViewBuilder
    private func macroRow(_ title: String, symbol: String, value: Binding<Int>, recommended: Int, id: String) -> some View {
        let range = TargetOverrides.macroRange
        let edited = Binding<Int>(get: { value.wrappedValue },
                                  set: { value.wrappedValue = $0; macrosEdited = true })
        let amount = Text("\(value.wrappedValue) g" as String)
            .fontWeight(.semibold)
            .monospacedDigit()
            .foregroundStyle(Color.labelPrimary)
            .contentTransition(.numericText())
            .animation(.snappyValue, value: value.wrappedValue)
            .accessibilityIdentifier("targets.\(id).value")
        let note = Text(String(localized: "Recommended \(recommended) g", bundle: .app))
            .font(.caption).foregroundStyle(Color.labelSecondary)
        if dynamicTypeSize.isAccessibilitySize {
            // Large text: name, amount and note get the full width with the − / + under them;
            // beside the stepper "Recommended" broke mid-word.
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(title)
                amount
                note
                Stepper(value: edited, in: range, step: 5) { Text(title) }
                    .labelsHidden()
                    .accessibilityValue(String(localized: "\(value.wrappedValue) grams, recommended \(recommended)", bundle: .app))
                    .accessibilityIdentifier("targets.\(id)")
            }
        } else {
            Stepper(value: edited, in: range, step: 5) {
                // The list's own Label column (28 pt icon + 12), so the name starts in the same
                // column as "Daily goal" above; a Stepper's label doesn't get the list's Label style.
                HStack(spacing: Spacing.md) {
                    Image(systemName: symbol).foregroundStyle(Color.brandPrimary).frame(width: iconColumn)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                        Text(title)
                        note
                    }
                    Spacer(minLength: Spacing.sm)
                    amount
                }
            }
            .accessibilityValue(String(localized: "\(value.wrappedValue) grams, recommended \(recommended)", bundle: .app))
            .accessibilityIdentifier("targets.\(id)")
        }
    }
}
