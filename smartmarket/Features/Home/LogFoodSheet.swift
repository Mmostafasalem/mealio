import SwiftUI
import TipKit

/// Source-backed food logging. Quick-add uses the explicitly displayed 100 g/ml basis;
/// the row opens the source and portion editor.
struct LogFoodSheet: View {

    @Bindable var vm: HomeViewModel
    var onSelect: ((NutritionFood, Double) -> Void)? = nil
    /// With `onSelect`: the foods are picked for something else (a meal photo), not added to stock.
    var pickTitle: String? = nil
    /// Adding to At home from the amount screen: the food, the amount and the optional use-by day.
    /// Without it, `onSelect` gets the food and amount.
    var onStock: ((NutritionFood, Double, Date?) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    @State private var slot: MealSlot = .suggested()
    @State private var query: String = ""
    @State private var addedToast: String?
    @State private var detailFood: NutritionFood?
    @State private var catalog = NutritionCatalogService.shared
    /// Products are searched worldwide (the market switch was removed on 16 Nov 2026).
    private let market: NutritionCatalogService.Market = .worldwide
    @State private var productPage = 0
    @State private var hasMoreProducts = false
    @State private var showCustomCreator = false
    @State private var pendingCustom: NutritionFood?
    @State private var products: [NutritionFood] = []
    @State private var productNotice: String?
    @State private var isSearching = false
    @State private var lookupTask: Task<Void, Never>?
    /// Looks up packaged products a moment after typing stops (on unless turned off here).
    @AppStorage("autoProductSearch_v1") private var autoProductSearch = true
    @State private var autoSearchTask: Task<Void, Never>?
    @State private var toastDismissTask: Task<Void, Never>?
    @State private var showScanner = false
    @State private var scanned: ScannedBarcode?
    @State private var scanState: ScanState = .idle
    @State private var scanTask: Task<Void, Never>?
    @State private var scanOpenTask: Task<Void, Never>?
    private let scanTip = ScanBarcodeTip()
    @State private var pending = PendingMealStore.shared
    @State private var clarifying: PendingMeal?
    @State private var showRecipeImport = false
    @State private var showPhoto = false
    @State private var stock = StockStore.shared

    /// Where a barcode lookup stands; shown at the top of the list.
    private enum ScanState: Equatable {
        case idle
        case looking(String)
        case noMatch(String)
        case failed(String, String)
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The round icon at the start of each food row, scaled with the text.
    @ScaledMetric(relativeTo: .subheadline) private var rowBadge: CGFloat = 34

    /// Offline matches for the current text: searched once per change, not on every redraw.
    @State private var results: [NutritionFood] = []
    /// Wikibooks recipes, read in the background when the sheet opens.
    @State private var cookbook: [CookbookRecipe] = []
    /// The sheet's one-time setup (meal slot) has run; pushes and pops don't redo it.
    @State private var didSetUp = false
    private var recipeResults: [CookbookRecipe] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard onSelect == nil, q.count >= 2 else { return [] }
        return Array(cookbook.filter { $0.title.localizedStandardContains(q) }.prefix(8))
    }

    /// The first offline match whose name starts with what was typed, offered as ghost text.
    private var suggestion: String? {
        guard query.count >= 2, !query.hasSuffix("  ") else { return nil }
        return results.first { GhostSuggestionField.remainder(of: $0.name, after: query) != nil }?.name
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if onSelect == nil { slotPicker }
                searchField
                List {
                    if let error = catalog.loadError { Text(error).foregroundStyle(Color.brandDanger) }
                    if scanState != .idle { scanSection }
                    if BarcodeScannerView.shouldOffer && scanState == .idle {
                        TipView(scanTip, arrowEdge: .top)
                            .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
                            .listRowBackground(Color.clear)
                    }
                    if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        if onSelect == nil && !pending.meals.isEmpty {
                            Section {
                                ForEach(pending.meals) { meal in
                                    Button { clarifying = meal } label: { PendingMealRow(meal: meal) }
                                        .buttonStyle(.plain)
                                        .accessibilityIdentifier("logFood.toClarify")
                                }
                            } header: {
                                Label("To clarify", systemImage: "camera.viewfinder")
                            } footer: {
                                Text("Meal photos you saved for later. Tap one to say what was in it.")
                            }
                        }
                        if onSelect == nil {
                            Section {
                                Button { showRecipeImport = true } label: {
                                    Label("Add a recipe I'm following", systemImage: "text.book.closed")
                                }
                                .accessibilityIdentifier("logFood.addRecipe")
                                NavigationLink {
                                    CookbookBrowserView(slot: slot)
                                } label: {
                                    Label("Browse Wikibooks recipes", systemImage: "book")
                                }
                                .accessibilityIdentifier("logFood.browseRecipes")
                            } footer: {
                                Text(String(localized: "Paste, link or photograph a recipe you're cooking and Nourlo works out a serving. Or log one of about \((cookbook.isEmpty ? 1500 : cookbook.count).formatted()) Wikibooks recipes per serving. Nutrition is estimated from USDA values for the ingredients.", bundle: .app))
                                    .font(.footnote).foregroundStyle(Color.labelSecondary)
                            }
                        }
                        if !catalog.customFoods.isEmpty {
                            Section("Your dishes and restaurant entries") {
                                ForEach(catalog.customFoods) { food in
                                    row(food).swipeActions {
                                        Button("Delete", role: .destructive) { catalog.removeCustom(food.id) }
                                    }
                                }
                            }
                        }
                        if !vm.recentNutritionFoods.isEmpty {
                            Section("Recent foods") {
                                ForEach(vm.recentNutritionFoods) { food in row(food) }
                            }
                        }
                        if onSelect == nil && !vm.plannedEntries(for: slot).isEmpty {
                            Section("From today's plan") {
                                ForEach(vm.plannedEntries(for: slot)) { entry in
                                    planRow(entry)
                                }
                                Text("One tap logs the planned portions of each food and takes them from At home where you have them.")
                                    .font(.footnote).foregroundStyle(Color.labelSecondary)
                            }
                        }
                    } else {
                        if !recipeResults.isEmpty {
                            Section("Wikibooks recipes") {
                                ForEach(recipeResults) { recipe in row(recipe.servingFood) }
                            }
                        }
                        if !results.isEmpty {
                            Section("Offline foods and saved products") {
                                ForEach(results) { food in row(food) }
                                if results.count == 60 {
                                    Text("Showing the first 60 matches. Add preparation or ingredient details to narrow your search.")
                                        .font(.footnote).foregroundStyle(Color.labelSecondary)
                                }
                            }
                        }
                        Section("Packaged products") {
                            Toggle("Look up products as I type", isOn: $autoProductSearch)
                                .toggleStyle(.spring)
                                .accessibilityIdentifier("logFood.autoProducts")
                            Button { searchProducts() } label: {
                                Label(isSearching ? "Searching products…" : "Search Open Food Facts now", systemImage: "magnifyingglass")
                            }
                            .disabled(isSearching || query.trimmingCharacters(in: .whitespacesAndNewlines).count < 2)
                            .accessibilityIdentifier("logFood.searchProducts")
                            Text(autoProductSearch
                                 ? "A moment after you stop typing, your search text (and nothing else) is sent to Open Food Facts to find packaged products. Your profile and food log are never sent. Turn this off to search only when you tap."
                                 : "Sends only your search or barcode to Open Food Facts, and only when you tap. Your profile and food log are not sent.")
                                .font(.footnote).foregroundStyle(Color.labelSecondary)
                            if isSearching { ProgressView() }
                            if let notice = productNotice { Text(notice).font(.footnote).foregroundStyle(Color.labelSecondary) }
                            ForEach(products) { food in row(food) }
                            if hasMoreProducts {
                                Button("Load more products") { searchProducts(loadMore: true) }
                                    .disabled(isSearching)
                                    .accessibilityIdentifier("logFood.loadMore")
                            }
                        }
                        if results.isEmpty && products.isEmpty && !isSearching {
                            Text("No local matches. Try an ingredient name in English, Lithuanian or Arabic, search products, or add the dish from its menu nutrition or ingredients.")
                                .font(.footnote).foregroundStyle(Color.labelSecondary)
                        }
                    }
                    Section {
                        Button("Add a recipe or restaurant dish") { showCustomCreator = true }
                            .accessibilityIdentifier("logFood.createDish")
                        Text("No database includes every restaurant or homemade recipe. Published menu entries can be saved per serving; recipes are calculated from their actual ingredients and final cooked weight.")
                            .font(.footnote).foregroundStyle(Color.labelSecondary)
                    }
                    Section {
                        Link("USDA FoodData Central", destination: URL(string: "https://fdc.nal.usda.gov/")!)
                        Link("Open Food Facts · ODbL database", destination: URL(string: "https://world.openfoodfacts.org/terms-of-use")!)
                        Text("Also the official food tables of France, the UK, Germany, Denmark, Norway, Sweden and Japan. Each food names its table; all are credited in Profile › Acknowledgements.")
                            .font(.footnote).foregroundStyle(Color.labelSecondary)
                        Text("Nutrition varies by product and preparation. Check the package label for the food you eat.")
                            .font(.footnote).foregroundStyle(Color.labelSecondary)
                    }
                }
                .listStyle(.insetGrouped)
                .scrollDismissesKeyboard(.immediately)
                .navigationDestination(item: $detailFood) { food in
                    ServingDetailView(food: food, slot: slot, actionTitle: onSelect == nil ? nil : (pickTitle ?? "Add to At home"),
                                      stocking: onSelect != nil && pickTitle == nil,
                                      slotSelection: onSelect == nil ? $slot : nil) { food, grams, kcal, useBy in
                        // A scanned or searched product is saved only once it's actually used
                        // (`HomeViewModel.logFood` saves it when logging). Going to stock, it
                        // carries the package size and pieces set on the screen, and its use-by day.
                        if let onStock, pickTitle == nil { catalog.remember(food); onStock(food, grams, useBy) }
                        else if let onSelect { catalog.remember(food); onSelect(food, grams) }
                        else { vm.logFood(food, slot: slot, amount: grams, kcal: kcal); LogFoodTip().invalidate(reason: .actionPerformed) }
                        dismiss()
                    }
                }
            }
            .task {
                guard onSelect == nil, cookbook.isEmpty else { return }
                let prefs = Set<DietaryPreference>.load()
                cookbook = await Task.detached(priority: .utility) { CookbookLibrary.recipes.filter { $0.fits(prefs) } }.value
            }
            .navigationTitle(onSelect == nil ? "Add food" : pickTitle == nil ? "Add to At home" : "Choose a food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showCustomCreator = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Add a recipe or restaurant dish")
                        .accessibilityIdentifier("logFood.createDishToolbar")
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(isPresented: $showCustomCreator, onDismiss: {
                if let food = pendingCustom { detailFood = food; pendingCustom = nil }
            }) {
                CustomNutritionEntryView(catalog: catalog, market: market) { pendingCustom = $0 }
            }
            .sheet(isPresented: $showRecipeImport) {
                RecipeImportSheet(slot: slot) { showRecipeImport = false }
            }
            .sheet(isPresented: $showPhoto) {
                VoiceCommandSheet(photoMode: true, close: { showPhoto = false }, navigate: { _ in showPhoto = false })
            }
            .sheet(item: $clarifying) { meal in
                ClarifyMealSheet(meal: meal) { clarifying = nil }
            }
            .sheet(isPresented: $showScanner, onDismiss: {
                if let code = scanned { scanned = nil; lookUp(code) }
            }) {
                BarcodeScannerSheet { scanned = $0 }
            }
            .overlay(alignment: .bottom) { toast }
            .task(id: query) {
                // A short pause while typing fast, then one search of the catalogue, off the main
                // thread so the letters appear as they are typed.
                if !query.isEmpty { try? await Task.sleep(for: .milliseconds(150)) }
                guard !Task.isCancelled else { return }
                let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
                let found = text.isEmpty ? [] : await catalog.searchEverythingInBackground(query)
                guard !Task.isCancelled else { return }
                results = found
            }
            .onChange(of: query) {
                lookupTask?.cancel()
                products = []
                productNotice = nil
                isSearching = false
                productPage = 0
                hasMoreProducts = false
                scheduleAutoProductSearch()
            }
            .onChange(of: autoProductSearch) { scheduleAutoProductSearch() }
            .onDisappear { lookupTask?.cancel(); autoSearchTask?.cancel(); scanTask?.cancel(); scanOpenTask?.cancel() }
            .onAppear {
                // Also fires when coming back from a pushed food or the recipe browser:
                // the meal chosen here stays, and a search that leaving cancelled is reset.
                if isSearching { isSearching = false }
                guard !didSetUp else { return }
                didSetUp = true
                // Brings "From today's plan" to today if the day has changed.
                vm.activate()
                catalog.reloadSaved()
                slot = vm.logSheetSlot ?? .suggested()
                // Opened from a "Scan" widget, control or shortcut: start with the camera.
                takeScanRequest()
            }
            // A scan request while the logger is already open.
            .onChange(of: AppRouter.shared.scanRequestID) { _, _ in takeScanRequest() }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - Slot picker

