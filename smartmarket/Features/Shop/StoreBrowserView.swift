import SwiftUI
import TipKit

struct StoreBrowserView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var cart = ShoppingCartService.shared
    @State private var showBudgetEditor = false
    @State private var budgetInput = ""
    @State private var budgetError: String?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let budgetTip = WeeklyBudgetTip()

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: Spacing.xl) {
                    budgetCard
                        .id(TourTarget.budget).tourTarget(.budget)
                    // Inline under the card, so it never covers the Edit button.
                    TipView(budgetTip, arrowEdge: .top)
                    // Right under the budget: what these prices are and which currency.
                    aboutPrices
                        .id(TourTarget.aboutPrices).tourTarget(.aboutPrices)
                    WeeklyGroceryCard()
                        .id(TourTarget.weeklyGroceries).tourTarget(.weeklyGroceries)
                    storeGrid
                        .id(TourTarget.catalogue).tourTarget(.catalogue)
                    if cart.itemCount > 0 { cartPreview }
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.top, Spacing.sm)
                .padding(.bottom, Spacing.xxl)
                .animation(reduceMotion ? nil : .snappyValue, value: cart.itemCount)
            }
            .tourScrolling([.shop], proxy: proxy)
            }
            .background { GrainyGradient().ignoresSafeArea() }
            .navigationTitle("Shop")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        CartView()
                    } label: {
                        CartBadge(count: cart.itemCount)
                    }
                    .accessibilityIdentifier("shop.cart")
                    .tourTarget(.cart)
                }
                NourloToolbarItem()
            }
        }
        .sheet(isPresented: $showBudgetEditor) { budgetSheet }
        .task(id: cart.weeklyBudget) {
            WeeklyBudgetTip.hasCustomBudget = cart.weeklyBudget != 60  // ShoppingCartService's default budget
        }
    }

    // MARK: - Budget card

    private var budgetCard: some View {
        VStack(spacing: Spacing.md) {
            let headerLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.md))
                : AnyLayout(HStackLayout(alignment: .top))
            headerLayout {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Weekly budget")
                        .font(.subheadline).fontWeight(.semibold)
                        .foregroundStyle(Color.labelSecondary)
                    let amountsLayout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
                        : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.xs))
                    amountsLayout {
                        Text(Money.format(eur: cart.total))
                            .font(.system(.title, design: .rounded).bold())
                            .foregroundStyle(cart.budgetColor)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .contentTransition(.numericText())
                        Text("/ \(Money.format(eur: cart.weeklyBudget))")
                            .font(.subheadline).foregroundStyle(Color.labelSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                    }
                }
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Spacing.sm) }
                Button {
                    budgetInput = Money.inputText(eur: cart.weeklyBudget)
                    budgetError = nil
                    showBudgetEditor = true
                } label: {
                    Label("Edit", systemImage: "slider.horizontal.3")
                        .fixedSize(horizontal: true, vertical: false)
                        .font(.caption).fontWeight(.semibold)
                        .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm)
                        .background(Color.brandLight, in: Capsule())
                        .foregroundStyle(Color.brandPrimary)
                        // The pill stays small; the tap area is 44 pt.
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(ScalePressStyle())
                .accessibilityLabel("Edit weekly budget")
                .accessibilityIdentifier("shop.editBudget")
            }

            // Progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.progressTrack).frame(height: 8)
                    Capsule()
                        // Red from 90% of the budget, as the budget sheet says.
                        .fill(cart.budgetFraction >= 0.9 ? Color.brandDanger : Color.progress)
                        .frame(width: geo.size.width * min(max(cart.budgetFraction, 0), 1), height: 8)
                        .animation(reduceMotion ? .none : .snappyValue, value: cart.budgetFraction)
                }
            }
            .frame(height: 8)
            .accessibilityElement()
            .accessibilityLabel("Weekly budget")
            .accessibilityValue(Money.spoken(eur: cart.total) + String(localized: " of \(Money.spoken(eur: cart.weeklyBudget)) spent", bundle: .app))

            HStack(spacing: Spacing.xs) {
                Spacer(minLength: 0)
                // Over budget is said with an icon as well as the word, never by colour alone.
                if cart.budgetRemaining < 0 {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(Color.brandDanger)
                        .accessibilityHidden(true)
                }
                Text(cart.budgetRemaining < 0 ? String(localized: "\(Money.formatRemaining(budgetEUR: cart.weeklyBudget, spentEUR: cart.total)) over", bundle: .app) : String(localized: "\(Money.formatRemaining(budgetEUR: cart.weeklyBudget, spentEUR: cart.total)) left", bundle: .app))
                    .monospacedDigit()
                    .foregroundStyle(cart.budgetRemaining < 0 ? Color.brandDanger : Color.labelSecondary)
                    .contentTransition(.numericText())
            }
            .font(.footnote)
        }
        .padding(Spacing.lg)
        .premiumCard()
    }

    // MARK: - About prices

    /// What the prices are (estimates, not live) and the currency they are in.
    private var aboutPrices: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            AboutPricesNote(compact: true, collapsible: true)
            NavigationLink {
                CurrencySettingsView()
            } label: {
                HStack {
                    Text(String(localized: "Prices in \(Money.current.name) (\(Money.current.code))", bundle: .app))
                        .font(.footnote.weight(.semibold))
                    Spacer(minLength: Spacing.sm)
                    Text("Change").font(.footnote.weight(.semibold))
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                }
                .foregroundStyle(Color.brandPrimary)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("shop.currency")
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .premiumCard(radius: Radius.tile)
    }

    // MARK: - Catalogue and stock

    private var storeGrid: some View {
        VStack(spacing: Spacing.sm) {
            NavigationLink {
                StoreProductsView(store: .catalog)
            } label: {
                ShopLinkCard(symbol: "basket.fill", title: "Product catalogue",
                             detail: String(localized: "\(CatalogItem.countText(CatalogItem.all.count)) foods · estimated prices", bundle: .app))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("shop.catalog")

            NavigationLink {
                StockView()
            } label: {
                ShopLinkCard(symbol: "cabinet.fill", title: "My Stock",
                             detail: "Food you have at home · add your own")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("shop.stock")
        }
    }

    // MARK: - Cart preview

    private var cartPreview: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(alignment: .firstTextBaseline) {
                Label("In cart", systemImage: "cart")
                    .font(.headline)
                Spacer(minLength: Spacing.sm)
                NavigationLink {
                    CartView()
                } label: {
                    HStack(spacing: Spacing.xs) {
                        Text("View all")
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.labelTertiary)
                            .accessibilityHidden(true)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.brandPrimary)
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: Spacing.sm) {
                ForEach(cart.cartItems.prefix(3)) { item in
                    HStack(spacing: Spacing.md) {
                        ShopIconTile(symbol: (CatalogCategory(rawValue: item.category) ?? .snacks).symbol, size: 36)
                        Text(item.name).font(.subheadline).fontWeight(.medium).lineLimit(2)
                        Spacer(minLength: Spacing.sm)
                        Text("×\(item.quantity)" as String)
                            .font(.footnote).monospacedDigit().foregroundStyle(Color.labelSecondary)
                        Text(Money.format(eur: item.lineTotal))
                            .font(.subheadline).fontWeight(.semibold).monospacedDigit()
                            .lineLimit(1).fixedSize()
                    }
                    .accessibilityElement(children: .combine)
                }
            }

            if cart.cartItems.count > 3 {
                Text(String(localized: "\(cart.cartItems.count - 3) more in your cart", bundle: .app))
                    .font(.footnote).foregroundStyle(Color.labelSecondary)
            }
        }
        .padding(Spacing.lg)
        .premiumCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("shop.cartPreview")
    }

    // MARK: - Budget sheet

    /// The ruler and the text field share `budgetInput`: dragging rewrites the text,
    /// a valid typed amount glides the ruler there. The ruler covers the whole
    /// allowed budget range, and only a drag to another tick writes, so opening
    /// or touching it never changes a typed amount like €7 or €500.
    /// The ruler works in the chosen currency (in steps of 5, or 500 for yen);
    /// the budget is kept in euros like every price.
    private var budgetRulerStep: Double { Money.niceStep() }

    private var budgetRulerRange: ClosedRange<Double> {
        let local = Money.localRange(ShoppingCartService.budgetRange)
        let step = budgetRulerStep
        let lo = max((local.lowerBound / step).rounded(.up) * step, step)
        let hi = max((local.upperBound / step).rounded(.down) * step, lo + step)
        return lo...hi
    }

    private var budgetSliderValue: Binding<Double> {
        Binding(
            get: {
                let range = budgetRulerRange
                let typed = Money.parseLocal(budgetInput)
                return min(max(typed ?? Money.local(fromEUR: cart.weeklyBudget), range.lowerBound), range.upperBound)
            },
            set: { budgetInput = String(format: "%.0f", $0) }
        )
    }

    private var budgetSheet: some View {
        NavigationStack {
            Form {
                Section(String(localized: "Weekly grocery budget in \(Money.current.code)", bundle: .app)) {
                    RulerPicker(value: budgetSliderValue, range: budgetRulerRange, step: budgetRulerStep,
                                majorEvery: 10, midEvery: 2, spacing: 12,
                                tickLabel: { Money.formatLocalWhole($0) },
                                accessibilityName: "Weekly budget",
                                spokenValue: { "\(Int($0)) \(Money.current.code)" })
                        .frame(height: 96)
                        .padding(.vertical, Spacing.xs)
                    HStack(spacing: Spacing.sm) {
                        Text(Money.symbol())
                            .foregroundStyle(Color.labelSecondary)
                            .accessibilityHidden(true)
                        TextField(Money.inputText(eur: 60), text: $budgetInput)
                            .font(.body.monospacedDigit())
                            .keyboardType(.decimalPad)
                            .accessibilityLabel("Weekly budget in \(Money.current.name)")
                            .accessibilityIdentifier("shop.budgetInput")
                            .onChange(of: budgetInput) { _, _ in budgetError = nil }
                    }
                    if let budgetError {
                        Label(budgetError, systemImage: "exclamationmark.circle.fill")
                            .font(.footnote).foregroundStyle(Color.brandDanger)
                            .accessibilityIdentifier("shop.budgetError")
                    }
                }
                Section {
                    Text("The budget bar fills as your cart grows and turns red once you have used 90% of the budget. Under it you see how much is left.")
                        .font(.footnote).foregroundStyle(Color.labelSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    AboutPricesNote(compact: true)
                }
            }
            .navigationTitle("Set budget")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        // Typed in the chosen currency, kept in euros like every price.
                        let range = ShoppingCartService.budgetRange
                        switch Money.validateLocal(budgetInput, eurRange: range) {
                        case .success(let eur):
                            cart.weeklyBudget = min(max(eur, range.lowerBound), range.upperBound)
                            budgetTip.invalidate(reason: .actionPerformed)
                            showBudgetEditor = false
                        case .failure(let problem):
                            budgetError = Money.message(for: problem, example: Money.inputText(eur: 60))
                            UIAccessibility.post(notification: .announcement, argument: budgetError)
                        }
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showBudgetEditor = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Link card

private struct ShopLinkCard: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: Spacing.md) {
            ShopIconTile(symbol: symbol, size: 44)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(title).font(.headline).foregroundStyle(Color.labelPrimary)
                Text(detail)
                    .font(.footnote).foregroundStyle(Color.labelSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Spacing.sm)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.labelTertiary)
                .accessibilityHidden(true)
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .premiumCard(radius: Radius.tile)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Icon tile

/// A food-category or place symbol on a fill tile (DESIGN.md: icon tiles use the fill
/// colour and the chip radius). The symbol follows Dynamic Type; the tile keeps the row's
/// icon column steady.
struct ShopIconTile: View {
    let symbol: String
    var size: CGFloat = 40
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        Image(systemName: symbol)
            .font(size >= 44 ? .title3 : .subheadline.weight(.medium))
            .foregroundStyle(Color.labelPrimary)
            .frame(width: size * min(scale, 1.5), height: size * min(scale, 1.5))
            .background(Color.surfaceSecondary, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
            .accessibilityHidden(true)
    }
}

// MARK: - Cart badge

struct CartBadge: View {
    let count: Int
    var body: some View {
        Image(systemName: "cart.fill")
            .font(.body)
            .imageScale(.large)
            .foregroundStyle(Color.brandPrimary)
            .frame(minWidth: 32, minHeight: 32)
            .overlay(alignment: .topTrailing) {
                if count > 0 {
                    Text("\(min(count, 99))" as String)
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(Color.onAccent)
                        .padding(.horizontal, Spacing.xs)
                        .frame(minWidth: 18, minHeight: 18)
                        .background(Color.dullPink, in: Capsule())
                        .offset(x: Spacing.sm, y: -Spacing.xs)
                        .contentTransition(.numericText(value: Double(count)))
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
            }
            // The toolbar gives the 44 pt tap area; VoiceOver hears "Cart, 3 items".
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Cart")
            .accessibilityValue(count == 0 ? String(localized: "Empty", bundle: .app)
                                : count == 1 ? String(localized: "1 item", bundle: .app)
                                : String(localized: "\(count) items", bundle: .app))
    }
}

// MARK: - Cart view (full list)

struct CartView: View {
    @State private var cart = ShoppingCartService.shared
    /// Created once on appear: a `@State` initial value would be rebuilt (storage
    /// load and a notification task) every time the parent re-renders.
    @State private var undo: GroceryListViewModel?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        List {
            if cart.cartItems.isEmpty {
                ContentUnavailableView(
                    "Your cart is empty",
                    systemImage: "cart",
                    description: Text("Browse the catalogue and add items to get started.")
                )
                .listRowBackground(Color.clear)
            } else {
                Section {
                    ForEach(cart.cartItems, content: CartItemRow.init)
                }

                // Native rows, one fact each; the label already says "over", so the value is the amount.
                Section {
                    LabeledContent("Subtotal") {
                        Text(Money.format(eur: cart.total))
                            .fontWeight(.semibold).monospacedDigit()
                            .foregroundStyle(Color.labelPrimary)
                            .contentTransition(.numericText())
                    }
                    LabeledContent {
                        Text(Money.formatRemaining(budgetEUR: cart.weeklyBudget, spentEUR: cart.total))
                            .monospacedDigit()
                            .foregroundStyle(cart.budgetRemaining < 0 ? Color.brandDanger : Color.labelSecondary)
                            .contentTransition(.numericText())
                    } label: {
                        if cart.budgetRemaining < 0 {
                            Label("Over budget", systemImage: "exclamationmark.circle.fill")
                                .foregroundStyle(Color.brandDanger)
                        } else {
                            Text("Budget remaining")
                        }
                    }
                }
                .animation(reduceMotion ? .none : .snappyValue, value: cart.total)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("My cart")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !cart.cartItems.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Clear", role: .destructive) { undoModel.clearCart() }
                        .accessibilityIdentifier("cart.clear")
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let message = undo?.undoMessage {
                UndoToast(message: message) { undo?.undoDelete() }
                    .padding(.vertical, Spacing.sm)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? .none : .snappyValue, value: undo?.undoMessage)
        .onAppear { if undo == nil { undo = GroceryListViewModel() } }
    }

    private var undoModel: GroceryListViewModel {
        if let undo { return undo }
        let model = GroceryListViewModel()
        undo = model
        return model
    }
}

private struct CartItemRow: View {
    let item: CartItem
    @State private var cart = ShoppingCartService.shared
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // At accessibility sizes the stepper and total go under the name instead of squeezing it.
        let large = dynamicTypeSize.isAccessibilitySize
        let rowLayout = large
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(spacing: Spacing.md))
        rowLayout {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(item.name).font(.subheadline).fontWeight(.medium)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: Spacing.xs) {
                    Text(cart.isEstimated(item.catalogId, store: item.store) ? "est." : "your price")
                    Text(Money.format(eur: item.price)).monospacedDigit()
                }
                .font(.caption).foregroundStyle(Color.labelSecondary)
            }
            if !large { Spacer(minLength: Spacing.sm) }
            HStack(spacing: Spacing.md) {
                QuantityStepper(quantity: item.quantity, name: item.name,
                                onAdd:    { cart.add(CatalogItem(id: item.catalogId, name: item.name, category: CatalogCategory(rawValue: item.category) ?? .snacks),
                                                     store: .catalog) },
                                onRemove: { cart.remove(item.catalogId, store: item.store) })
                Text(Money.format(eur: item.lineTotal))
                    .font(.subheadline).fontWeight(.semibold).monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .contentTransition(.numericText())
            }
        }
        .padding(.vertical, Spacing.xs)
    }
}

#Preview { StoreBrowserView() }
