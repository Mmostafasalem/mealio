import SwiftUI

// Home's calm lower half (UX review N07, N21): the next meal only, one grocery
// line and one line for today's workout. The full plan, list and training are a
// tap away in Meals, Shop and Train.

// MARK: - Next meal

/// Today's next meal: the one the clock is at, or the first one after it, skipping
/// meals already logged. Nil once the day's plan is done (or there is no plan).
enum NextMeal {
    /// The day in the order meals are eaten (the plan lists snacks last).
    static let order: [MealSlot] = [.breakfast, .lunch, .snack, .dinner]

    struct Pick: Identifiable, Equatable {
        let slot: MealSlot
        let entry: MealEntry
        var id: String { slot.rawValue + "|" + entry.id }
        static func == (a: Pick, b: Pick) -> Bool { a.id == b.id }
    }

    static func entries(_ plan: MealPlan, _ slot: MealSlot) -> [MealEntry] {
        switch slot {
        case .breakfast: return plan.breakfast
        case .lunch: return plan.lunch
        case .snack: return plan.snacks
        case .dinner: return plan.dinner
        }
    }

    static func pick(plan: MealPlan?, now: Date, logged: Set<MealSlot>) -> Pick? {
        guard let plan, let start = order.firstIndex(of: MealSlot.suggested(at: now)) else { return nil }
        for slot in order[start...] where !logged.contains(slot) {
            if let entry = entries(plan, slot).first { return Pick(slot: slot, entry: entry) }
        }
        return nil
    }
}

/// The next meal on today's plan, one tap from its ingredients, recipe and logging,
/// with "See today's plan" for the rest of the day.
struct NextMealCard: View {
    let vm: HomeViewModel
    /// Logged meals are passed over only when food tracking is on.
    var tracking = true
    /// First on Home (tracking off): it gets its own "View meal" button.
    var leads = false
    @State private var open: NextMeal.Pick?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var next: NextMeal.Pick? {
        NextMeal.pick(plan: vm.mealPlan, now: vm.now, logged: tracking ? vm.loggedSlots : [])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HomeCardTitle(title: "Next meal", symbol: "fork.knife")

            if let next {
                Button { open = next } label: { NextMealRow(pick: next) }
                    .buttonStyle(ScalePressStyle())
                    .accessibilityHint("Shows the ingredients and the recipe")
                    .accessibilityIdentifier("home.nextMeal")
                if leads {
                    HomeSectionButton(title: "View meal", symbol: "list.bullet", section: .meals) { open = next }
                        .accessibilityIdentifier("home.viewMeal")
                }
            } else if vm.mealPlan == nil && vm.isLoading {
                RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)
                    .fill(Color.surfaceSecondary)
                    .frame(height: 52)
                    .shimmer(active: !reduceMotion)
                    .accessibilityHidden(true)
            } else {
                Text(vm.mealPlan == nil
                     ? "Your plan builds itself from your shopping list and the food At home."
                     : "That's all for today's plan.")
                    .font(.subheadline)
                    .foregroundStyle(Color.labelSecondary)
                    .padding(.leading, HomeGrid.textInset)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider().padding(.leading, HomeGrid.textInset)

            Button { AppRouter.shared.open(.meals) } label: {
                HStack(spacing: Spacing.sm) {
                    Text("See today's plan")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.labelPrimary)
                    Spacer(minLength: Spacing.sm)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.labelTertiary)
                        .accessibilityHidden(true)
                }
                .padding(.leading, HomeGrid.textInset)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(ScalePressStyle())
            .accessibilityHint("Opens Meals")
            .accessibilityIdentifier("home.seeTodaysPlan")
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .premiumCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.nextMealCard")
        .sheet(item: $open) { pick in MealReviewSheet(entry: pick.entry, slot: pick.slot) }
    }
}

/// Meal type and calories on one small line, the meal's name under it.
private struct NextMealRow: View {
    let pick: NextMeal.Pick