    private var slotPicker: some View {
        Picker("Meal", selection: $slot) {
            ForEach(MealSlot.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, Spacing.lg)
        .padding(.top, Spacing.sm)
    }

    // MARK: - Search

    private var searchField: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.labelSecondary)
                .accessibilityHidden(true)
            // Letters land with a bounce; a matching food name is offered as ghost text.
            GhostSuggestionField(
                placeholder: "Search foods",
                text: $query,
                suggestion: suggestion,
                accessibilityIdentifier: pickTitle == nil ? "logFood.search" : "pickFood.search",
                returnKey: .search,
                acceptIdentifier: "logFood.acceptSuggestion"
            ) {
                searchProducts()
                return true
            }
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color.labelSecondary)
                        .minTapTarget()
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
            if BarcodeScannerView.shouldOffer {
                Button { openScanner() } label: {
                    Image(systemName: "barcode.viewfinder")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.brandPrimary)
                        .minTapTarget()
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Scan barcode")
                .accessibilityHint("Reads a package barcode with the camera")
                .accessibilityIdentifier("logFood.scan")
            }
            // A meal photo: online AI names the foods when it's offered; otherwise (or if you
            // don't finish now) the photo waits under "To clarify".
            if onSelect == nil {
                Button { showPhoto = true } label: {
                    Image(systemName: "camera.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.brandPrimary)
                        .minTapTarget()
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Snap a meal")
                .accessibilityHint(MealPhotoAccess.isUsable ? "Online AI names the foods in a photo of your meal" : "Saves a photo of your meal to clarify later")
                .accessibilityIdentifier("logFood.photo")
            }
        }
        // The 44 pt buttons set the height; the leading inset matches the pill's curve.
        .padding(.leading, Spacing.lg)
        .padding(.trailing, Spacing.xs)
        .background(Color.surfaceElevated, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.hairline, lineWidth: 0.5))
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.sm)
    }

    // MARK: - Row

    private func row(_ food: NutritionFood) -> some View {
        HStack(spacing: Spacing.md) {
            // Tapping the info area opens the serving detail (fine-tune → Add).
            Button {
                detailFood = food
            } label: {
                // At accessibility sizes the figure goes under the name and the badge steps
                // aside: in one line they pushed the name out of the row.
                let large = dynamicTypeSize.isAccessibilitySize
                let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
                                   : AnyLayout(HStackLayout(spacing: Spacing.md))
                layout {
                    if !large {
                        Image(systemName: "fork.knife")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.labelPrimary)
                            .frame(width: rowBadge, height: rowBadge)
                            .background(Color.surfaceSecondary, in: Circle())
                            .accessibilityHidden(true)
                    }

                    VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                        Text(food.name).font(.subheadline).fontWeight(.medium)
                            .foregroundStyle(Color.labelPrimary)
                            .rowTitle()
                        Text(verbatim: Self.rowDetail(food))
                            .font(.caption2).foregroundStyle(Color.labelSecondary)
                            .lineLimit(large ? 3 : 1)
                    }
                    if !large { Spacer(minLength: Spacing.sm) }
                    TrailingFigure(value: "\(Int(food.kcal.rounded()).formatted()) kcal",
                                   caption: food.basis == .serving ? "per serving" : String(localized: "per 100 \(food.basis.rawValue)", bundle: .app))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("logFood.food." + food.id)

            // Quick-add at default serving (the 2-tap path).
            Button {
                quickAdd(food)
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Color.labelPrimary)
                    .minTapTarget()
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add \(Self.amountText(food.defaultAmount, basis: food.basis)) of \(food.name.localizedForApp)")
        }
        .padding(.vertical, Spacing.xs / 2)
    }

    /// The small line under a result: its basis and where it comes from. A recipe says what
    /// kind of recipe it is ("per serving" is already beside its calories).
    static func rowDetail(_ food: NutritionFood) -> String {
        let basis = food.subtitle.localizedForApp
        switch food.source {
        case .usda:
            let kind = food.dataset == "survey" ? "as eaten" : food.dataset == "foundation" ? "lab-measured" : "reference"
            return "\(basis) · \(kind.localizedForApp)"
        case .reference: return "\(basis) · \(food.referenceCountry)"
        case .cookbook where food.brand == nil: return "Wikibooks recipe".localizedForApp
        case .regional where food.brand == nil: return "Nourlo recipe estimate".localizedForApp
        default: return basis
        }
    }

    // MARK: - Toast

    @ViewBuilder private var toast: some View {
        if let msg = addedToast {
            Label(msg, systemImage: "checkmark.circle.fill")
                .font(.subheadline).fontWeight(.semibold)
                .foregroundStyle(Color.almond)
                .lineLimit(2)
                .padding(.horizontal, Spacing.lg).padding(.vertical, Spacing.md)
                .background(Color.rhino, in: Capsule())
                .elevation(Elevation.high)
                .padding(.horizontal, Spacing.lg)
                .padding(.bottom, Spacing.xl)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        }
    }

    // MARK: - Actions

    private func quickAdd(_ food: NutritionFood) {
        if let onSelect {
            catalog.remember(food)
            onSelect(food, food.defaultAmount)
            dismiss()
            return
        }
        let summary = stock.summary(for: food, amount: food.defaultAmount)
        guard vm.logFood(food, slot: slot, amount: food.defaultAmount) else {
            showToast(String(localized: "Couldn't add \(food.name.localizedForApp)", bundle: .app))
            return
        }
        LogFoodTip().invalidate(reason: .actionPerformed)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let amount = Self.amountText(food.defaultAmount, basis: food.basis)
        let name = food.name.localizedForApp
        showToast(summary.inStock
                  ? String(localized: "Added \(amount) · \(name) · from At home", bundle: .app)
                  : String(localized: "Added \(amount) · \(name)", bundle: .app))
    }

    /// A planned meal, logged in one tap: each food's planned portion (taken out of My Stock
    /// where it's there), or opened in the review when it has no portions.
    private func planRow(_ entry: MealEntry) -> some View {
        let ingredients = entry.nutritionIngredients ?? []
        let inStock = ingredients.filter { stock.summary(for: $0.food, amount: $0.amount).inStock }.count
        return Button {
            guard !ingredients.isEmpty else { return }
            var logged = 0
            for ingredient in ingredients where vm.logFood(ingredient.food, slot: slot, amount: ingredient.amount) { logged += 1 }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            let name = entry.foodName.localizedForApp
            let kcal = entry.calories.formatted()
            showToast(logged == 0 ? String(localized: "Couldn't log \(name)", bundle: .app)
                      : inStock > 0 ? String(localized: "Logged \(name) · \(kcal) kcal · from At home", bundle: .app)
                      : String(localized: "Logged \(name) · \(kcal) kcal", bundle: .app))
        } label: {
            HStack(spacing: Spacing.md) {
                Image(systemName: "calendar")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.labelPrimary)
                    .frame(width: rowBadge, height: rowBadge)
                    .background(Color.surfaceSecondary, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                    Text(entry.foodName).font(.subheadline.weight(.medium)).foregroundStyle(Color.labelPrimary)
                    Text(ingredients.isEmpty ? "No portions to log" : String(localized: "\((entry.calories).formatted()) kcal · \(inStock) of \(ingredients.count) At home", bundle: .app))
                        .font(.caption2).foregroundStyle(Color.labelSecondary)
                }
                Spacer(minLength: Spacing.sm)
                Image(systemName: "plus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(ingredients.isEmpty ? Color.labelTertiary : Color.labelPrimary)
                    .minTapTarget()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(ingredients.isEmpty)
        .accessibilityLabel(String(localized: "Log \(entry.foodName), \((entry.calories).formatted()) kcal", bundle: .app))
        .accessibilityIdentifier("logFood.plan")
    }

    /// "0.5 serving", "2 servings", "100 g", "250 ml": no truncation, no
    /// trailing zeros.
    static func amountText(_ amount: Double, basis: NutritionFood.Basis, locale: Locale = .current) -> String {
        switch basis {
        case .serving:
            let number = amount.formatted(.number.precision(.fractionLength(0...2)).locale(locale))
            return amount > 1 ? String(localized: "\(number) servings", bundle: .app) : String(localized: "\(number) serving", bundle: .app)
        case .grams, .millilitres: return NumberText.amount(amount, unit: basis.rawValue, locale: locale)
        }
    }

    private func showToast(_ message: String) {
        // Cancel the previous dismiss so a second add isn't cleared early.
        toastDismissTask?.cancel()
        withAnimation(reduceMotion ? .reducedFade : .snappyValue) { addedToast = message }
        UIAccessibility.post(notification: .announcement, argument: message)
        toastDismissTask = Task { @MainActor in
            // Long enough to read "Added 150 g · Chicken breast · from At home".
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? .reducedFade : .snappyValue) { addedToast = nil }
        }
    }

    // MARK: - Barcode

    @ViewBuilder private var scanSection: some View {
        Section("Barcode") {
            switch scanState {
            case .idle:
                EmptyView()
            case .looking(let code):
                HStack(spacing: Spacing.md) {
                    ProgressView()
                    Text(String(localized: "Looking up \(code)…", bundle: .app)).font(.subheadline)
                }
                .accessibilityElement(children: .combine)
            case .noMatch(let code):
                Text(String(localized: "No match for \(code). Enter it yourself.", bundle: .app))
                    .font(.subheadline)
                    .accessibilityIdentifier("logFood.scanNoMatch")
                scanFollowUps
            case .failed(_, let message):
                Text(message).font(.subheadline)
                scanFollowUps
            }
        }
    }

    @ViewBuilder private var scanFollowUps: some View {
        Button("Enter it yourself") { scanState = .idle; showCustomCreator = true }
            .accessibilityIdentifier("logFood.scanManual")
        if BarcodeScannerView.shouldOffer {
            Button("Scan again") { openScanner() }
        }
    }

    private func openScanner() {
        scanTip.invalidate(reason: .actionPerformed)
        scanTask?.cancel()
        scanState = .idle
        showScanner = true
    }

    /// Opens the scanner for a fresh scan request from a widget, control or
    /// shortcut. Only the food logger takes it ("Add to At home" leaves it to
    /// expire). The camera opens once this sheet has finished presenting, so the
    /// nested sheet isn't dropped.
    private func takeScanRequest() {
        guard onSelect == nil, AppRouter.shared.consumeScanRequest(), BarcodeScannerView.shouldOffer else { return }
        guard !showScanner else { return }
        // A sheet already up over the logger would block the scanner's sheet.
        showCustomCreator = false
        scanOpenTask?.cancel()
        scanOpenTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled, !showScanner else { return }
            openScanner()
        }
    }

    private func lookUp(_ code: ScannedBarcode) {
        scanTask?.cancel()
        let shown = GTIN.normalize(code.payload, symbology: code.symbology) ?? code.payload
        scanState = .looking(shown)
        scanTask = Task { @MainActor in
            let outcome = await BarcodeLookupService.shared.lookup(code.payload, symbology: code.symbology)
            guard !Task.isCancelled else { return }
            switch outcome {
            case .found(let food):
                scanState = .idle
                // The same serving editor as a tapped search result; the product is
                // saved only if it is logged.
                detailFood = food
            case .notFound(let found):
                scanState = .noMatch(found)
                UIAccessibility.post(notification: .announcement, argument: "No match for this barcode. Enter it yourself.")
            case .invalidCode(let raw):
                scanState = .failed(raw, "That isn't a product barcode. Try again, or enter it yourself.")
            case .failed(let failedCode, let message):
                scanState = .failed(failedCode, message)
            }
        }
    }

    /// How long typing must pause before products are looked up.
    static let autoSearchPause: TimeInterval = 1.2

    /// Whether a query is worth sending by itself: three letters or more, and
    /// not a half-typed barcode (those are looked up when complete, on a tap or a scan).
    static func isAutoSearchable(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 3, trimmed.count <= 100 else { return false }
        return !trimmed.allSatisfy { $0.isNumber || $0.isWhitespace }
    }

    /// Looks up packaged products once typing has paused, never faster than
    /// Open Food Facts allows. A newer keystroke replaces the pending search.
    private func scheduleAutoProductSearch() {
        autoSearchTask?.cancel()
        // UI tests stay offline and deterministic.
        guard autoProductSearch, !NourloTips.isUITesting(), Self.isAutoSearchable(query) else { return }
        let submitted = query
        let submittedMarket = market
        autoSearchTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.autoSearchPause))
            // Wait out the spacing between searches instead of failing with "please wait".
            while !Task.isCancelled, catalog.secondsUntilNextSearch > 0 {
                try? await Task.sleep(for: .seconds(min(catalog.secondsUntilNextSearch + 0.05, 1)))
            }
            guard !Task.isCancelled, submitted == query, submittedMarket == market, products.isEmpty, !isSearching else { return }
            searchProducts()
        }
    }

    private func searchProducts(loadMore: Bool = false) {
        guard !isSearching else { return }
        autoSearchTask?.cancel()
        // A typed barcode takes the scanner's path: check digit, UPC as 13 digits, the same parsing.
        let typed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !loadMore, (8...14).contains(typed.count), typed.allSatisfy({ $0.isASCII && $0.isNumber }) {
            lookUp(ScannedBarcode(payload: typed, symbology: .unknown))
            return
        }
        let submitted = query
        let submittedMarket = market
        let nextPage = loadMore ? productPage + 1 : 1
        isSearching = true
        productNotice = nil
        lookupTask = Task { @MainActor in
            defer { isSearching = false }
            // Open Food Facts asks for a few seconds between searches: wait, with the spinner showing.
            while !Task.isCancelled, catalog.secondsUntilNextSearch > 0 {
                try? await Task.sleep(for: .seconds(min(catalog.secondsUntilNextSearch + 0.05, 1)))
            }
            guard !Task.isCancelled, submitted == query else { return }
            do {
                let found = try await catalog.fetchProducts(submitted, market: submittedMarket, page: nextPage)
                guard !Task.isCancelled, submitted == query, submittedMarket == market else { return }
                if loadMore {
                    let existing = Set(products.map(\.id))
                    products += found.foods.filter { !existing.contains($0.id) }
                } else { products = found.foods }
                productPage = nextPage
                hasMoreProducts = found.hasMore
                productNotice = found.foods.isEmpty ? (found.hasMore ? "No usable nutrition on this page. Load more products or narrow your search." : "No usable products on this page. Check the barcode or try another name.") : nil
            } catch {
                guard !Task.isCancelled, submitted == query, submittedMarket == market else { return }
                productNotice = (error as? LocalizedError)?.errorDescription ?? "Product search is unavailable. Offline foods and saved products still work."
            }
        }
    }

}

