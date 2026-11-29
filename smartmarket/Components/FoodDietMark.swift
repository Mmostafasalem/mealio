import SwiftUI

/// The small mark on a food the person's diet hides (shown after "Show anyway", and in
/// Shop), and the words that go with it.
enum FoodDietMark {
    /// A warning triangle when an allergy is the reason, otherwise a "not for this diet" sign.
    static func symbol(for diets: [DietaryPreference]) -> String {
        diets.contains(where: \.isAllergy) ? "exclamationmark.triangle.fill" : "nosign"
    }

    /// "Not vegetarian", "Peanut allergy", or "Not for: Vegan, Halal".
    static func text(for diets: [DietaryPreference]) -> String {
        guard let first = diets.first else { return "" }
        if let allergy = diets.first(where: \.isAllergy) { return allergy.displayName }
        return diets.count == 1 ? String(localized: "Not for \(first.displayName)", bundle: .app) : "Not for \(diets.map(\.displayName).joined(separator: ", "))"
    }

    /// For VoiceOver, after the food's name.
    static func spoken(_ diets: [DietaryPreference]) -> String {
        diets.isEmpty ? "" : ", hidden for your diet: " + diets.map(\.displayName).joined(separator: ", ")
    }

    /// The question asked before a food an allergy rules out is added.
    static func allergyWarning(for item: CatalogItem, diets: [DietaryPreference]) -> String {
        let allergies = diets.filter(\.isAllergy).map(\.displayName)
        let reason = allergies.isEmpty ? "your diet" : allergies.joined(separator: " and ")
        return String(localized: "\(item.name.localizedForApp) is hidden because of \(reason). Nourlo will treat it as a food you chose to eat: it can show up in your groceries and meal plan.", bundle: .app)
    }
}

/// The mark as a small capsule, for list rows.
struct FoodDietBadge: View {
    let diets: [DietaryPreference]

    var body: some View {
        // An HStack, not a Label: inside a list row a Label's icon column pushes the words away.
        HStack(spacing: 4) {
            Image(systemName: FoodDietMark.symbol(for: diets))
            Text(FoodDietMark.text(for: diets))
        }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(diets.contains(where: \.isAllergy) ? Color.brandDanger : Color.labelSecondary)
            .lineLimit(1)
            .accessibilityLabel("Hidden for your diet: " + diets.map(\.displayName).joined(separator: ", "))
    }
}
