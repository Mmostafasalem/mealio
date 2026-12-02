import SwiftUI

// MARK: - Shopping list (UX review N08, N10, N11, N13)
//
// The cart and the checklist are one list: what you will buy. Each row is a bought
// control, the food's name (with why Nourlo added it), "2 ×" and the estimated price,
// grouped by aisle (the shop's categories), with bought food in a "Bought" group until
// it's cleared. "2 ×" opens a neutral − / + in the row (no big accent stepper on every
// row). Ticking food bought offers to put it At home with its amount; Undo reverses both.
// "Clear list" is in the menu and clears at once, with Undo.

enum ShoppingListSettings {
    /// Ask to put food At home when it's ticked bought (on unless the person turned it off).
    static let askPutAtHomeKey = "askPutAtHome_v1"
}

/// One aisle of the list: a shop category, food typed in ("Other"), or "Bought".
struct ShoppingAisle: Identifiable, Equatable {
    let id: String
    let title: String
    let lines: [CartItem]
}

@MainActor
@Observable
final class ShoppingListModel {
    /// The row whose − / + is open (one at a time).
    var expandedRow: UUID?
    /// A line just ticked bought, offered to put At home.
    private(set) var offer: Offer?
    private(set) var undoMessage: String?
    private(set) var undoSymbol = "arrow.uturn.backward"
    @ObservationIgnored private var undoAction: (() -> Void)?
    @ObservationIgnored private var hideTask: Task<Void, Never>?
    @ObservationIgnored private let cart: ShoppingCartService
    private let visibleFor: Duration

    struct Offer: Equatable {
        let lineID: UUID
        let name: String
        let amount: String
    }

    init(cart: ShoppingCartService? = nil, visibleFor: Duration = .seconds(10)) {
        self.cart = cart ?? .shared
        self.visibleFor = visibleFor
    }

    // MARK: Aisles

    /// Food to buy by aisle (the catalogue's category order, food typed in last), then "Bought".
    static func aisles(_ items: [CartItem]) -> [ShoppingAisle] {
        var result: [ShoppingAisle] = []
        let toBuy = items.filter { !$0.isBought }
        for category in CatalogCategory.allCases {
            let lines = toBuy.filter { $0.category == category.rawValue }
            if !lines.isEmpty { result.append(ShoppingAisle(id: category.rawValue, title: category.displayName, lines: lines)) }
        }
        let known = Set(CatalogCategory.allCases.map(\.rawValue))
        let other = toBuy.filter { !known.contains($0.category) }
        if !other.isEmpty { result.append(ShoppingAisle(id: "other", title: "Other", lines: other)) }
        let bought = items.filter(\.isBought)
        if !bought.isEmpty { result.append(ShoppingAisle(id: "bought", title: "Bought", lines: bought)) }
        return result
    }

    // MARK: Actions

    /// Ticks a line bought (then offers to put it At home) or back to buy.
    func toggleBought(_ line: CartItem, asksToPutAtHome: Bool) {
        let nowBought = !line.isBought
        cart.setBought(line.id, nowBought)
        if expandedRow == line.id { expandedRow = nil }
        guard nowBought else {
            if offer?.lineID == line.id { offer = nil }
            return
        }
        guard asksToPutAtHome, let bought = cart.line(line.id), let (amount, unit) = cart.atHomeAmount(for: bought) else { return }
        dismissUndo()
        offer = Offer(lineID: line.id, name: line.name.localizedForApp, amount: Self.amountText(amount, unit: unit))
        scheduleHide()
    }

    /// "Put At home" on the offer: the food goes in the kitchen; Undo takes it out and un-ticks it.
    func putOfferAtHome() {
        guard let offer else { return }
        self.offer = nil
        guard let putAway = cart.putAtHome(offer.lineID) else { return }
        showUndo(String(localized: "\(offer.name) put At home", bundle: .app), symbol: "house.fill") { [cart] in
            cart.undoPutAway(putAway)
        }
    }

    func skipOffer() {
        offer = nil
        hideTask?.cancel()
    }

    func remove(_ line: CartItem) {
        if expandedRow == line.id { expandedRow = nil }
        let removal = cart.removeLines([line.id])
        guard !removal.isEmpty else { return }
        showUndo(String(localized: "\(line.name.localizedForApp) removed", bundle: .app), symbol: "trash.fill") { [cart] in cart.restore(removal) }
    }

    /// "Clear list": at once, no confirmation; Undo brings back every line, amount and tick (N13).
    func clearList() {
        expandedRow = nil
        offer = nil
        let removal = cart.clearList()
        guard !removal.isEmpty else { return }
        showUndo(String(localized: "Shopping list cleared", bundle: .app), symbol: "trash.fill") { [cart] in cart.restore(removal) }
    }