// MARK: - Serving detail (fine-tune grams before logging)

struct ServingDetailView: View {
    let food: NutritionFood
    let actionTitle: String?
    /// When set, the meal can be changed here (spring dropdown) and is written back.
    let slotSelection: Binding<MealSlot>?
    /// The food (with the package size and pieces set here, going to stock), the amount,
    /// the person's own calories when they typed them (logging only) and the use-by day
    /// (going to stock only).
    let onAdd: (NutritionFood, Double, Int?, Date?) -> Void

    @State private var grams: Double
    @State private var slot: MealSlot
    @State private var didAdd = false
    /// The person's own calories for this portion, replacing the estimate.
    @State private var kcalOverride: Int?
    @State private var showEntry = false
    @State private var typingField = PortionField.amount
    /// The amount as typed in the portion box; read when typing stops or the box loses focus.
    @State private var amountText = ""
    @FocusState private var amountFocused: Bool
    /// Going to stock: how many pieces the package holds, and what a piece is called.
    @State private var piecesInPackage: Double?
    @State private var pieceWord: String
    /// Going to stock: an optional use-by day, off until the switch is turned on.
    @State private var hasUseBy = false
    @State private var useBy = Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date()
    @State private var stock = StockStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// At accessibility sizes the macro chips stack: side by side they pushed the whole
    /// screen wider than the phone and clipped both edges.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The portion's calories, the screen's one big number (Large Title × 1.35, scaled with the text).
    @ScaledMetric(relativeTo: .largeTitle) private var heroSize: CGFloat = 46

