import SwiftUI

/// Toggleable pill chip for dietary preference selection.
struct DietChipView: View {

    let preference: DietaryPreference
    let isSelected: Bool
    let onTap: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: {
            onTap()
        }) {
            HStack(spacing: Spacing.xs) {
                Image(systemName: preference.sfSymbol)
                    .font(.caption.weight(.medium))
                    .accessibilityHidden(true)
                Text(preference.displayName)
                    .font(.subheadline)
                    .fontWeight(.medium)
            }
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)
            .frame(minHeight: 44)
            .background(Color.surfaceSecondary, in: Capsule())
            .foregroundStyle(Color.labelPrimary)
            .selectionOutline(isSelected, cornerRadius: .infinity)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isSelected)
        .animation(reduceMotion ? .reducedFade : .snappyValue, value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("onboarding.diet.\(preference.rawValue)")
    }
}

#Preview {
    HStack {
        DietChipView(preference: .vegan, isSelected: true, onTap: {})
        DietChipView(preference: .glutenFree, isSelected: false, onTap: {})
    }
    .padding()
}