    func clearBought() {
        let ids = Set(cart.cartItems.filter(\.isBought).map(\.id))
        let removal = cart.removeLines(ids)
        guard !removal.isEmpty else { return }
        let count = removal.lines.count
        let message = count == 1 ? String(localized: "1 bought item removed", bundle: .app)
                                 : String(localized: "\(count) bought items removed", bundle: .app)
        showUndo(message, symbol: "trash.fill") { [cart] in cart.restore(removal) }
    }

    func undo() {
        let action = undoAction
        dismissUndo()
        action?()
    }

    private func showUndo(_ message: String, symbol: String, action: @escaping () -> Void) {
        undoAction = action
        undoSymbol = symbol
        undoMessage = message
        scheduleHide()
    }

    private func dismissUndo() {
        undoAction = nil
        undoMessage = nil
    }

    private func scheduleHide() {
        hideTask?.cancel()
        let duration = visibleFor
        hideTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: duration) } catch { return }
            self?.offer = nil
            self?.dismissUndo()
        }
    }

    // MARK: Text

    /// "2 kg", "500 g", "1.5 L", "10 servings": a pack amount in plain words.
    static func amountText(_ amount: Double, unit: String) -> String {
        let number = { (value: Double) in value.formatted(.number.precision(.fractionLength(0...1)).grouping(.never)) }
        switch unit {
        case "g" where amount >= 1000: return "\(number(amount / 1000)) kg"
        case "ml" where amount >= 1000: return "\(number(amount / 1000)) L"
        case "serving": return amount == 1 ? String(localized: "1 serving", bundle: .app)
                                           : String(localized: "\(number(amount)) servings", bundle: .app)
        default: return "\(number(amount)) \(unit)"
        }
    }

    /// The list as text for Share: what's left to buy first, ticked food marked.
    static func shareText(_ items: [CartItem]) -> String {
        var lines = [String(localized: "Nourlo shopping list", bundle: .app), ""]
        for aisle in aisles(items) {
            lines.append(aisle.title.localizedForApp)
            for item in aisle.lines {
                let amount = item.amountText ?? "\(item.quantity) ×"
                let price = item.priceKnown == false ? "" : " · " + Money.format(eur: item.lineTotal)
                lines.append("\(item.isBought ? "[x]" : "[ ]") \(amount) \(item.name.localizedForApp)\(price)")
            }
            lines.append("")
        }
        let total = items.reduce(0) { $0 + $1.lineTotal }
        lines.append(String(localized: "Estimated total: \(Money.format(eur: total))", bundle: .app))
        return lines.joined(separator: "\n")
    }
}

// MARK: - List body

/// The aisles and rows, for a scroll view (the Shop tab's To buy, and the list opened from
/// quick actions, Siri or a voice command).
struct ShoppingListSections: View {
    @Bindable var model: ShoppingListModel
    @State private var cart = ShoppingCartService.shared
    @AppStorage(ShoppingListSettings.askPutAtHomeKey) private var asksToPutAtHome = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let aisles = ShoppingListModel.aisles(cart.cartItems)
        VStack(alignment: .leading, spacing: Spacing.xl) {
            ForEach(aisles) { aisle in
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    HStack(spacing: Spacing.xs) {
                        if aisle.id == "bought" {
                            Image(systemName: "checkmark.circle.fill").accessibilityHidden(true)
                        }
                        Text(aisle.title.localizedForApp)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.labelSecondary)
                    .padding(.horizontal, Spacing.xs)
                    .accessibilityAddTraits(.isHeader)
                    VStack(spacing: 0) {
                        ForEach(aisle.lines) { line in
                            ShoppingListRow(line: line, isExpanded: model.expandedRow == line.id,
                                            estimated: line.isCustom || cart.isEstimated(line.catalogId, store: line.store),
                                            toggleBought: { model.toggleBought(line, asksToPutAtHome: asksToPutAtHome) },
                                            toggleAmount: {
                                                withAnimation(reduceMotion ? .reducedFade : .snappyValue) {
                                                    model.expandedRow = model.expandedRow == line.id ? nil : line.id
                                                }
                                            },
                                            setQuantity: { cart.setQuantity(line.id, to: $0) },
                                            remove: { withAnimation(reduceMotion ? .reducedFade : .snappyValue) { model.remove(line) } })
                            if line.id != aisle.lines.last?.id {
                                Divider().padding(.leading, 44 + Spacing.md)
                            }
                        }
                    }
                    .padding(.horizontal, Spacing.md)
                    .padding(.vertical, Spacing.xs)
                    .premiumCard(radius: Radius.tile)
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("shoppingList.aisle." + aisle.id)
            }
        }
        .animation(reduceMotion ? .reducedFade : .snappyValue, value: cart.cartItems.map(\.id))
        .animation(reduceMotion ? .reducedFade : .snappyValue, value: cart.cartItems.map(\.isBought))
    }
}