    /// Own calories belong to a logged portion; food going to My Stock keeps its record's values.
    private var canTypeKcal: Bool { actionTitle == nil }
    /// This screen adds a package to My Stock rather than logging a portion.
    private let isStocking: Bool

    init(food: NutritionFood, slot: MealSlot, actionTitle: String? = nil, stocking: Bool? = nil,
         slotSelection: Binding<MealSlot>? = nil, onAdd: @escaping (NutritionFood, Double, Int?, Date?) -> Void) {
        self.food = food
        self.onAdd = onAdd
        self.actionTitle = actionTitle
        self.slotSelection = slotSelection
        let stocking = stocking ?? (actionTitle != nil)
        isStocking = stocking
        // Going to stock, the whole package (from the barcode) is the starting amount.
        let start = stocking ? (food.packageAmount ?? food.defaultAmount) : food.defaultAmount
        _grams = State(initialValue: min(max(food.basis == .serving ? start : start.rounded(), food.minimumAmount), food.maximumAmount))
        _slot = State(initialValue: slotSelection?.wrappedValue ?? slot)
        _piecesInPackage = State(initialValue: food.piecesPerPackage.map { $0.rounded() }.flatMap { $0 >= 1 ? $0 : nil })
        _pieceWord = State(initialValue: food.pieceName ?? "piece")
    }

