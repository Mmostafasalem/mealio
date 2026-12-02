import SwiftUI

/// "What do you eat?": every diet, religious rule, allergy and health goal in four
/// groups, each with a plain line saying what it does. The list is long, so it scrolls
/// inside the scaffold (like the foods screen) and can be searched.
struct DietaryPreferencesView: View {

    @Bindable var vm: OnboardingViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        OnboardingScaffold(vm: vm, step: .diet, title: "What do you eat?",
                           subtitle: "Pick any that apply, or none. Suggestions can contain mistakes; always check ingredients and allergens before eating.",
                           contentPadding: 0) {
            DietPickerList(selected: vm.selectedPreferences, onToggle: { vm.togglePreference($0) },
                           horizontalPadding: Spacing.xl)
        } footer: {
            note
                .animation(reduceMotion ? .none : .snappyValue, value: vm.selectedPreferences.count)
            // No minimum required — dietary preferences are optional.
            OnboardingNextButton(vm: vm, from: .diet, identifier: "onboarding.diet.continue")
        }
    }

    private var note: some View {
        let chosen = vm.selectedPreferences.ordered
        return HStack(spacing: Spacing.sm) {
            Image(systemName: chosen.isEmpty ? "info.circle" : "checkmark.shield.fill")
            // Each diet's name in the app's language (the joined line is no key of its own).
            Text(verbatim: chosen.isEmpty
                 ? "Nothing chosen: every kind of food is included.".localizedForApp
                 : chosen.count <= 3 ? chosen.map(\.displayName.localizedForApp).joined(separator: ", ")
                 : String(localized: "\(chosen.count) chosen", bundle: .app))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .contentTransition(.numericText())
        }
        .font(.footnote)
        .foregroundStyle(chosen.isEmpty ? Color.labelSecondary : Color.labelPrimary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("onboarding.diet.note")
    }
}

#Preview {
    NavigationStack { DietaryPreferencesView(vm: OnboardingViewModel()) }
}