// MARK: - Row

struct ShoppingListRow: View {
    let line: CartItem
    let isExpanded: Bool
    let estimated: Bool
    let toggleBought: () -> Void
    let toggleAmount: () -> Void
    let setQuantity: (Int) -> Void
    let remove: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var priceText: String {
        line.priceKnown == false ? String(localized: "Price unknown", bundle: .app) : Money.format(eur: line.lineTotal)
    }

    private var amountLabel: String { line.amountText ?? "\(line.quantity) ×" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            let large = dynamicTypeSize.isAccessibilitySize
            HStack(alignment: large ? .top : .center, spacing: Spacing.md) {
                boughtButton
                let details = large
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.sm))
                details {
                    nameBlock
                    if !large { Spacer(minLength: Spacing.xs) }
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                        amountButton
                        // At accessibility sizes the price may wrap: kept on one line it made
                        // "150 g Price unknown" wider than the screen and pushed the page off its edges.
                        Text(priceText)
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(line.isBought ? Color.labelSecondary : Color.labelPrimary)
                            .strikethrough(line.isBought && line.priceKnown != false, color: Color.labelSecondary)
                            .lineLimit(large ? 3 : 1)
                            .fixedSize(horizontal: !large, vertical: large)
                            .accessibilityLabel(estimated && line.priceKnown != false
                                                ? String(localized: "About \(Money.spoken(eur: line.lineTotal))", bundle: .app) : priceText)
                    }
                }
            }
            .frame(minHeight: 56)
            if isExpanded && line.amountText == nil { stepper }
        }
        // Full width at every text size (stacked, the row shrank the aisle card to its text).
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Spacing.xs)
        .contentShape(Rectangle())
        .contextMenu {
            Button(line.isBought ? "Mark to buy" : "Mark bought", systemImage: line.isBought ? "circle" : "checkmark.circle",
                   action: toggleBought)
            Button("Remove", systemImage: "trash", role: .destructive, action: remove)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("shoppingList.row." + line.catalogId)
    }

    // MARK: Parts

    private var boughtButton: some View {
        Button(action: toggleBought) {
            Image(systemName: line.isBought ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                // Ticks fill with the progress colour; the open circle is ink, so it reads in every theme.
                .foregroundStyle(line.isBought ? Color.progress : Color.labelSecondary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: line.isBought)
        .accessibilityLabel(line.name)
        .accessibilityValue(line.isBought ? String(localized: "Bought", bundle: .app) : String(localized: "To buy", bundle: .app))
        .accessibilityHint(line.isBought ? "Puts it back on the list to buy" : "Marks it bought")
        .accessibilityAddTraits(line.isBought ? .isSelected : [])
        .accessibilityIdentifier("shoppingList.bought." + line.catalogId)
    }

    private var nameBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(line.name)
                .font(.body)
                .foregroundStyle(line.isBought ? Color.labelSecondary : Color.labelPrimary)
                .strikethrough(line.isBought, color: Color.labelSecondary)
                .fixedSize(horizontal: false, vertical: true)
            // Why Nourlo added it (N10), so automatic food can be understood and corrected.
            if let reason = line.reason, !line.isBought {
                Label(reason, systemImage: "sparkles")
                    .labelStyle(ReasonLabelStyle())
                    .font(.footnote)
                    .foregroundStyle(Color.labelSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("shoppingList.reason." + line.catalogId)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var amountButton: some View {
        if line.amountText == nil {
            Button(action: toggleAmount) {
                Text(amountLabel)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Color.labelSecondary)
                    .padding(.horizontal, Spacing.sm)
                    .frame(minWidth: 44, minHeight: 44)
                    .background {
                        if isExpanded {
                            Capsule().fill(Color.surfaceSecondary).padding(.vertical, Spacing.sm)
                        }
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Amount of \(line.name.localizedForApp)", bundle: .app))
            .accessibilityValue("\(line.quantity)")
            .accessibilityHint(isExpanded ? "Hides minus and plus" : "Shows minus and plus")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: setQuantity(line.quantity + 1)
                case .decrement: setQuantity(line.quantity - 1)
                @unknown default: break
                }
            }
            .accessibilityIdentifier("shoppingList.quantity." + line.catalogId)
        } else {
            Text(amountLabel)
                .font(.subheadline)
                .foregroundStyle(Color.labelSecondary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: dynamicTypeSize.isAccessibilitySize)
        }
    }

    /// The neutral − / + (N11): ink on the grey fill, only for the row that asked for it.
    private var stepper: some View {
        // Side by side when they fit; at accessibility sizes Remove goes under the − / +
        // instead of breaking into "Re-move".
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
        return layout {
            HStack(spacing: 0) {
                stepButton("minus", label: "Decrease", enabled: line.quantity > 1) { setQuantity(line.quantity - 1) }
                Text("\(line.quantity)")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(Color.labelPrimary)
                    .frame(minWidth: 32)
                    .contentTransition(.numericText(value: Double(line.quantity)))
                    .accessibilityHidden(true)
                stepButton("plus", label: "Increase", enabled: line.quantity < ShoppingCartService.maxQuantity) {
                    setQuantity(line.quantity + 1)
                }
            }
            .background(Color.surfaceSecondary, in: Capsule())
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Spacing.sm) }
            Button(role: .destructive, action: remove) {
                Label("Remove", systemImage: "trash")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.brandDanger)
                    .lineLimit(1)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Remove \(line.name.localizedForApp)", bundle: .app))
            .accessibilityIdentifier("shoppingList.remove." + line.catalogId)
        }
        .padding(.leading, dynamicTypeSize.isAccessibilitySize ? 0 : 44 + Spacing.md)
        .padding(.bottom, Spacing.xs)
        .transition(.opacity)
    }

    private func stepButton(_ symbol: String, label: LocalizedStringKey, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(enabled ? Color.labelPrimary : Color.labelTertiary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(Text(label))
        .accessibilityIdentifier("shoppingList.step." + symbol)
    }
}

private struct ReasonLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            configuration.icon.imageScale(.small).accessibilityHidden(true)
            configuration.title
        }
    }
}

