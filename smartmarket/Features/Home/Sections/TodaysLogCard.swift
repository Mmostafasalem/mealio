import SwiftUI

/// Today's food log grouped by meal slot, with quick add/remove.
struct TodaysLogCard: View {
    let vm: HomeViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(spacing: Spacing.md) {
                // Title on one line, the remaining calories under it.
                VStack(alignment: .leading, spacing: 2) {
                    HomeCardTitle(title: "Today's log", symbol: "list.bullet.clipboard.fill")
                    Text(vm.consumed > vm.goal
                         ? String(localized: "\((vm.consumed - vm.goal).formatted()) kcal over", bundle: .app)
                         : String(localized: "\((vm.goal - vm.consumed).formatted()) kcal left", bundle: .app))
                        .font(.footnote.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(Color.labelSecondary)
                        .contentTransition(.numericText())
                        .padding(.leading, HomeGrid.textInset)
                }
                Spacer(minLength: Spacing.sm)
                GooMenu(items: Self.quickAddItems, accessibilityLabel: "Add food to a meal") { item in
                    if let slot = MealSlot(rawValue: item.id) { vm.openLog(slot: slot) }
                }
            }
            // The menu's bubbles pour down over the rows below.
            .zIndex(1)

            ForEach(Array(MealSlot.allCases.enumerated()), id: \.element) { idx, slot in
                MealSlotRow(
                    slot: slot,
                    entries: vm.entries(for: slot),
                    onAdd: { vm.openLog(slot: slot) },
                    // Removed at once; Home offers Undo for a few seconds.
                    onDelete: { entry in withAnimation(reduceMotion ? nil : .snappyValue) { vm.removeLog(entry) } }
                )
                if idx < MealSlot.allCases.count - 1 {
                    Divider().padding(.leading, HomeGrid.textInset)
                }
            }
        }
        .padding(Spacing.lg)
        .premiumCard()
        .animation(reduceMotion ? nil : .snappyValue, value: vm.consumed)
    }

    /// Goo menu bubbles, one per meal slot (ids are `MealSlot` raw values).
    static let quickAddItems: [GooMenuItem] = [
        GooMenuItem(id: MealSlot.breakfast.rawValue, title: MealSlot.breakfast.title, systemImage: "sunrise"),
        GooMenuItem(id: MealSlot.lunch.rawValue, title: MealSlot.lunch.title, systemImage: "sun.max"),
        GooMenuItem(id: MealSlot.dinner.rawValue, title: MealSlot.dinner.title, systemImage: "moon"),
        GooMenuItem(id: MealSlot.snack.rawValue, title: MealSlot.snack.title, systemImage: "sparkles"),
    ]
}

/// One meal slot with its logged entries.
struct MealSlotRow: View {
    let slot: MealSlot
    let entries: [FoodLogEntry]
    let onAdd: () -> Void
    let onDelete: (FoodLogEntry) -> Void

    private var kcal: Int { entries.reduce(0) { $0 + $1.calories } }

    /// "150 g", "0.25 serving", "2 servings".
    static func amountText(_ entry: FoodLogEntry) -> String {
        // Grams and millilitres to one decimal at most; servings keep quarters ("0.25").
        guard entry.amountUnit == "serving" else { return NumberText.amount(entry.amount, unit: entry.amountUnit) }
        let number = entry.amount.formatted(.number.precision(.fractionLength(0...2)))
        return entry.amount > 1 ? String(localized: "\(number) servings", bundle: .app) : String(localized: "\(number) serving", bundle: .app)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(spacing: HomeGrid.gap) {
                Image(systemName: slot.sfSymbol)
                    .font(.footnote.weight(.semibold))
                    // Sits in the 24 pt icon column: grows with the text only up to xLarge.
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    .foregroundStyle(Color.labelPrimary)
                    .frame(width: HomeGrid.icon, height: HomeGrid.icon)
                    .background(Color.surfaceSecondary, in: Circle())

                Text(slot.title).font(.subheadline).fontWeight(.semibold)
                Spacer()
                if kcal > 0 {
                    Text(String(localized: "\((kcal).formatted()) kcal", bundle: .app))
                        .font(.footnote).fontWeight(.semibold)
                        .foregroundStyle(Color.labelSecondary).monospacedDigit()
                        .contentTransition(.numericText())
                }
                Button(action: onAdd) {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Color.labelPrimary)
                }
                .buttonStyle(.plain)
                // 44pt target, with the glyph on the card's right edge.
                .frame(width: 44, height: 44, alignment: .trailing)
                .contentShape(Rectangle())
                .accessibilityLabel(String(localized: "Add to \(slot.title.localizedForApp)", bundle: .app))
            }

            ForEach(entries) { entry in
                HStack(spacing: Spacing.sm) {
                    // The row's text reads as one element; the button stays a
                    // separate control for VoiceOver, Voice Control and Switch Control.
                    HStack(spacing: Spacing.sm) {
                        // Name only: where the numbers come from is shown in the food's own detail view.
                        // What was eaten is this card's content: footnote, not fine print.
                        Text(verbatim: entry.name.localizedForApp).font(.footnote).foregroundStyle(Color.labelPrimary).lineLimit(2)
                        Spacer(minLength: Spacing.sm)
                        Text(Self.amountText(entry)).font(.caption).foregroundStyle(Color.labelSecondary)
                            .lineLimit(1)
                        Text(String(localized: "\((entry.calories).formatted()) kcal", bundle: .app))
                            .font(.caption).fontWeight(.semibold)
                            .lineLimit(1)
                            .foregroundStyle(Color.labelSecondary).monospacedDigit()
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(entry.name.localizedForApp), \(Self.amountText(entry)), \(entry.calories) kilocalories")
                    Button { onDelete(entry) } label: {
                        Image(systemName: "minus.circle.fill")
                            .font(.body)
                            .foregroundStyle(Color.brandDanger.opacity(0.7))
                    }
                    .buttonStyle(.plain)
                    .frame(width: 44, height: 44, alignment: .trailing)
                    .contentShape(Rectangle())
                    .accessibilityLabel(String(localized: "Remove \(entry.name.localizedForApp)", bundle: .app))
                }
                .padding(.leading, HomeGrid.textInset)
            }
        }
    }
}
