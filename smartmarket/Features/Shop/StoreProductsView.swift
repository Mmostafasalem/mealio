import SwiftUI

struct StoreProductsView: View {

    let store: ShopStore

    @State private var cart = ShoppingCartService.shared
    @State private var searchQuery = ""
    @State private var selectedCategory: CatalogCategory? = nil
    @State private var filterTask: Task<Void, Never>?
    @State private var displayItems: [CatalogItem] = CatalogItem.all
    /// Items that match category + search, before the price filter (for "12 of 40 products").
    @State private var matchingCount = CatalogItem.all.count
    @State private var showPriceFilter = false
    /// `nil` = no limit on that side.
    @State private var minPrice: Double?
    @State private var maxPrice: Double?
    @State private var priceBounds: ClosedRange<Double> = 0...1
    /// The person's diets, and the foods they hide (the food picker's rule): hidden here too
    /// until "Show all", then marked.
    @State private var diets: Set<DietaryPreference> = []
    @State private var hidden = HiddenFoods(sections: [], items: [])
    @State private var hiddenIDs: Set<String> = []
    @State private var showsHidden = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Slider step: ten cents.
    private static let priceStep = 0.1

    var body: some View {
        VStack(spacing: 0) {
            categoryStrip
            priceFilter
            productList
        }
        .background(Color.surfaceGrouped.ignoresSafeArea())
        .navigationTitle("Catalogue")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchQuery, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: String(localized: "Search \(CatalogItem.countText(showsHidden ? CatalogItem.all.count : CatalogItem.all.count - hiddenIDs.count)) products", bundle: .app))
        // One way to the list: the "View list" bar (UX review N12), not a second cart button here.
        .onChange(of: searchQuery)      { _, _ in scheduleFilter() }
        .onChange(of: selectedCategory) { _, _ in scheduleFilter() }
        .onChange(of: minPrice)         { _, _ in scheduleFilter() }
        .onChange(of: maxPrice)         { _, _ in scheduleFilter() }
        // A price correction moves the product within (or out of) the price range.
        .onChange(of: cart.priceOverrides) { _, _ in scheduleFilter() }
        .onChange(of: showsHidden) { _, _ in scheduleFilter() }
        .onAppear {
            let now = Set<DietaryPreference>.load()
            if now != diets {
                diets = now
                hidden = FoodChoices.hidden(diets: now)
                hiddenIDs = Set(hidden.items.map(\.id))
            }
            scheduleFilter()
        }
    }

    // MARK: - Category strip

    private var categoryStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.sm) {
                FilterChip(label: "All", isSelected: selectedCategory == nil) {
                    selectedCategory = nil
                }
                ForEach(CatalogCategory.allCases) { cat in
                    FilterChip(label: cat.displayName, isSelected: selectedCategory == cat) {
                        selectedCategory = (selectedCategory == cat) ? nil : cat
                    }
                }
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.xs)
        }
        .sensoryFeedback(.selection, trigger: selectedCategory)
        .background(Color.surface)
        .overlay(Divider(), alignment: .bottom)
    }

    // MARK: - Price filter

    /// Cheapest to dearest catalogue estimate, widened to the 10-cent grid.
    /// Prices the user entered don't stretch the slider: a thumb left at either
    /// end leaves that side open (nil), so an entered price outside the bounds
    /// still shows unless the user moves that thumb.
    private func computePriceBounds() -> ClosedRange<Double> {
        let prices = CatalogItem.all.map { $0.estimatedPrice(for: store) }.filter { $0.isFinite && $0 > 0 }
        guard let lo = prices.min(), let hi = prices.max() else { return 0...1 }
        let step = Self.priceStep
        let a = (lo / step).rounded(.down) * step
        let b = max((hi / step).rounded(.up) * step, a + step)
        return ((a * 100).rounded() / 100)...((b * 100).rounded() / 100)
    }

    private var isPriceFiltered: Bool { minPrice != nil || maxPrice != nil }

    private func euro(_ v: Double) -> String { Money.format(eur: v) }

    private var priceSummary: String {
        let b = priceBounds
        guard isPriceFiltered else { return "Any price" }
        return euro(max(minPrice ?? b.lowerBound, b.lowerBound)) + "–" + euro(min(maxPrice ?? b.upperBound, b.upperBound))
    }

    private var priceFilter: some View {
        let b = priceBounds
        let low = Binding<Double>(
            get: { motionClamp(minPrice ?? b.lowerBound, b.lowerBound, b.upperBound) },
            set: { minPrice = $0 <= b.lowerBound + 0.001 ? nil : $0 }
        )
        let high = Binding<Double>(
            get: { motionClamp(maxPrice ?? b.upperBound, b.lowerBound, b.upperBound) },
            set: { maxPrice = $0 >= b.upperBound - 0.001 ? nil : $0 }
        )
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                showPriceFilter.toggle()
            } label: {
                HStack(spacing: Spacing.sm) {
                    Image(systemName: "tag")
                        .foregroundStyle(Color.labelSecondary)
                        .accessibilityHidden(true)
                    Text("Price")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.labelPrimary)
                    Spacer(minLength: Spacing.sm)
                    Text(priceSummary)
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(isPriceFiltered ? Color.labelPrimary : Color.labelSecondary)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.labelTertiary)
                        .rotationEffect(.degrees(showPriceFilter ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Price filter")
            .accessibilityValue(priceSummary)
            .accessibilityHint(showPriceFilter ? "Hides the price range" : "Shows a price range for catalogue products")
            .accessibilityIdentifier("shop.priceFilter")

            if showPriceFilter {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    RangeSlider(lower: low, upper: high, in: b, step: Self.priceStep,
                                lowerLabel: "Minimum price", upperLabel: "Maximum price", format: euro)
                        .padding(.horizontal, Spacing.xs)
                    HStack(spacing: Spacing.sm) {
                        Text(String(localized: "\(displayItems.count) of \(matchingCount) products", bundle: .app))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(Color.labelSecondary)
                            .accessibilityIdentifier("shop.priceFilterCount")
                        Spacer(minLength: Spacing.sm)
                        if isPriceFiltered {
                            Button("Clear filter") { minPrice = nil; maxPrice = nil }
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Color.brandPrimary)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                                .accessibilityIdentifier("shop.priceFilterClear")
                        }
                    }
                    .frame(minHeight: 44)
                }
                .padding(.bottom, Spacing.xs)
                .transition(.opacity)
            }
        }
        .padding(.horizontal, Spacing.lg)
        .background(Color.surface)
        .overlay(Divider(), alignment: .bottom)
        .animation(reduceMotion ? .none : .snappyValue, value: showPriceFilter)
        .animation(reduceMotion ? .none : .snappyValue, value: isPriceFiltered)
    }

    // MARK: - Product list

    @ViewBuilder
    private var productList: some View {
        List {
            if !hidden.isEmpty { hiddenLine }
            if displayItems.isEmpty && !searchQuery.isEmpty {
                ContentUnavailableView.search(text: searchQuery)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else if displayItems.isEmpty && isPriceFiltered {
                ContentUnavailableView {
                    Label("No products in this price range", systemImage: "tag")
                } description: {
                    Text("Widen the range or clear the price filter.")
                } actions: {
                    Button("Clear filter") { minPrice = nil; maxPrice = nil }
                        .font(.subheadline.weight(.semibold))
                        // Ink, not the accent: the accent is never text (DESIGN.md › Colors).
                        .foregroundStyle(Color.brandPrimary)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            } else {
                ForEach(displayItems) { item in
                    ProductShopRow(item: item, store: store,
                                   hiddenFor: hiddenIDs.contains(item.id) ? diets.conflicting(item, owned: true) : [])
                }
            }
        }
        .listStyle(.plain)
        .scrollDismissesKeyboard(.immediately)
        // Floats over the list; the inset lets the last rows scroll clear of it.
        .safeAreaInset(edge: .bottom, spacing: 0) { CartToast() }
    }

    /// "Hidden for your diet: 152 foods · Show all", as in the food picker.
    private var hiddenLine: some View {
        HStack(spacing: Spacing.sm) {
            Label {
                Text(showsHidden ? "Showing foods your diet hides, marked." : String(localized: "Hidden for your diet: \(hidden.summary)", bundle: .app))
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: showsHidden ? "eye" : "eye.slash")
            }
            .font(.footnote)
            .foregroundStyle(Color.labelSecondary)
            .accessibilityIdentifier("shop.hiddenLine")
            Spacer(minLength: Spacing.sm)
            Button(showsHidden ? "Hide them" : "Show all") {
                withAnimation(reduceMotion ? .reducedFade : .snappyValue) { showsHidden.toggle() }
            }
            .font(.footnote.weight(.semibold))
            // Ink, not the accent: the accent is 2.3:1 on the fill and is never text (DESIGN.md › Colors).
            .foregroundStyle(Color.brandPrimary)
            .buttonStyle(.borderless)
            .frame(minHeight: 44)
            .accessibilityIdentifier("shop.showHidden")
        }
        .listRowBackground(Color.surfaceSecondary)
    }

    // MARK: - Filtering

    private func scheduleFilter() {
        filterTask?.cancel()
        filterTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 80_000_000)
            guard !Task.isCancelled else { return }
            let bounds = computePriceBounds()
            if bounds != priceBounds { priceBounds = bounds }
            var base = showsHidden || hiddenIDs.isEmpty ? CatalogItem.all : CatalogItem.all.filter { !hiddenIDs.contains($0.id) }
            if let cat = selectedCategory { base = base.filter { $0.category == cat } }
            let q = searchQuery.lowercased()
            if !q.isEmpty { base = CatalogSearch.filter(base, query: q) }
            matchingCount = base.count
            if minPrice != nil || maxPrice != nil {
                let lo = minPrice ?? -.infinity, hi = maxPrice ?? .infinity
                // a cent of slack so a €2.40 limit keeps a €2.40 product
                base = base.filter {
                    let p = cart.effectivePrice(for: $0, store: store)
                    return p >= lo - 0.005 && p <= hi + 0.005
                }
            }
            displayItems = base
        }
    }
}