// MARK: - Summary

/// "Estimated total" and what's left of the weekly budget (budget − total = left).
struct ShoppingListSummary: View {
    @State private var cart = ShoppingCartService.shared
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let over = cart.budgetRemaining < 0
        let left = Money.formatRemaining(budgetEUR: cart.weeklyBudget, spentEUR: cart.total)
        // Stacked at accessibility sizes, so "left" isn't squeezed into a narrow column.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.md))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(cart.cartItems.contains { $0.priceKnown == false } ? "Known estimates only" : "Estimated total")
                    .font(.footnote).foregroundStyle(Color.labelSecondary)
                Text(Money.format(eur: cart.total))
                    .font(.statValue)
                    .foregroundStyle(Color.labelPrimary)
                    .contentTransition(.numericText())
            }
            .accessibilityElement(children: .combine)
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Spacing.sm) }
            HStack(spacing: Spacing.xs) {
                if over {
                    Image(systemName: "exclamationmark.circle.fill").accessibilityHidden(true)
                }
                Text(over ? String(localized: "\(left) over", bundle: .app) : String(localized: "\(left) left", bundle: .app))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(over ? Color.brandDanger : Color.labelSecondary)
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .premiumCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("shoppingList.summary")
    }
}

// MARK: - Offer and undo bar

/// The bar at the bottom: "Bought: put 2 kg At home?" after a tick, or an Undo after a change.
struct ShoppingListBottomBar: View {
    @Bindable var model: ShoppingListModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            if let offer = model.offer {
                offerCard(offer)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            } else if let message = model.undoMessage {
                UndoToast(message: message, systemImage: model.undoSymbol) { model.undo() }
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.vertical, Spacing.sm)
        .animation(reduceMotion ? .reducedFade : .smoothCard, value: model.offer)
        .animation(reduceMotion ? .reducedFade : .smoothCard, value: model.undoMessage)
    }

    private func offerCard(_ offer: ShoppingListModel.Offer) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.md) { offerText(offer); Spacer(minLength: 0); offerButtons }
            VStack(alignment: .leading, spacing: Spacing.sm) { offerText(offer); HStack { Spacer(minLength: 0); offerButtons } }
            // Accessibility sizes: the two buttons one above the other, so the card stays on screen.
            VStack(alignment: .leading, spacing: Spacing.sm) {
                offerText(offer)
                VStack(alignment: .trailing, spacing: 0) { putAtHomeButton; notNowButton }
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        .background(Color.labelPrimary, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
        .elevation(Elevation.high)
        .padding(.horizontal, Spacing.lg)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("shoppingList.offer")
    }

    private func offerText(_ offer: ShoppingListModel.Offer) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(String(localized: "\(offer.name) bought", bundle: .app))
                .font(.subheadline.weight(.semibold))
            Text(String(localized: "Put \(offer.amount) At home?", bundle: .app))
                .font(.footnote)
                .opacity(0.85)
        }
        .foregroundStyle(Color.surfaceGrouped)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private var offerButtons: some View {
        HStack(spacing: Spacing.xs) { notNowButton; putAtHomeButton }
            .fixedSize()
    }

    private var notNowButton: some View {
        Button("Not now") { model.skipOffer() }
            .font(.subheadline)
            .foregroundStyle(Color.surfaceGrouped)
            .padding(.horizontal, Spacing.sm)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .buttonStyle(.plain)
            .accessibilityIdentifier("shoppingList.notNow")
    }

    private var putAtHomeButton: some View {
        Button { model.putOfferAtHome() } label: {
            Text("Put At home")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.labelPrimary)
                .padding(.horizontal, Spacing.md)
                .padding(.vertical, Spacing.sm)
                .background(Color.surfaceGrouped, in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(ScalePressStyle())
        .accessibilityIdentifier("shoppingList.putAtHome")
    }
}

