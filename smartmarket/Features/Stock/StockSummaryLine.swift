import SwiftUI

/// One line under a food on a review card: "From your stock: Bread (150 g left after this)"
/// or "Not in your stock". Logging takes the amount out of that stock item.
struct StockSummaryLine: View {
    let summary: StockSummary

    var body: some View {
        // An inline icon rather than a Label: inside a Form or List a Label takes the list's
        // wide icon column, which pushed this line 50 pt in from the food name above it.
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            Image(systemName: summary.inStock ? "cabinet.fill" : "cabinet")
                .foregroundStyle(summary.inStock ? Color.ringProtein : Color.labelSecondary)
                .accessibilityHidden(true)
            Text(summary.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        // Footnote: supporting text (DESIGN.md keeps caption sizes for credits and units).
        .font(.footnote)
        .foregroundStyle(summary.inStock ? Color.labelPrimary : Color.labelSecondary)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(summary.inStock ? "stockLine.from" : "stockLine.none")
    }
}