    var body: some View {
        HStack(spacing: HomeGrid.gap) {
            Image(systemName: pick.slot.sfSymbol)
                .font(.footnote.weight(.semibold))
                // Sits in the 24 pt icon column: grows with the text only up to xLarge.
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                .foregroundStyle(Color.labelPrimary)
                .frame(width: HomeGrid.icon, height: HomeGrid.icon)
                .background(HomeSection.meals.color.opacity(0.35), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "\(pick.slot.title.localizedForApp) · \(pick.entry.calories.formatted()) kcal", bundle: .app))
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Color.labelSecondary)
                Text(verbatim: pick.entry.foodName.localizedForApp)
                    .font(.headline)
                    .foregroundStyle(Color.labelPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(.leading, Spacing.xs)
            Spacer(minLength: Spacing.sm)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.labelTertiary)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Next meal, \(pick.slot.title.localizedForApp): \(pick.entry.foodName.localizedForApp), \(pick.entry.calories) kilocalories", bundle: .app))
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - One-line sections

/// One tappable line on its own card: an icon, a title, a short detail and what a tap does.
struct HomeLine: View {
    let symbol: String
    let title: String
    let detail: String
    var detailColor: Color = .labelSecondary
    /// What a tap does ("View list"), shown at the trailing end.
    let actionTitle: String
    let section: HomeSection
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Button(action: action) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
                : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.md))
            layout {
                HStack(spacing: Spacing.md) {
                    IconTile(symbol: symbol, size: 36, font: .subheadline.weight(.bold),
                             fill: section.color.opacity(0.22), ink: .labelPrimary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.labelPrimary)
                        Text(detail)
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(detailColor)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .multilineTextAlignment(.leading)
                }
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Spacing.sm) }
                HStack(spacing: Spacing.xs) {
                    Text(actionTitle).font(.subheadline.weight(.semibold))
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                        .foregroundStyle(Color.labelTertiary)
                }
                .foregroundStyle(Color.labelPrimary)
                .lineLimit(1)
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .premiumCard()
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(ScalePressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(title.localizedForApp), \(detail)"))
        .accessibilityHint(Text(verbatim: actionTitle.localizedForApp))
        .accessibilityAddTraits(.isButton)
    }
}

/// The week's groceries in one line: spent of the budget and what's left.
struct GroceryLine: View {
    @State private var cart = ShoppingCartService.shared

    static func detail(total: Double, budget: Double, isEmpty: Bool) -> String {
        if isEmpty {
            return String(localized: "Nothing on your list · \(Money.formatWhole(eur: budget)) budget", bundle: .app)
        }
        let difference = Money.formatRemaining(budgetEUR: budget, spentEUR: total)
        return total <= budget
            ? String(localized: "\(Money.format(eur: total)) of \(Money.format(eur: budget)) · \(difference) left", bundle: .app)
            : String(localized: "\(Money.format(eur: total)) of \(Money.format(eur: budget)) · \(difference) over", bundle: .app)
    }

    var body: some View {
        HomeLine(symbol: "cart.fill", title: "Groceries",
                 detail: Self.detail(total: cart.total, budget: cart.weeklyBudget, isEmpty: cart.cartItems.isEmpty),
                 // Red only for a real overspend, and the word "over" says it too (UX review N22).
                 detailColor: cart.cartItems.isEmpty || cart.total <= cart.weeklyBudget ? .labelSecondary : .brandDanger,
                 actionTitle: "View list", section: .groceries) {
            NotificationCenter.default.post(name: .openShop, object: nil)
        }
        .accessibilityIdentifier("home.groceryLine")
    }
}

/// Today's workout in one line: done today, or ready when the person is.
struct WorkoutLine: View {
    @State private var store = WorkoutStore.shared

    var body: some View {
        let today = store.completed.filter { Calendar.current.isDateInToday($0.date) }
        let minutes = today.reduce(0) { $0 + $1.minutes }
        HomeLine(symbol: "figure.run", title: "Today's workout",
                 detail: today.isEmpty ? "Ready when you are".localizedForApp
                                       : String(localized: "Done · \(minutes) min", bundle: .app),
                 actionTitle: today.isEmpty ? "Start" : "Train", section: .training) {
            NotificationCenter.default.post(name: .openTrain, object: nil)
        }
        .accessibilityIdentifier("home.workoutLine")
    }
}