// MARK: - Menu

/// Share list, "Ask to put bought food At home", Clear bought and Clear list (N13: in a menu,
/// away from the rows, and undoable).
struct ShoppingListMenu: View {
    @Bindable var model: ShoppingListModel
    @State private var cart = ShoppingCartService.shared
    @AppStorage(ShoppingListSettings.askPutAtHomeKey) private var asksToPutAtHome = true

    var body: some View {
        Menu {
            ShareLink(item: ShoppingListModel.shareText(cart.cartItems)) {
                Label("Share list", systemImage: "square.and.arrow.up")
            }
            .disabled(cart.cartItems.isEmpty)
            Toggle(isOn: $asksToPutAtHome) {
                Label("Ask to put bought food At home", systemImage: "house")
            }
            .accessibilityIdentifier("shoppingList.askAtHome")
            Divider()
            Button("Clear bought", systemImage: "checkmark.circle") { model.clearBought() }
                .disabled(!cart.cartItems.contains(where: \.isBought))
                .accessibilityIdentifier("shoppingList.clearBought")
            Button("Clear list", systemImage: "trash", role: .destructive) { model.clearList() }
                .disabled(cart.cartItems.isEmpty)
                .accessibilityIdentifier("shoppingList.clear")
        } label: {
            Image(systemName: "ellipsis.circle")
                .imageScale(.large)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("List actions")
        .accessibilityIdentifier("shoppingList.menu")
    }
}

// MARK: - Empty

struct ShoppingListEmpty: View {
    var body: some View {
        VStack(spacing: Spacing.sm) {
            Image(systemName: "checklist")
                .font(.title)
                .foregroundStyle(Color.labelSecondary)
                .accessibilityHidden(true)
            Text("Your shopping list is empty")
                .font(.headline)
                .foregroundStyle(Color.labelPrimary)
            Text("Add food from the catalogue, or this week's suggestions. Tick it off as you shop.")
                .font(.subheadline)
                .foregroundStyle(Color.labelSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(Spacing.xl)
        .premiumCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("shoppingList.empty")
    }
}

/// "Add food": opens the catalogue (UX layout "Shop: To buy" › 5).
struct AddFoodLink: View {
    var body: some View {
        NavigationLink {
            StoreProductsView(store: .catalog)
        } label: {
            Label("Add food", systemImage: "plus")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 52)
                .foregroundStyle(Color.brandPrimary)
                .background(Color.brandPrimary.opacity(0.08), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(ScalePressStyle())
        .accessibilityHint("Opens the catalogue")
        .accessibilityIdentifier("shop.catalog")
    }
}

// MARK: - The list on its own (quick actions, Siri, voice)

/// The Shopping list as a sheet: what "Cart", "Checklist" and "Show grocery list" open now.
struct ShoppingListSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model = ShoppingListModel()
    @State private var cart = ShoppingCartService.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Spacing.xl) {
                    ShoppingListSummary()
                    if cart.cartItems.isEmpty {
                        ShoppingListEmpty()
                    } else {
                        ShoppingListSections(model: model)
                    }
                    AddFoodLink()
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.top, Spacing.sm)
                .padding(.bottom, Spacing.xxl)
            }
            .background { GrainyGradient().ignoresSafeArea() }
            .navigationTitle("Shopping list")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("groceries.done")
                }
                ToolbarItem(placement: .topBarTrailing) { ShoppingListMenu(model: model) }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { ShoppingListBottomBar(model: model) }
        }
        .accessibilityIdentifier("shoppingList.sheet")
    }
}

#Preview { ShoppingListSheet() }
