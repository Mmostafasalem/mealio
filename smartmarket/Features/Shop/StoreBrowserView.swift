import SwiftUI
import TipKit

/// The two halves of Shop (UX review section 3): what you need to buy, and what you have.
enum ShopSegment: String, CaseIterable, Identifiable {
    case toBuy, atHome
    var id: String { rawValue }
    var title: String { self == .toBuy ? "To buy" : "At home" }
}

struct StoreBrowserView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var cart = ShoppingCartService.shared
    @State private var list = ShoppingListModel()
    @State private var segment: ShopSegment = .toBuy
    @State private var showBudgetEditor = false
    @State private var budgetInput = ""
    @FocusState private var budgetFocused: Bool
    @State private var budgetError: String?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let budgetTip = WeeklyBudgetTip()

    var body: some View {
        NavigationStack {
            Group {
                switch segment {
                case .toBuy: toBuyPage
                case .atHome: StockView(embedded: true)
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) { segmentPicker }
            .navigationTitle("Shop")
            // Inline: the switch is pinned right under the bar (a large title can't sit above
            // a pinned control without leaving an empty band when the page switches).
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if segment == .toBuy {
                    ToolbarItem(placement: .topBarTrailing) { ShoppingListMenu(model: list) }
                }
                NourloToolbarItem()
            }
        }
        .sheet(isPresented: $showBudgetEditor) { budgetSheet }
        .task(id: cart.weeklyBudget) {
            WeeklyBudgetTip.hasCustomBudget = cart.weeklyBudget != 60  // ShoppingCartService's default budget
        }
        .onReceive(NotificationCenter.default.publisher(for: .openShoppingList)) { _ in segment = .toBuy }
        .onReceive(NotificationCenter.default.publisher(for: .openAtHome)) { _ in segment = .atHome }
    }

    /// "To buy" / "At home", pinned under the title (a native segmented control).
    private var segmentPicker: some View {
        Picker("Shop", selection: $segment) {
            ForEach(ShopSegment.allCases) { segment in
                Text(segment.title.localizedForApp).tag(segment)
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.sm)
        .background(Color.surfaceGrouped)
        .sensoryFeedback(.selection, trigger: segment)
        .accessibilityIdentifier("shop.segment")
        .tourTarget(.cart)
    }

    // MARK: - To buy

    /// Budget (estimated total and what's left), the list by aisle, Add food, then this
    /// week's suggestions and what the prices are (UX layout "Shop: To buy").
    private var toBuyPage: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: Spacing.xl) {
                    budgetCard
                        .id(TourTarget.budget).tourTarget(.budget)
                    // Inline under the card, so it never covers the Edit button.
                    TipView(budgetTip, arrowEdge: .top)
                    if cart.cartItems.isEmpty {
                        ShoppingListEmpty()
                    } else {
                        ShoppingListSections(model: list)
                    }
                    AddFoodLink()
                        .id(TourTarget.catalogue).tourTarget(.catalogue)
                    WeeklyGroceryCard()
                        .id(TourTarget.weeklyGroceries).tourTarget(.weeklyGroceries)
                    // What these prices are and which currency.
                    aboutPrices
                        .id(TourTarget.aboutPrices).tourTarget(.aboutPrices)
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.top, Spacing.sm)
                .padding(.bottom, Spacing.xxl)
            }
            // On the scroll view itself: on the wrapped page it wasn't always exposed after
            // switching back from At home or the catalogue, and UI tests lost the page.
            .accessibilityIdentifier("shop.toBuy")
            .tourScrolling([.shop], proxy: proxy)
        }
        .background { GrainyGradient().ignoresSafeArea() }
        .safeAreaInset(edge: .bottom, spacing: 0) { ShoppingListBottomBar(model: list) }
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
                    // A pencil: the budget is typed now, not set on a slider.
                    Label("Edit", systemImage: "pencil")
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
            // Stacked at accessibility sizes, the header kept to its text width and sat centred.
            .frame(maxWidth: .infinity, alignment: .leading)

            // Progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.progressTrack).frame(height: 8)
                    Capsule()
                        // Red only when the list costs more than the budget (UX review N22).
                        .fill(cart.isOverBudget ? Color.brandDanger : Color.progress)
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

    // MARK: - Budget sheet

    private var budgetSheet: some View {
        NavigationStack {
            Form {
                Section(String(localized: "Weekly grocery budget in \(Money.current.code)", bundle: .app)) {
                    // Typed, not a ruler (owner, 2 Dec 2026): a budget is a number people know.
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                        Text(Money.symbol())
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(Color.labelSecondary)
                            .accessibilityHidden(true)
                        TextField(Money.inputText(eur: 60), text: $budgetInput)
                            .font(.largeTitle.weight(.bold).monospacedDigit())
                            .keyboardType(.decimalPad)
                            .focused($budgetFocused)
                            .accessibilityLabel("Weekly budget in \(Money.current.name)")
                            .accessibilityIdentifier("shop.budgetInput")
                            .onChange(of: budgetInput) { _, _ in budgetError = nil }
                    }
                    .padding(.vertical, Spacing.xs)
                    if let budgetError {
                        Label(budgetError, systemImage: "exclamationmark.circle.fill")
                            .font(.footnote).foregroundStyle(Color.brandDanger)
                            .accessibilityIdentifier("shop.budgetError")
                    }
                }
                Section {
                    Text("The budget bar fills as your shopping list grows and turns red only if the list costs more than the budget. Under it you see how much is left.")
                        .font(.footnote).foregroundStyle(Color.labelSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    AboutPricesNote(compact: true)
                }
            }
            .navigationTitle("Set budget")
            .onAppear { budgetFocused = true }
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
        // Full height at accessibility sizes, where half a screen shows only the title and the field.
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

#Preview { StoreBrowserView() }
