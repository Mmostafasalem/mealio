import SwiftUI

/// Profile › Meal plan › Daily calorie split: how the day's calories are shared
/// between breakfast, lunch, dinner and a snack. Every day of the plan follows it.
struct MealSplitView: View {
    @State private var split = MealSplit.current
    @State private var saved = MealSplit.current
    @State private var appState = AppState.shared

    private var target: Int {
        // Without BMR data yet, the profile's own goal, not a made-up 2,000 kcal.
        appState.bmrData?.calories(forGoal: appState.userProfile.weightGoal.rawValue)
            ?? (appState.userProfile.dailyCalorieGoal > 0 ? appState.userProfile.dailyCalorieGoal : 2000)
    }

    var body: some View {
        Form {
            Section {
                ForEach(MealSplit.presets, id: \.name) { preset in
                    Button { split = preset.split } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                                Text(preset.name).foregroundStyle(Color.labelPrimary)
                                Text(describe(preset.split)).font(.caption).foregroundStyle(Color.labelSecondary)
                            }
                            Spacer()
                            if split == preset.split {
                                Image(systemName: "checkmark")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Color.labelPrimary)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                    .accessibilityAddTraits(split == preset.split ? .isSelected : [])
                    .accessibilityIdentifier("mealSplit.preset.\(preset.name)")
                }
            } header: { Text("Choose a split") }

            Section {
                row("Breakfast", $split.breakfast, range: 5...60)
                row("Lunch", $split.lunch, range: 5...60)
                row("Dinner", $split.dinner, range: 5...60)
                row("Snack", $split.snack, range: 0...30)
            } header: {
                Text("Or set your own")
            } footer: {
                if split.total != 100 {
                    Label(String(localized: "These add up to \(split.total)%. Make them add up to 100% to save.", bundle: .app),
                          systemImage: "exclamationmark.circle.fill")
                        .foregroundStyle(Color.brandDanger)
                } else {
                    Text("Each day of your plan follows this split. A snack of 0% leaves the snack out.")
                }
            }
        }
        .profileCanvas()
        .navigationTitle("Daily calorie split")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { MealSplit.current = split; saved = split }
                    .fontWeight(.semibold)
                    .disabled(!split.isValid || split == saved)
                    .accessibilityIdentifier("mealSplit.save")
            }
        }
    }

    private func row(_ name: String, _ value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        Stepper(value: value, in: range, step: 5) {
            HStack {
                Text(name)
                Spacer()
                Text(String(localized: "\(value.wrappedValue)% · \((target * value.wrappedValue / 100).formatted()) kcal", bundle: .app))
                    .foregroundStyle(Color.labelSecondary).monospacedDigit()
            }
        }
    }

    private func describe(_ s: MealSplit) -> String {
        String(localized: "Breakfast \(s.breakfast)% · lunch \(s.lunch)% · dinner \(s.dinner)%", bundle: .app) + (s.snack > 0 ? String(localized: " · snack \(s.snack)%", bundle: .app) : "")
    }
}