    /// What one piece weighs: the food's own (from its label or as stocked), else the stock
    /// item this portion comes out of. Nil when the food isn't counted in pieces.
    private var piece: (amount: Double, name: String)? {
        if let amount = food.pieceAmount, amount > 0 { return (amount, food.pieceName ?? "piece") }
        if let item = stock.preview(for: food, amount: grams).first?.item, item.food.basis == food.basis,
           let amount = item.food.pieceAmount, amount > 0 {
            return (amount, item.food.pieceName ?? "piece")
        }
        return nil
    }

    /// The food as it goes to stock: with the package size and pieces set here.
    private var stockedFood: NutritionFood {
        food.withPieces(piecesInPackage, name: pieceWord, package: grams)
    }

    // Portion stepper: whole steps of 0.25 serving or 1 g / ml, same as before.
    private var amountStep: Double { food.basis == .serving ? 0.25 : 1 }
    private var amountStepRange: ClosedRange<Int> {
        Int((food.minimumAmount / amountStep).rounded())...Int((food.maximumAmount / amountStep).rounded())
    }
    private var amountSteps: Binding<Int> {
        Binding(
            get: { Int((grams / amountStep).rounded()) },
            set: { setAmount(Double($0) * amountStep) }
        )
    }
    /// The ruler, the stepper, the presets and typing all land here; the person's own
    /// calories (if any) follow the amount.
    private var gramsBinding: Binding<Double> {
        Binding(get: { grams }, set: { setAmount($0) })
    }
    /// Reads the typed amount; anything unreadable goes back to the current amount.
    private func commitTypedAmount() {
        if let amount = PortionInput.amount(amountText, for: food) { setAmount(amount) }
        amountText = amountNumber(grams)
    }

    private func setAmount(_ amount: Double) {
        kcalOverride = PortionInput.rescaled(kcalOverride, from: grams, to: amount)
        grams = amount
    }
    private var portion: NutritionFood.Portion { PortionInput.portion(of: food, amount: grams, kcal: kcalOverride) }
    private var estimatedKcal: Int { Int(food.portion(grams).kcal.rounded()) }
    private var amountLabel: String {
        let unit = food.basis == .grams ? "grams" : "millilitres"
        if isStocking { return food.basis == .serving ? "Servings in the package" : String(localized: "Total in the package, in \(unit)", bundle: .app) }
        return food.basis == .serving ? "Number of servings" : String(localized: "Amount in \(unit)", bundle: .app)
    }
    /// Minus and plus move by 10 g or ml (a quarter serving); exact amounts are typed.
    private var amountButtonSteps: Int { food.basis == .serving ? 1 : 10 }

    /// The number alone ("150", "1.5"); the unit is written once, beside the field.
    private func amountNumber(_ amount: Double) -> String {
        amount.formatted(.number.precision(.fractionLength(food.basis == .serving ? 0...2 : 0...1)).grouping(.never))
    }

