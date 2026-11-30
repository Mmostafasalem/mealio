import SwiftUI

/// Change the weight goal (and the loss pace) after onboarding. Each choice
/// saves at once and recomputes the daily targets the same way onboarding does.
struct EditGoalView: View {

    @Bindable var vm: ProfileViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var iconColumn: CGFloat = 22
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        List {
            Section {
                ForEach(vm.availableGoals) { goal in
                    choiceRow(symbol: goal.sfSymbol, title: goal.displayName, subtitle: goal.description,
                              trailing: String(localized: "\(vm.targets(goal: goal).dailyGoal.formatted()) kcal", bundle: .app),
                              isSelected: vm.profile.weightGoal == goal) { vm.setGoal(goal) }
                }
            } header: {
                Text("Goal")
            } footer: {
                if !vm.allowsWeightLoss { MinorGoalNote().padding(.top, Spacing.sm) }
            }

            if vm.profile.weightGoal == .lose {
                Section {
                    ForEach(LossPace.allCases) { pace in
                        choiceRow(symbol: PaceStyle.symbol(for: pace), title: pace.displayName,
                                  subtitle: vm.isCappedBySafetyFloor(pace) ? "Kept from going too low" : nil,
                                  trailing: PaceStyle.deficitText(vm.effectiveDeficit(for: pace)),
                                  isSelected: vm.profile.lossPace == pace) { vm.setPace(pace) }
                    }
                } header: {
                    Text("Pace")
                } footer: {
                    if vm.isCappedBySafetyFloor(vm.profile.lossPace) { SafeFloorNote().padding(.top, Spacing.sm) }
                }
            }

            Section {
                HStack {
                    Text("Your daily target")
                    Spacer()
                    Text(String(localized: "\(vm.profile.dailyCalorieGoal.formatted()) kcal", bundle: .app))
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .foregroundStyle(Color.brandPrimary)
                        .contentTransition(.numericText())
                        .animation(.snappyValue, value: vm.profile.dailyCalorieGoal)
                }
                .accessibilityElement(children: .combine)
            } footer: {
                if vm.targetOverrides.calories != nil {
                    Text("You set your own daily goal, so it stays as it is. Use recommended in Change daily targets to follow your goal again.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .profileCanvas()
        .navigationTitle("Goal")
        .navigationBarTitleDisplayMode(.inline)
        .animation(reduceMotion ? .reducedFade : .snappyValue, value: vm.profile.weightGoal)
    }

    private func choiceRow(symbol: String, title: String, subtitle: String?, trailing: String,
                           isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Spacing.sm) {
                Image(systemName: symbol)
                    .foregroundStyle(Color.brandPrimary)
                    .frame(width: iconColumn)
                    .accessibilityHidden(true)
                let kcal = Text(trailing)
                    .font(.footnote.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(Color.labelSecondary)
                VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                    Text(title).foregroundStyle(Color.labelPrimary)
                    if let subtitle {
                        Text(subtitle).font(.footnote).foregroundStyle(Color.labelSecondary)
                    }
                    // Large text: the calories join the column instead of squeezing it.
                    if dynamicTypeSize.isAccessibilitySize { kcal }
                }
                Spacer(minLength: Spacing.sm)
                if !dynamicTypeSize.isAccessibilitySize { kcal }
                // The list's own checkmark, as in Activity level, the calorie split and currency;
                // kept in place (hidden) so the kcal column doesn't move when the choice changes.
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.labelPrimary)
                    .opacity(isSelected ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isSelected)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    NavigationStack { EditGoalView(vm: ProfileViewModel()) }
}