// MARK: - Filter chip

private struct FilterChip: View {
    let label: String
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            // A 36 pt pill (DESIGN.md › chip) inside a 44 pt tap area. Selected: tint fill
            // and the selection outline, like every chip in the app.
            Text(label)
                .font(.subheadline)
                .fontWeight(isSelected ? .semibold : .regular)
                .lineLimit(1)
                .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.xs)
                .frame(minHeight: 36)
                .background(isSelected ? Color.brandLight : Color.surfaceSecondary, in: Capsule())
                .foregroundStyle(Color.labelPrimary)
                .selectionOutline(isSelected, cornerRadius: .infinity, showsResting: false)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Product row

struct ProductShopRow: View {
    let item: CatalogItem
    let store: ShopStore
    /// The person's diets that hide this food (shown after "Show all").
    var hiddenFor: [DietaryPreference] = []
    @State private var cart = ShoppingCartService.shared
    @State private var showPriceEditor = false
    @State private var priceInput = ""
    @State private var priceError: String?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isEstimated: Bool  { cart.isEstimated(item.id, store: store.name) }
    private var price: Double      { cart.effectivePrice(for: item, store: store) }
    private var qty: Int           { cart.quantity(of: item.id, store: store.name) }

    var body: some View {
        let rowLayout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.md))
            : AnyLayout(HStackLayout(spacing: Spacing.md))
        rowLayout {
            // Name with the price right under it (UX review N12: one compact block, no
            // repeated category icon). The block is the price editor's button: the pencil
            // says the price can be changed, and the block is the 44 pt target.
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Button {
                    priceInput = Money.inputText(eur: price)
                    priceError = nil
                    showPriceEditor = true
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .font(.body)
                            .foregroundStyle(Color.labelPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: Spacing.xs) {
                            Text(Money.format(eur: price)).monospacedDigit()
                                .foregroundStyle(Color.labelPrimary)
                            Text(isEstimated ? "est." : "your price")
                                .foregroundStyle(Color.labelPrimary)
                            Image(systemName: "pencil")
                                .imageScale(.small)
                                .foregroundStyle(Color.labelSecondary)
                                .accessibilityHidden(true)
                        }
                        .font(.footnote)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Edit price for \(item.name.localizedForApp)", bundle: .app))
                .accessibilityValue(isEstimated ? String(localized: "Estimate \(Money.format(eur: price))", bundle: .app)
                                                : String(localized: "Your price \(Money.format(eur: price))", bundle: .app))
                if !hiddenFor.isEmpty {
                    FoodDietBadge(diets: hiddenFor)
                }
            }

            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Spacing.sm) }

            QuantityStepper(
                quantity: qty,
                name: item.name.localizedForApp,
                onAdd:    { cart.add(item, store: store) },
                onRemove: { cart.remove(item.id, store: store.name) }
            )
        }
        .padding(.vertical, Spacing.xs)
        .frame(minHeight: 72 - 2 * Spacing.sm)
        .contentShape(Rectangle())
        // On the list: the theme's tint, the app's one highlight background (DESIGN.md › Colors).
        .listRowBackground(qty > 0 ? Color.brandLight.opacity(0.6) : Color.surface)
        .animation(reduceMotion ? .none : .snappyValue, value: qty)
        .sheet(isPresented: $showPriceEditor) { priceEditorSheet }
    }

    private var priceEditorSheet: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: Spacing.sm) {
                        Text(Money.symbol())
                            .foregroundStyle(Color.labelSecondary)
                            .accessibilityHidden(true)
                        TextField(Money.inputText(eur: 2.5), text: $priceInput)
                            .font(.body.monospacedDigit())
                            .keyboardType(.decimalPad)
                            .accessibilityLabel("Price in \(Money.current.name)")
                            .accessibilityIdentifier("shop.priceInput")
                            .onChange(of: priceInput) { _, _ in priceError = nil }
                    }
                    if let priceError {
                        Label(priceError, systemImage: "exclamationmark.circle.fill")
                            .font(.footnote).foregroundStyle(Color.brandDanger)
                            .accessibilityIdentifier("shop.priceError")
                    }
                } header: {
                    // The product's own name, as written (not upper-cased like a section label).
                    Text(item.name).textCase(nil)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.labelPrimary)
                } footer: {
                    Text("Enter the price you actually pay. It replaces the estimate everywhere in the app.")
                        .font(.footnote)
                }
            }
            .navigationTitle("Set real price")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        // Typed in the chosen currency, kept in euros like every price.
                        let range = ShoppingCartService.priceRange
                        switch Money.validateLocal(priceInput, eurRange: range) {
                        case .success(let eur):
                            cart.setRealPrice(min(max(eur, range.lowerBound), range.upperBound), for: item.id, store: store.name)
                            showPriceEditor = false
                        case .failure(let problem):
                            priceError = Money.message(for: problem, example: Money.inputText(eur: 2.5))
                            UIAccessibility.post(notification: .announcement, argument: priceError)
                        }
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showPriceEditor = false }
                }
            }
        }
        // Full height at accessibility sizes, where half a screen shows only the title and the field.
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Quantity stepper (shared)

struct QuantityStepper: View {
    let quantity: Int
    /// Item name, spoken by VoiceOver.
    var name: String = "item"
    let onAdd: () -> Void
    let onRemove: () -> Void

    var body: some View {
        // "Add +" that opens in place into "− n +".
        CartButton(quantity: quantity, max: Self.maxQuantity, name: name, onAdd: onAdd, onRemove: onRemove)
    }

    /// Past this the plus kicks back instead of adding.
    static let maxQuantity = 99
}

#Preview {
    NavigationStack {
        StoreProductsView(store: .catalog)
    }
}