    private func amountStepButton(_ symbol: String, label: String, id: String, enabled: Bool,
                                  action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.headline.weight(.semibold))
                .foregroundStyle(Color.labelPrimary.opacity(enabled ? 1 : 0.35))
                .frame(width: 52, height: 52)
                .background(Color.surfaceSecondary, in: Circle())
                .overlay(Circle().strokeBorder(Color.hairline, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(ScalePressStyle())
        .buttonRepeatBehavior(.enabled)
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    private func formatAmount(_ amount: Double) -> String {
        let number = amount.formatted(.number.precision(.fractionLength(food.basis == .serving ? 0...2 : 0...1)).grouping(.never))
        // Servings say "1×" so the number fits beside the stepper ("1 serving" didn't).
        return food.basis == .serving ? "\(number)×" : "\(number) \(food.basis.rawValue)"
    }
    private var kcal: Int { Int(portion.kcal.rounded()) }

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.xl) {
                // Adding to My Stock asks how much you HAVE, not what you ate (UX review N04):
                // no calorie hero, the amount comes first and nutrition is a quiet line below it.
                if isStocking {
                    Text("How much do you have?")
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .foregroundStyle(Color.labelPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, Spacing.md)
                        .accessibilityAddTraits(.isHeader)
                } else {
                // Calorie hero for this serving; tap the number to type your own.
                VStack(spacing: Spacing.xs) {
                    Button { if canTypeKcal { typingField = .kcal; showEntry = true } } label: {
                        // A real font size (not a scale effect), so large text gets room instead of overlapping.
                        Text(verbatim: kcal.formatted())
                            .font(.system(size: heroSize, weight: .bold, design: .rounded))
                            .lineLimit(1).minimumScaleFactor(0.5)
                            .foregroundStyle(kcalOverride == nil ? Color.labelPrimary : Color.brandPrimary).monospacedDigit()
                            .contentTransition(.numericText())
                            .frame(minWidth: 88, minHeight: 56)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!canTypeKcal)
                    .accessibilityLabel("Calories")
                    .accessibilityValue(kcalOverride == nil ? String(localized: "\((kcal).formatted()) kcal, estimated", bundle: .app) : String(localized: "\((kcal).formatted()) kcal, your value", bundle: .app))
                    .accessibilityHint(canTypeKcal ? "Type your own calories" : "")
                    .accessibilityIdentifier("logFood.kcal")
                    Text(String(localized: "kcal · \(amountNumber(grams)) \(food.basis.rawValue)", bundle: .app)).font(.subheadline).foregroundStyle(Color.labelSecondary)
                    if kcalOverride != nil {
                        HStack(spacing: Spacing.sm) {
                            Label(String(localized: "Your value · estimate \((estimatedKcal).formatted()) kcal", bundle: .app), systemImage: "pencil")
                                .font(.footnote.weight(.semibold)).foregroundStyle(Color.brandPrimary)
                            Button("Use estimate") { kcalOverride = nil }
                                .font(.footnote.weight(.semibold))
                                .accessibilityIdentifier("logFood.kcal.reset")
                        }
                        .accessibilityElement(children: .contain)
                    } else if canTypeKcal {
                        Button { typingField = .kcal; showEntry = true } label: {
                            Label("Know the calories? Type your own", systemImage: "pencil")
                                .font(.footnote.weight(.semibold)).foregroundStyle(Color.labelSecondary)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("logFood.kcal.type")
                    }
                    Text(food.brand ?? "Match the food's preparation to your portion")
                        .font(.subheadline).foregroundStyle(Color.labelSecondary)
                        .multilineTextAlignment(.center)

                }
                .padding(.top, Spacing.md)
                .animation(reduceMotion ? nil : .snappyValue, value: grams)
                .animation(reduceMotion ? nil : .snappyValue, value: kcalOverride)

                // Macro chips (scaled to your own calories when you typed them)
                let chips = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: Spacing.sm))
                    : AnyLayout(HStackLayout(spacing: Spacing.sm))
                chips {
                    macroChip("Protein", portion.protein, .proteinAccent)
                    macroChip("Carbs", portion.carbs, .carbsAccent)
                    macroChip("Fat", portion.fat, .fatAccent)
                }
                }

                if slotSelection != nil { mealPicker }
                // Counted food first: "2 slices" is how people think of it.
                if !isStocking, let piece { piecesRow(piece) }
                if !isStocking {
                    // Which item in My Stock this comes out of (logging takes it out).
                    StockSummaryLine(summary: stock.summary(for: food, amount: grams))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Spacing.xs)
                }

