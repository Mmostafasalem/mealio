import SwiftUI

/// "This week's groceries": a list built on the phone that fits what's left of the
/// budget (see `WeeklyGroceryPlanner`). Remove what you don't want; Add all puts the
/// rest on the Shopping list, each line saying why ("Balanced week", "Your food").
struct WeeklyGroceryCard: View {
    @State private var cart = ShoppingCartService.shared
    @State private var removed: Set<String> = []
    @State private var added = 0
    /// Bumped when Profile changes the diet or the favourite foods, so the list is rebuilt.
    @State private var profileRevision = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var plan: GroceryPlan {
        _ = profileRevision
        let favourites = Set(UserDefaults.standard.stringArray(forKey: Constants.Storage.favoriteFoodIDs) ?? [])
        let linked = Set((UserDefaults.standard.dictionary(forKey: "cartStockLinks_v1") as? [String: String] ?? [:]).values)
        let ownStock = StockStore.shared.items.filter { !linked.contains($0.id.uuidString) && !$0.isExpired() }.map(\.food.name)
        return WeeklyGroceryPlanner.plan(budget: cart.weeklyBudget, cart: cart.cartItems, favourites: favourites,
                                         preferences: .load(), excluded: removed, stock: ownStock,
                                         starred: StarredFoods.load()) { cart.effectivePrice(for: $0, store: .catalog) }
    }

    /// Said plainly when there is nothing to suggest.
    static func emptyMessage(_ plan: GroceryPlan, removedAny: Bool) -> String {
        if plan.available < WeeklyGroceryPlanner.fillUntil {
            return String(localized: "Your shopping list leaves \(Money.format(eur: plan.available)) of this week's budget, which is too little to plan more groceries.", bundle: .app)
        }
        return removedAny
            ? "You removed every suggestion that fits your diet and what's left. Show them again or raise the budget."
            : "Nothing in the shop fits your diet and what's left of the budget."
    }

    /// The lines Add all puts on the list: only foods not on it yet. A food already there
    /// keeps its amount and is never added twice, however often Add all is tapped.
    static func newLines(_ lines: [GroceryPlanLine], cart: ShoppingCartService) -> [GroceryPlanLine] {
        let onList = Set(cart.cartItems.map(\.catalogId))
        return lines.filter { !onList.contains($0.item.id) }
    }

    /// Packs Add all would put on the list now.
    static func addableCount(_ lines: [GroceryPlanLine], cart: ShoppingCartService) -> Int {
        newLines(lines, cart: cart).reduce(0) { $0 + $1.quantity }
    }

    /// Puts the new suggestions on the list, each with why it's there (N10), through
    /// `ensure` so nothing is doubled. Returns the packs added.
    @discardableResult
    static func addAll(_ lines: [GroceryPlanLine], to cart: ShoppingCartService) -> Int {
        newLines(lines, cart: cart).reduce(0) {
            $0 + cart.ensure($1.item, quantity: $1.quantity, reason: $1.reason.rawValue.localizedForApp)
        }
    }

    var body: some View {
        let plan = plan
        VStack(alignment: .leading, spacing: Spacing.md) {
            // Title and total on one line when both fit unbroken; otherwise the total goes
            // under the title, still on one line, instead of wrapping both.
            let title = Label("This week's groceries", systemImage: "list.bullet.clipboard").font(.headline)
            let total = Text(Money.format(eur: plan.total) + String(localized: " of \(Money.format(eur: plan.available))", bundle: .app))
                .font(.subheadline.weight(.semibold)).monospacedDigit()
                .foregroundStyle(Color.labelSecondary)
                .contentTransition(.numericText())
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    title.fixedSize()
                    Spacer(minLength: Spacing.sm)
                    total.fixedSize()
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    title
                    total.lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            if plan.lines.isEmpty {
                Text(Self.emptyMessage(plan, removedAny: !removed.isEmpty))
                    .font(.subheadline).foregroundStyle(Color.labelSecondary)
                    .accessibilityIdentifier("shop.weeklyPlan.empty")
            } else {
                Text(plan.tight
                     ? "Your budget is tight, so the basics for a balanced week come first, then your foods (two of a kind at most)."
                     : String(localized: "The foods you picked, what a balanced week still needs, and more for the week until less than \(Money.formatWhole(eur: WeeklyGroceryPlanner.fillUntil)) of your budget is left. Your meal plan is made from what you buy.", bundle: .app))
                    .font(.footnote).foregroundStyle(Color.labelSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    ForEach(plan.lines) { line in
                        // At accessibility sizes the price and × go under the name, which
                        // otherwise broke into one word a line ("Free- range Eggs").
                        let large = dynamicTypeSize.isAccessibilitySize
                        let rowLayout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                                              : AnyLayout(HStackLayout(spacing: Spacing.sm))
                        rowLayout {
                            VStack(alignment: .leading, spacing: 2) {
                                // The food's name in the app's language (a literal with the name in it
                                // would look up "%@ × %lld" and leave the name in English).
                                Text(verbatim: line.quantity > 1 ? "\(line.item.name.localizedForApp) × \(line.quantity)"
                                                                 : line.item.name.localizedForApp)
                                    .font(.subheadline.weight(.medium))
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(line.reason.rawValue).font(.caption).foregroundStyle(Color.labelSecondary)
                            }
                            if !large { Spacer(minLength: Spacing.sm) }
                            HStack(spacing: Spacing.sm) {
                                Text(Money.format(eur: line.price)).font(.subheadline).monospacedDigit()
                                    .lineLimit(1).fixedSize()
                                if large { Spacer(minLength: Spacing.sm) }
                                Button {
                                    withAnimation(reduceMotion ? .reducedFade : .snappyValue) { _ = removed.insert(line.item.id) }
                                } label: {
                                    // The mark stays small; the tap area is 44 pt and ends on the card's edge.
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.body)
                                        .foregroundStyle(Color.labelTertiary)
                                        .frame(width: 44, height: 44, alignment: .trailing)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(String(localized: "Remove \(line.item.name.localizedForApp) from the suggestions", bundle: .app))
                            }
                        }
                        .padding(.vertical, 2)
                        if line.id != plan.lines.last?.id { Divider() }
                    }
                }
                let addable = Self.addableCount(plan.lines, cart: cart)
                PrimaryButton(title: addable == 0 ? "All on your list" : String(localized: "Add all \(addable) to list", bundle: .app), systemImage: "cart.badge.plus") {
                    if Self.addAll(plan.lines, to: cart) > 0 { added &+= 1 }
                }
                .disabled(addable == 0)
                .accessibilityIdentifier("shop.weeklyPlan.addAll")
            }
            if !removed.isEmpty {
                Button {
                    withAnimation(reduceMotion ? .reducedFade : .snappyValue) { removed = [] }
                } label: {
                    Label("Show removed suggestions again", systemImage: "arrow.uturn.backward")
                        .font(.footnote.weight(.semibold)).foregroundStyle(Color.labelPrimary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(Spacing.lg)
        .premiumCard()
        .sensoryFeedback(.success, trigger: added)
        .animation(reduceMotion ? .reducedFade : .snappyValue, value: plan.lines.map(\.id))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("shop.weeklyPlan")
        .onReceive(NotificationCenter.default.publisher(for: .personalDataDidChange)) { _ in profileRevision &+= 1 }
        .onAppear { profileRevision &+= 1 }
    }
}