                // Serving stepper
                VStack(spacing: Spacing.md) {
                    VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                        Text(isStocking ? "In the package" : "Portion").font(.headline)
                        Text(amountLabel)
                            .font(.caption).foregroundStyle(Color.labelSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // One amount, typed or stepped, with its unit said once (owner, 28 Nov
                    // 2026: "why there are 2 g"): minus, the number, the unit, plus.
                    HStack(spacing: Spacing.sm) {
                        amountStepButton("minus", label: "Less", id: "logFood.amount.less",
                                         enabled: amountSteps.wrappedValue > amountStepRange.lowerBound) {
                            amountSteps.wrappedValue = max(amountStepRange.lowerBound, amountSteps.wrappedValue - amountButtonSteps)
                        }
                        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                            TextField(amountNumber(grams), text: $amountText)
                                .keyboardType(.decimalPad)
                                .focused($amountFocused)
                                .font(.system(.title2, design: .rounded).weight(.bold))
                                .monospacedDigit()
                                .multilineTextAlignment(.trailing)
                                .fixedSize(horizontal: true, vertical: false)
                                .frame(minWidth: 44)
                                .accessibilityLabel(amountLabel)
                                .accessibilityIdentifier("logFood.amount.field")
                                .onSubmit { commitTypedAmount() }
                                .onChange(of: amountFocused) { _, focused in if !focused { commitTypedAmount() } }
                            Text(food.basis == .serving ? (grams == 1 ? "serving" : "servings") : food.basis.rawValue)
                                .font(.headline).foregroundStyle(Color.labelSecondary)
                                .accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Color.surfaceSecondary, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)
                            .strokeBorder(amountFocused ? Color.progress : Color.hairline, lineWidth: amountFocused ? 2 : 1))
                        .contentShape(Rectangle())
                        .onTapGesture { amountFocused = true }
                        amountStepButton("plus", label: AppLocalization.translate("More", context: "amount"), id: "logFood.amount.more",
                                         enabled: amountSteps.wrappedValue < amountStepRange.upperBound) {
                            amountSteps.wrappedValue = min(amountStepRange.upperBound, amountSteps.wrappedValue + amountButtonSteps)
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("logFood.amount")
                    .onAppear { amountText = amountNumber(grams) }
                    .onChange(of: grams) { _, new in if !amountFocused { amountText = amountNumber(new) } }
                    .toolbar {
                        ToolbarItemGroup(placement: .keyboard) {
                            Spacer()
                            Button("Done") { amountFocused = false }
                        }
                    }
                    if !labelPresets.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: Spacing.sm) {
                                ForEach(labelPresets, id: \.id) { preset in
                                    Button(preset.title) { setAmount(preset.amount) }
                                        .font(.caption).fontWeight(.semibold)
                                        .foregroundStyle(Color.labelPrimary)
                                        .lineLimit(1)
                                        .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm)
                                        .background(Color.progress.opacity(0.14), in: Capsule())
                                        .frame(minHeight: 44)
                                        .contentShape(Rectangle())
                                        .accessibilityIdentifier("logFood.preset." + preset.id)
                                }
                            }
                        }
                    }
                    // Wraps at large text sizes instead of widening the screen.
                    FlowLayout(spacing: Spacing.sm) {
                        ForEach(food.basis == .serving ? [1, 2, 3, 4] : [50, 100, 150, 200], id: \.self) { preset in
                            Button(food.basis == .serving ? "\(preset)×" : "\(preset) \(food.basis.rawValue)") { setAmount(Double(preset)) }
                                .accessibilityLabel(Self.amountSpoken(Double(preset), basis: food.basis))
                                .font(.caption).fontWeight(.semibold)
                                .foregroundStyle(Color.labelPrimary)
                                .lineLimit(1)
                                .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm)
                                .background(Color.surfaceSecondary, in: Capsule())
                                .overlay(Capsule().strokeBorder(Color.hairline, lineWidth: 1))
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(Spacing.lg)
                .premiumCard()

                if isStocking, food.basis != .serving { packagePieces }
                if isStocking {
                    useByCard
                    // Adding to stock logs nothing: say so, and keep nutrition folded away below.
                    Label("Adds nothing to your food log.", systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(Color.labelSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: Spacing.md) {
                            Text(String(localized: "All of it: \(kcal.formatted()) kcal", bundle: .app))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.labelPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if food.packageAmount != nil || food.servingLabel != nil || food.servingAmount != nil {
                                packageFactsContent
                                Divider()
                            }
                            sourceDetails
                        }
                        .padding(.top, Spacing.sm)
                    } label: {
                        Text("Nutrition").font(.headline).foregroundStyle(Color.labelPrimary)
                            .accessibilityIdentifier("logFood.nutrition")
                    }
                    .tint(Color.labelPrimary)
                    .padding(Spacing.lg)
                    .premiumCard()
                } else {
                    if food.packageAmount != nil || food.servingLabel != nil || food.servingAmount != nil {
                        packageFacts
                    }
                    // A card like every other section on this screen, not loose text on the canvas.
                    sourceDetails
                        .padding(Spacing.lg)
                        .premiumCard()
                }
            }
            .padding(Spacing.lg)
        }
        .background(Color.surfaceGrouped.ignoresSafeArea())
        .onChange(of: slot) { _, s in slotSelection?.wrappedValue = s }
        // One dialog for both numbers (two alerts on one view show only one).
        .numberEntry(isPresented: $showEntry,
                     title: typingField == .kcal ? "Your calories" : typingField == .count ? (isStocking ? "Pieces in the package" : "How many") : "Amount",
                     current: typingField == .kcal ? "\(kcal)" : typingField == .count ? countText : formatAmount(grams),
                     message: typingField == .kcal
                        ? VoiceCommandSheet.kcalHint(estimate: estimatedKcal, amount: formatAmount(grams))
                        : typingField == .count
                            ? (isStocking ? "How many slices, pieces or cans the whole package holds. Logging by pieces then divides its grams and calories." : "The grams and calories follow the number of pieces.")
                            : VoiceCommandSheet.amountHint(food),
                     keyboard: typingField == .kcal ? .numberPad : .decimalPad,
                     identifier: typingField == .kcal ? "logFood.kcal.entry" : "logFood.amount.entry",
                     resetTitle: typingField == .kcal && kcalOverride != nil ? "Use the estimate" : nil,
                     onReset: { kcalOverride = nil }) { text in
            switch typingField {
            case .amount: if let amount = PortionInput.amount(text, for: food) { setAmount(amount) }
            case .kcal: if let typed = PortionInput.kcal(text) { kcalOverride = typed }
            case .count:
                if let value = TypedNumber.parse(text), value.isFinite, value > 0 {
                    if isStocking { piecesInPackage = min(value.rounded(), 500) }
                    else if let piece { setAmount(min(max(value * piece.amount, food.minimumAmount), food.maximumAmount)) }
                }
            }
        }
        .navigationTitle(food.name)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            LoadingSuccessButton(
                title: actionTitle ?? String(localized: "Add to \(slot.title.localizedForApp)", bundle: .app),
                doneTitle: "Added",
                systemImage: "plus"
            ) {
                guard !didAdd else { return false }
                didAdd = true
                return true
            } onFinished: {
                // Close after the success moment.
                onAdd(isStocking ? stockedFood : food, grams, canTypeKcal ? kcalOverride : nil, isStocking && hasUseBy ? useBy : nil)
            }
            .disabled(didAdd)
            .accessibilityIdentifier("logFood.addServing")
            .padding(.horizontal, Spacing.lg).padding(.bottom, Spacing.sm)
            .pinnedActionBackdrop()
        }
    }

    /// Where the nutrition comes from, with the values per 100 g / ml and the recipe's lines.
    private var sourceDetails: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(food.sourceName).font(.headline)
            if food.source == .openFoodFacts, let date = food.sourceDate {
                Text(String(localized: "Retrieved \(date)", bundle: .app)).font(.caption).foregroundStyle(Color.labelSecondary)
            }
            Text(String(localized: "\(food.referenceLabel): \(Self.oneDecimal(food.kcal)) kcal · Protein \(Self.oneDecimal(food.protein)) g · Carbs \(Self.oneDecimal(food.carbs)) g · Fat \(Self.oneDecimal(food.fat)) g", bundle: .app))
                .font(.footnote)
            if let url = food.sourceURL {
                // Reads as a link (an outward arrow), not as one more line of body text.
                Link(destination: url) {
                    Label(food.source == .cookbook ? "Open the recipe on Wikibooks (CC BY-SA 4.0)" : "View original nutrition record",
                          systemImage: "arrow.up.right.square")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.labelPrimary)
                        .frame(minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
            }
            if let recipe = food.recipeDetails {
                Text(String(localized: "Final weighed yield: \(recipe.cookedYieldG.formatted(.number.grouping(.never))) g", bundle: .app)).font(.footnote)
                ForEach(recipe.ingredients) { ingredient in
                    Text("\(ingredient.food.name) · \(Self.oneDecimal(ingredient.amount)) \(ingredient.food.basis.rawValue)" as String)
                        .font(.footnote)
                }
            }
            Text(food.sourceExplanation)
                .font(.footnote).foregroundStyle(Color.labelSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("logFood.source")
    }

    /// Going to stock: an optional use-by day, so At home can say what to use soon.
    private var useByCard: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Toggle(isOn: $hasUseBy) {
                VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                    Text("Use-by date").font(.headline)
                    Text("Optional. Food near its date shows under Use soon.")
                        .font(.caption).foregroundStyle(Color.labelSecondary)
                }
            }
            .toggleStyle(.spring)
            .accessibilityIdentifier("logFood.useBy.toggle")
            if hasUseBy {
                DatePicker("Date", selection: $useBy, in: Calendar.current.startOfDay(for: Date())..., displayedComponents: .date)
                    .accessibilityIdentifier("logFood.useBy.date")
            }
        }
        .padding(Spacing.lg)
        .premiumCard()
        .animation(reduceMotion ? nil : .snappyValue, value: hasUseBy)
    }

    /// The spoken name of a preset amount: "1 serving", "3 servings", "150 g".
    static func amountSpoken(_ amount: Double, basis: NutritionFood.Basis) -> String {
        switch basis {
        case .serving:
            return amount == 1 ? "1 serving".localizedForApp
                : String(localized: "\(amount.formatted()) servings", bundle: .app)
        case .grams, .millilitres: return "\(amount.formatted()) \(basis.rawValue)"
        }
    }

    /// "22.7", never "22.727273".
    static func oneDecimal(_ value: Double) -> String {
        NumberText.amount(value)
    }

    private struct Preset { let id: String; let title: String; let amount: Double }

    /// The whole package and the label's serving, as chips (from the barcode data).
    private var labelPresets: [Preset] {
        var out: [Preset] = []
        let unit = food.basis.rawValue
        if let package = food.packageAmount, package >= food.minimumAmount, package <= food.maximumAmount {
            out.append(Preset(id: "package", title: String(localized: "Whole package · \(Self.oneDecimal(package)) \(unit)", bundle: .app), amount: package.rounded()))
        }
        if let serving = food.servingAmount, serving >= food.minimumAmount, serving <= food.maximumAmount {
            out.append(Preset(id: "serving", title: String(localized: "One serving · \(Self.oneDecimal(serving)) \(unit)", bundle: .app), amount: serving.rounded()))
        }
        // Household portions from the food's table ("1 slice · 21 g", "1 piece, large pizza · 86 g").
        if !isStocking, food.basis == .grams {
            for (index, portion) in FoodPortions.portions(for: food.id).enumerated()
            where portion.grams >= food.minimumAmount && portion.grams <= food.maximumAmount {
                out.append(Preset(id: "portion\(index)", title: "\(portion.name) · \(Self.oneDecimal(portion.grams)) g", amount: portion.grams))
            }
        }
        return out
    }

    private var countText: String {
        if isStocking { return piecesInPackage.map { Self.oneDecimal($0) } ?? "" }
        guard let piece else { return "" }
        return Self.oneDecimal(grams / piece.amount)
    }

    /// What the package says, from Open Food Facts: its size, the label's serving and its pieces.
    private var packageFacts: some View {
        packageFactsContent
            .padding(Spacing.lg)
            .premiumCard()
    }

    /// The package facts without their card (inside the Nutrition disclosure, which is the card).
    private var packageFactsContent: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Label("On the package", systemImage: "shippingbox")
                .font(.headline)
            if let package = food.packageAmount {
                Text(String(localized: "Package: \(Self.oneDecimal(package)) \(food.basis.rawValue)", bundle: .app)).font(.footnote)
            }
            if let serving = food.servingAmount {
                Text(String(localized: "Serving: \(food.servingLabel ?? "\(Self.oneDecimal(serving)) \(food.basis.rawValue)") · \(Self.oneDecimal(food.portion(serving).kcal)) kcal", bundle: .app))
                    .font(.footnote)
            } else if let label = food.servingLabel {
                Text(String(localized: "Serving: \(label)", bundle: .app)).font(.footnote)
            }
            if let pieces = food.piecesPerPackage, let name = food.pieceName {
                Text(String(localized: "About \(PieceWords.count(pieces.rounded(), name)) in a package", bundle: .app)).font(.footnote)
            }
            if food.source == .openFoodFacts {
                Text("Filled in from the barcode (Open Food Facts). Check it against your package.")
                    .font(.caption).foregroundStyle(Color.labelSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("logFood.packageFacts")
    }

    /// Going to stock: how many slices, pieces or cans the package holds.
    private var packagePieces: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(spacing: Spacing.md) {
                VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                    Text("Pieces in package").font(.headline)
                    Text(piecesInPackage.map { String(localized: "One \(pieceWord) is about \(Self.oneDecimal(grams / $0)) \(food.basis.rawValue)", bundle: .app) }
                         ?? "Optional: slices, pieces, cans …")
                        .font(.caption).foregroundStyle(Color.labelSecondary)
                }
                Spacer(minLength: Spacing.sm)
                SpringStepper(
                    value: Binding(get: { Int(piecesInPackage ?? 0) }, set: { piecesInPackage = $0 > 0 ? Double($0) : nil }),
                    in: 0...500,
                    format: { $0 == 0 ? "None" : "\($0)" },
                    label: "Pieces in package",
                    decrementLabel: "Fewer pieces",
                    incrementLabel: "More pieces",
                    font: .system(.headline, design: .rounded).weight(.bold),
                    onTapNumber: { typingField = .count; showEntry = true }
                )
                .accessibilityIdentifier("logFood.piecesInPackage")
            }
            if piecesInPackage != nil {
                FlapSelect(title: "A piece is a", selection: $pieceWord,
                           options: Self.pieceWords(including: pieceWord), label: { $0 },
                           accessibilityIdentifier: "logFood.pieceWord")
            }
        }
        .padding(Spacing.lg)
        .premiumCard()
    }

    static func pieceWords(including word: String) -> [String] {
        let words = ["piece", "slice", "can", "bottle", "bar", "cookie", "biscuit", "egg", "samosa", "sausage", "patty",
                     "roll", "bun", "wrap", "tortilla", "pot", "pouch", "sachet", "stick", "square", "portion"]
        return words.contains(word) ? words : [word] + words
    }

    /// Logging: the portion by pieces ("2 slices · 42 g"), when the food is counted.
    private func piecesRow(_ piece: (amount: Double, name: String)) -> some View {
        let count = grams / piece.amount
        return HStack(spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                Text(PieceWords.plural(piece.name).capitalized).font(.headline)
                Text(String(localized: "\(PieceWords.count((count * 2).rounded() / 2, piece.name)) · one is \(Self.oneDecimal(piece.amount)) \(food.basis.rawValue)", bundle: .app))
                    .font(.caption).foregroundStyle(Color.labelSecondary)
                    .accessibilityIdentifier("logFood.piecesText")
            }
            Spacer(minLength: Spacing.sm)
            SpringStepper(
                value: Binding(get: { Int((count * 2).rounded()) }, set: { halves in
                    setAmount(min(max(Double(max(halves, 1)) / 2 * piece.amount, food.minimumAmount), food.maximumAmount))
                }),
                in: 1...200,
                format: { (Double($0) / 2).formatted(.number.precision(.fractionLength(0...1))) + " ×" },
                label: String(localized: "Number of \(PieceWords.plural(piece.name))", bundle: .app),
                decrementLabel: "Half fewer",
                incrementLabel: "Half more",
                font: .system(.headline, design: .rounded).weight(.bold),
                onTapNumber: { typingField = .count; showEntry = true }
            )
            .accessibilityIdentifier("logFood.pieces")
        }
        .padding(Spacing.lg)
        .premiumCard()
    }

    /// Which meal this serving goes to: the flap board, opening in place under its plate.
    private var mealPicker: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                Text("Meal").font(.headline)
                Text("Choose where this serving is logged")
                    .font(.caption).foregroundStyle(Color.labelSecondary)
            }
            FlapSelect(title: "Meal", selection: $slot, options: MealSlot.allCases,
                       label: \.title, showsTitle: false,
                       accessibilityIdentifier: "logFood.mealSlot")
        }
        .padding(Spacing.lg)
        .premiumCard()
        .zIndex(1)
    }

    private func macroChip(_ label: String, _ grams: Double, _ color: Color) -> some View {
        VStack(spacing: Spacing.xs / 2) {
            Text(String(localized: "\(grams.formatted(.number.precision(.fractionLength(0...1)))) g", bundle: .app))
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundStyle(color).monospacedDigit()
            Text(label).font(.caption2).foregroundStyle(Color.labelPrimary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.md)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
