import SwiftUI

// MARK: - Cook with what I have
//
// Recipes the food in My Stock can make, with no AI: ready ones first, then the
// ones missing one or two things (which go to the cart in one tap). Searching
// looks through the whole cookbook. Recipes come from the Wikibooks Cookbook
// (CC BY-SA 4.0); the credit stays under every recipe.

struct CookWithWhatIHaveView: View {
    @State private var stock = StockStore.shared
    @State private var all: [CookbookRecipe] = []
    @State private var suggestions: [CookbookSuggestion] = []
    @State private var loading = true
    @State private var course: CookbookRecipe.Course?
    @State private var query = ""

    private var prefs: Set<DietaryPreference> { Set<DietaryPreference>.load() }
    private var stockNames: [String] { stock.items.map(\.food.name) }

    private var shown: [CookbookSuggestion] {
        suggestions.filter { course == nil || $0.recipe.course == course }
    }

    private var searchResults: [CookbookRecipe] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return all.filter { $0.title.localizedStandardContains(q) && (course == nil || $0.course == course) }
            .prefix(80).map { $0 }
    }

    var body: some View {
        List {
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Spacing.sm) {
                        CourseChip(title: "All", selected: course == nil) { course = nil }
                        ForEach(CookbookRecipe.Course.allCases.filter { $0 != .sauce || !query.isEmpty }, id: \.self) { c in
                            CourseChip(title: c.title, selected: course == c) { course = course == c ? nil : c }
                        }
                    }
                    .padding(.vertical, Spacing.xs)
                }
                // Chips scroll to the screen's edge instead of being cut at the row's inset.
                .scrollClipDisabled()
                .listRowInsets(EdgeInsets(top: Spacing.xs, leading: Spacing.lg, bottom: Spacing.xs, trailing: Spacing.lg))
                .listRowBackground(Color.clear)
            }

            if loading {
                ProgressView("Finding recipes…")
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(Color.labelSecondary)
                    .listRowBackground(Color.clear)
            } else if !query.isEmpty && searchResults.isEmpty {
                // The system's own "no results" state, as in My Stock's search.
                ContentUnavailableView.search(text: query)
                    .listRowBackground(Color.clear)
            } else if !query.isEmpty {
                Section("From the cookbook") {
                    ForEach(searchResults) { recipe in
                        let missing = KitchenMatcher(names: stockNames).missing(in: recipe)
                        row(recipe, have: recipe.keyIngredients.count - missing.count, missing: missing)
                    }
                }
            } else if stock.items.isEmpty {
                ContentUnavailableView("Nothing At home yet", systemImage: "house",
                                       description: Text(String(localized: "Add what's in your kitchen At home, and recipes that use it show up here. You can also search all \(all.count) recipes.", bundle: .app)))
                    .listRowBackground(Color.clear)
            } else if shown.isEmpty {
                ContentUnavailableView("Nothing close yet", systemImage: "frying.pan",
                                       description: Text(String(localized: "No recipe can be made with what's At home or with one or two more things. Search to browse all \(all.count) recipes.", bundle: .app)))
                    .listRowBackground(Color.clear)
            } else {
                let ready = shown.filter { $0.missing.isEmpty }
                let nearly = shown.filter { !$0.missing.isEmpty }
                if !ready.isEmpty {
                    Section {
                        ForEach(ready.prefix(60)) { s in row(s.recipe, have: s.have, missing: s.missing) }
                    } header: { Text("Ready to cook") } footer: { Text(CookbookSuggester.basicsNote) }
                }
                if !nearly.isEmpty {
                    Section("One or two things short") {
                        ForEach(nearly.prefix(60)) { s in row(s.recipe, have: s.have, missing: s.missing) }
                    }
                }
            }

            Section {
                CookbookCredit(recipe: nil)
            }
            .listRowBackground(Color.clear)
        }
        // On the list itself: put after `.searchable`, the identifier didn't reach it and
        // UI tests waiting for the page never found it.
        .accessibilityIdentifier("cookbook.list")
        .scrollContentBackground(.hidden)
        .background { GrainyGradient().ignoresSafeArea() }
        .navigationTitle("Cook with what I have")
        .translatesRecipeTexts(suggestions.prefix(60).map(\.recipe.title))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: all.isEmpty ? "Search recipes" : "Search \(all.count) recipes")
        .task(id: stock.items.map(\.id)) { await refresh() }
    }

    private func refresh() async {
        let names = stockNames
        let prefs = prefs
        let (recipes, found) = await Task.detached(priority: .userInitiated) {
            let recipes = CookbookLibrary.recipes
            return (recipes, CookbookSuggester.suggestions(stock: names, recipes: recipes, prefs: prefs))
        }.value
        all = recipes.filter { $0.fits(prefs) }
        suggestions = found
        loading = false
    }

    private func row(_ recipe: CookbookRecipe, have: Int, missing: [CookbookRecipe.Line]) -> some View {
        NavigationLink {
            CookbookRecipeView(recipe: recipe)
        } label: {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(verbatim: RecipeTranslations.shared.text(recipe.title)).font(.subheadline.weight(.semibold)).foregroundStyle(Color.labelPrimary)
                Text(details(recipe, have: have)).font(.footnote).foregroundStyle(Color.labelSecondary)
                if !missing.isEmpty {
                    // One translatable sentence, with an icon so it isn't carried by weight alone.
                    // An inline icon, not a Label: in a list a Label gets the wide icon column
                    // and the row's separator jumps in to its text.
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                        Image(systemName: "cart.badge.plus").accessibilityHidden(true)
                        Text(String(localized: "Missing: \(missing.map { $0.terms.first ?? $0.text }.joined(separator: ", "))", bundle: .app))
                    }
                    .font(.footnote.weight(.medium)).foregroundStyle(Color.labelPrimary)
                }
            }
            .padding(.vertical, Spacing.xs)
        }
        .accessibilityIdentifier("cookbook.recipe.\(recipe.id)")
    }

    private func details(_ recipe: CookbookRecipe, have: Int) -> String {
        var parts = [String(localized: "\(have) of \(recipe.keyIngredients.count) in stock", bundle: .app)]
        if let m = recipe.minutes { parts.append(String(localized: "\(m) min", bundle: .app)) }
        parts.append(String(localized: "\((Int(recipe.perServing.kcal)).formatted()) kcal a serving", bundle: .app))
        return parts.joined(separator: " · ")
    }
}

extension CookbookRecipe {
    /// "Main course · 30 min · 420 kcal a serving" under a recipe's name in a list.
    @MainActor
    static func listDetails(_ recipe: CookbookRecipe) -> String {
        [recipe.course.title.localizedForApp, recipe.minutes.map { String(localized: "\($0) min", bundle: .app) },
         String(localized: "\((Int(recipe.perServing.kcal)).formatted()) kcal a serving", bundle: .app)]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

// MARK: - One recipe

struct CookbookRecipeView: View {
    let recipe: CookbookRecipe
    /// The meal "I cooked this" logs to first (the one chosen where the recipe was opened).
    var slot: MealSlot? = nil
    @State private var stock = StockStore.shared
    @State private var showCooked = false
    @State private var addedToCart = false
    @State private var noShopMatch: [String] = []
    @State private var addedTrigger = false
    /// The icon and step-number column; follows the text size.
    @ScaledMetric(relativeTo: .subheadline) private var iconColumn: CGFloat = 22
    /// The recipe in the app's language, translated on this iPhone (`RecipeTranslation.swift`).
    @State private var translations = RecipeTranslations.shared

    private var kitchen: KitchenMatcher { KitchenMatcher(names: stock.items.map(\.food.name)) }

    var body: some View {
        let missing = kitchen.missing(in: recipe)
        List {
            Section {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text(verbatim: translations.text(recipe.title)).font(.title2.weight(.bold))
                    Text(subtitle).font(.subheadline).foregroundStyle(Color.labelSecondary)
                    HStack(spacing: Spacing.sm) {
                        tile(Int(recipe.perServing.kcal).formatted(), "kcal")
                        tile("\(Int(recipe.perServing.protein.rounded())) g", "protein")
                        tile("\(Int(recipe.perServing.carbs.rounded())) g", "carbs")
                        tile("\(Int(recipe.perServing.fat.rounded())) g", "fat")
                    }
                    Text("A serving, estimated from USDA values for the ingredients.")
                        .font(.footnote).foregroundStyle(Color.labelSecondary)
                }
                .padding(.vertical, Spacing.xs)
            }

            Section {
                ForEach(Array(recipe.ingredients.enumerated()), id: \.offset) { i, line in
                    let state = IngredientState(line, kitchen: kitchen)
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                        Image(systemName: state.symbol)
                            .foregroundStyle(state.color)
                            .frame(minWidth: iconColumn)
                        Text(verbatim: translations.text(line.text)).font(.subheadline)
                            .foregroundStyle(state.isAssumed ? Color.labelSecondary : Color.labelPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: Spacing.xs)
                        if let tag = state.tag {
                            Text(tag)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(state == .missing ? Color.labelPrimary : Color.labelSecondary)
                                .padding(.horizontal, Spacing.sm).padding(.vertical, 2)
                                .background(state == .missing ? Color.brandLight : Color.surfaceSecondary, in: Capsule())
                                .fixedSize()
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(state.spoken)
                    .accessibilityIdentifier("cookbook.ingredient.\(i).\(state.rawValue)")
                }
                if !missing.isEmpty {
                    Button {
                        var added = 0
                        var notInShop: [String] = []
                        for line in missing {
                            if let item = CookbookSuggester.catalogItem(for: line) {
                                // Combined with the list; tapping again adds nothing twice (N10).
                                ShoppingCartService.shared.ensure(item, reason: String(localized: "For \(translations.text(recipe.title))", bundle: .app))
                                added += 1
                            }
                            else { notInShop.append(line.text) }
                        }
                        addedToCart = added > 0
                        noShopMatch = notInShop
                        if added > 0 { addedTrigger.toggle() }
                    } label: {
                        Label(addedToCart ? "Added to your shopping list" : "Add what's missing to the shopping list", systemImage: addedToCart ? "checkmark" : "cart.badge.plus")
                    }
                    .disabled(addedToCart)
                    .sensoryFeedback(.success, trigger: addedTrigger)
                    .accessibilityIdentifier("cookbook.addMissing")
                    if !noShopMatch.isEmpty {
                        Text(String(localized: "Not in the shop's catalogue: \(noShopMatch.joined(separator: "; ")). Add it At home when you have it.", bundle: .app))
                            .font(.footnote).foregroundStyle(Color.labelSecondary)
                    }
                }
            } header: {
                Text("Ingredients")
            } footer: {
                Text(CookbookSuggester.stockSummary(recipe, missing: missing))
            }

            Section("Method") {
                ForEach(Array(recipe.steps.enumerated()), id: \.offset) { i, step in
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                        // The number column grows with the text, so the steps keep one edge.
                        Text("\(i + 1)" as String).font(.subheadline.weight(.bold)).monospacedDigit().foregroundStyle(Color.labelPrimary)
                            .frame(minWidth: iconColumn, alignment: .leading)
                            .accessibilityLabel(String(localized: "Step \(i + 1)", bundle: .app))
                        Text(verbatim: translations.text(step)).font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, Spacing.xs)
                    .accessibilityElement(children: .combine)
                }
            }

            Section {
                Button {
                    showCooked = true
                } label: {
                    Label("I cooked this", systemImage: "fork.knife")
                        .font(.headline)
                        .foregroundStyle(Color.surfaceGrouped)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Color.labelPrimary, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(ScalePressStyle())
                .listRowBackground(Color.clear)
                .accessibilityIdentifier("cookbook.cooked")
            }

            Section { CookbookCredit(recipe: recipe) }
                .listRowBackground(Color.clear)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.surfaceGrouped.ignoresSafeArea())
        .navigationTitle(translations.text(recipe.title))
        .navigationBarTitleDisplayMode(.inline)
        .translatesRecipeTexts([recipe.title] + recipe.ingredients.map(\.text) + recipe.steps)
        .sheet(isPresented: $showCooked) { CookedRecipeSheet(recipe: recipe, slot: slot ?? .suggested()) }
    }

    private var subtitle: String {
        var parts: [String] = [recipe.course.title.localizedForApp]
        let serves = recipe.servings.rounded() == recipe.servings ? "\(Int(recipe.servings))" : String(format: "%.1f", recipe.servings)
        parts.append(recipe.servingsEstimated ? String(localized: "about \(serves) servings", bundle: .app) : String(localized: "serves \(serves)", bundle: .app))
        if let m = recipe.minutes { parts.append(String(localized: "\(m) min", bundle: .app)) }
        return parts.joined(separator: " · ")
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(.headline, design: .rounded).weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.caption).foregroundStyle(Color.labelSecondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.sm)
        .padding(.horizontal, Spacing.xs)
        .background(Color.surfaceSecondary, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// How one ingredient line stands against My Stock, and how its row is marked.
enum IngredientState: String, Equatable {
    case have, missing, basic, optional

    init(_ line: CookbookRecipe.Line, kitchen: KitchenMatcher) {
        switch line.kind {
        case .basic: self = .basic
        case .optional: self = kitchen.has(line) ? .have : .optional
        case .ingredient: self = kitchen.has(line) ? .have : .missing
        }
    }

    /// Not checked against the stock: assumed (basic) or not needed (optional).
    var isAssumed: Bool { self == .basic || self == .optional }

    var symbol: String {
        switch self {
        case .have: return "checkmark.circle.fill"
        case .missing: return "cart.circle"
        case .basic: return "house.circle"
        case .optional: return "plus.circle"
        }
    }

    var color: Color {
        switch self {
        case .have: return Color.ringProtein
        case .missing: return Color.brandAmber
        case .basic, .optional: return Color.labelSecondary
        }
    }

    /// The small label at the end of the row (none when it's in stock).
    var tag: String? {
        switch self {
        case .have: return nil
        case .missing: return "Missing"
        case .basic: return "Basic"
        case .optional: return "Optional"
        }
    }

    var spoken: String {
        switch self {
        case .have: return "in stock"
        case .missing: return "missing"
        case .basic: return "kitchen basic, assumed in your kitchen"
        case .optional: return "optional"
        }
    }
}

// MARK: - I cooked this

struct CookedRecipeSheet: View {
    let recipe: CookbookRecipe
    @Environment(\.dismiss) private var dismiss
    @State private var eaten = 1.0
    @State private var slot: MealSlot

    init(recipe: CookbookRecipe, slot: MealSlot) {
        self.recipe = recipe
        _slot = State(initialValue: slot)
    }
    @State private var useStock = true
    @State private var stock = StockStore.shared

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $eaten, in: 0.5...6, step: 0.5) {
                        Text(eaten == 1 ? String(localized: "You ate 1 serving", bundle: .app) : String(localized: "You ate \(eaten.formatted(.number.grouping(.never))) servings", bundle: .app))
                    }
                    .accessibilityIdentifier("cookbook.eaten")
                    FlapSelect(title: "Meal", selection: $slot, options: MealSlot.allCases, label: \.title)
                    Text(String(localized: "\(Int((recipe.perServing.kcal * eaten).rounded())) kcal · \(Int((recipe.perServing.protein * eaten).rounded())) g protein", bundle: .app))
                        .font(.footnote).foregroundStyle(Color.labelSecondary)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                } header: { Text("Log what you ate") }

                Section {
                    Toggle("Take the ingredients from At home", isOn: $useStock)
                        .toggleStyle(.spring)
                        .accessibilityIdentifier("cookbook.useStock")
                    if useStock {
                        ForEach(Array(recipe.keyIngredients.enumerated()), id: \.offset) { _, line in
                            VStack(alignment: .leading, spacing: Spacing.xs) {
                                Text(verbatim: RecipeTranslations.shared.text(line.text)).font(.subheadline)
                                StockSummaryLine(summary: CookbookCooking.summary(for: line, store: stock))
                            }
                        }
                    }
                } footer: {
                    Text("Takes the whole recipe's amounts from the matching foods in stock. Kitchen basics are left alone. Undo puts them back.")
                }

            }
            .navigationTitle("I cooked this")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Log") { log() }.fontWeight(.semibold).accessibilityIdentifier("cookbook.log")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(Radius.sheet)
    }

    private func log() {
        let entry = FoodLogEntry(nutritionFood: recipe.servingFood, slot: slot, amount: eaten)
        FoodLogStore.shared.add(entry, takeFromStock: false)
        // Kept under the log entry, so removing it puts the ingredients back.
        if useStock { CookbookCooking.takeFromStock(recipe, entryID: entry.id) }
        dismiss()
    }
}

enum CookbookCooking {
    /// Takes each key ingredient's grams from the first matching stock items (gram or
    /// millilitre foods only; a food counted in servings is left as it is).
    @discardableResult
    static func takeFromStock(_ recipe: CookbookRecipe, entryID: String = UUID().uuidString, store: StockStore? = nil) -> [String] {
        let store = store ?? .shared
        let uses = uses(for: recipe.keyIngredients, items: store.items)
        store.takeOut(for: entryID, uses: uses)
        return uses.map(\.item.food.name)
    }

    /// The stock each line's grams come out of, soonest use-by first.
    static func uses(for lines: [CookbookRecipe.Line], items: [StockItem]) -> [StockUse] {
        var left = items
        var uses: [StockUse] = []
        for line in lines {
            guard var remaining = line.grams, remaining > 0 else { continue }
            let matching = left.filter { item in
                item.food.basis != .serving && KitchenMatcher(names: [item.food.name]).has(line)
            }.sorted { StockItem.expiryOrder($0, $1) }
            for item in matching where remaining > 0.5 {
                let take = min(remaining, item.amount)
                uses.append(StockUse(item: item, amount: take))
                if let index = left.firstIndex(where: { $0.id == item.id }) { left[index].amount -= take }
                remaining -= take
            }
            left.removeAll { $0.amount < 0.5 }
        }
        return uses
    }

    /// "From your stock: … (x g left after this)" for one recipe line, or "Not in your stock".
    @MainActor
    static func summary(for line: CookbookRecipe.Line, store: StockStore) -> StockSummary {
        let uses = uses(for: [line], items: store.items)
        guard let first = uses.first else {
            return StockSummary(name: nil, left: 0, unit: .grams, short: 0, pieceAmount: nil, pieceName: nil)
        }
        let same = store.items.filter { $0.food.basis != .serving && KitchenMatcher(names: [$0.food.name]).has(line) }
        let left = max(0, same.reduce(0) { $0 + $1.amount } - uses.reduce(0) { $0 + $1.amount })
        let short = max(0, (line.grams ?? 0) - uses.reduce(0) { $0 + $1.amount })
        return StockSummary(name: first.item.food.name, left: left, unit: first.item.food.basis, short: short,
                            pieceAmount: first.item.food.pieceAmount, pieceName: first.item.food.pieceName)
    }
}

// MARK: - Browse every recipe (from Add Food)

struct CookbookBrowserView: View {
    var slot: MealSlot? = nil
    /// Words to search for straight away ("find a recipe with chicken").
    var startQuery = ""
    @State private var all: [CookbookRecipe] = []
    @State private var course: CookbookRecipe.Course?
    /// The cuisine picked first (owner, 2 Dec 2026), then the course within it.
    @State private var cuisine: CuisineFilter = .all
    @State private var query = ""

    enum CuisineFilter: Hashable {
        case all, other, cuisine(CookbookRecipe.Cuisine)
        func admits(_ recipe: CookbookRecipe) -> Bool {
            switch self {
            case .all: return true
            case .other: return recipe.cuisine == nil
            case .cuisine(let c): return recipe.cuisine == c
            }
        }
    }

    private var inCuisine: [CookbookRecipe] { all.filter { cuisine.admits($0) } }

    private var shown: [CookbookRecipe] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return inCuisine.filter { (course == nil || $0.course == course) && (q.isEmpty || $0.title.localizedStandardContains(q)) }
    }

    /// The cuisines that have recipes for this person's diet, largest first.
    private var cuisines: [CookbookRecipe.Cuisine] {
        let counts = Dictionary(grouping: all.compactMap(\.cuisine), by: { $0 }).mapValues(\.count)
        return CookbookRecipe.Cuisine.allCases.filter { counts[$0, default: 0] > 0 }
            .sorted { counts[$0, default: 0] > counts[$1, default: 0] }
    }

    var body: some View {
        List {
            Section {
                Picker("Cuisine", selection: $cuisine) {
                    Text("All cuisines").tag(CuisineFilter.all)
                    ForEach(cuisines, id: \.self) { c in Text(c.title).tag(CuisineFilter.cuisine(c)) }
                    if all.contains(where: { $0.cuisine == nil }) { Text("Other").tag(CuisineFilter.other) }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("cookbook.cuisine")
                .onChange(of: cuisine) { _, _ in
                    // A course the new cuisine has no recipes for would show nothing.
                    if let course, !inCuisine.contains(where: { $0.course == course }) { self.course = nil }
                }
            }
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Spacing.sm) {
                        CourseChip(title: "All", selected: course == nil) { course = nil }
                        ForEach(CookbookRecipe.Course.allCases.filter { c in inCuisine.contains { $0.course == c } }, id: \.self) { c in
                            CourseChip(title: c.title, selected: course == c) { course = course == c ? nil : c }
                        }
                    }
                    .padding(.vertical, Spacing.xs)
                }
                // Chips scroll to the screen's edge instead of being cut at the row's inset.
                .scrollClipDisabled()
                .listRowInsets(EdgeInsets(top: Spacing.xs, leading: Spacing.lg, bottom: Spacing.xs, trailing: Spacing.lg))
                .listRowBackground(Color.clear)
            }
            Section {
                if all.isEmpty {
                    ProgressView("Loading recipes…").frame(maxWidth: .infinity).foregroundStyle(Color.labelSecondary)
                } else if shown.isEmpty {
                    ContentUnavailableView.search(text: query)
                        .listRowBackground(Color.clear)
                }
                ForEach(shown.prefix(200)) { recipe in
                    NavigationLink {
                        CookbookRecipeView(recipe: recipe, slot: slot)
                    } label: {
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            Text(verbatim: RecipeTranslations.shared.text(recipe.title)).font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.labelPrimary)
                            Text(CookbookRecipe.listDetails(recipe))
                                .font(.footnote).foregroundStyle(Color.labelSecondary)
                        }
                        .padding(.vertical, Spacing.xs)
                    }
                    .accessibilityIdentifier("cookbook.recipe.\(recipe.id)")
                }
            } footer: {
                if shown.count > 200 { Text(String(localized: "Showing 200 of \(shown.count). Search to find a recipe.", bundle: .app)) }
            }
            Section { CookbookCredit(recipe: nil) }
                .listRowBackground(Color.clear)
        }
        // The same canvas as the other cookbook screens.
        .scrollContentBackground(.hidden)
        .background(Color.surfaceGrouped.ignoresSafeArea())
        .navigationTitle("Recipes")
        .navigationBarTitleDisplayMode(.inline)
        // Titles in the app's language (translated on this iPhone), as the list shows them.
        .translatesRecipeTexts(shown.prefix(200).map(\.title))
        .searchable(text: $query, prompt: "Search recipes")
        .task {
            if query.isEmpty { query = startQuery }
            guard all.isEmpty else { return }
            let prefs = Set<DietaryPreference>.load()
            all = await Task.detached(priority: .userInitiated) {
                CookbookLibrary.recipes.filter { $0.fits(prefs) }.sorted { $0.title < $1.title }
            }.value
        }
    }
}

struct CourseChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            // DESIGN.md › Chips: selected uses the tint and the selection outline.
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.labelPrimary)
                .padding(.horizontal, Spacing.lg).frame(minHeight: 36)
                .background(selected ? Color.brandLight : Color.surface, in: Capsule())
                .overlay { Capsule().strokeBorder(Color.hairline, lineWidth: selected ? 0 : 1) }
                .selectionOutline(selected, cornerRadius: .infinity, showsResting: false)
                // The chip stays 36 pt tall; the tap area is 44.
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Credit (must stay: CC BY-SA 4.0)

struct CookbookCredit: View {
    let recipe: CookbookRecipe?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            if let recipe, let page = recipe.pageURL {
                Text(String(localized: "Recipe: “\(recipe.title.localizedForApp)” from the Wikibooks Cookbook, by its contributors.", bundle: .app))
                Link(destination: page) { Text("Open the original page").underline() }
            } else {
                Text("Recipes from the Wikibooks Cookbook, by its contributors.")
                Link(destination: URL(string: "https://en.wikibooks.org/wiki/Cookbook:Recipes")!) { Text("Wikibooks Cookbook").underline() }
            }
            Text("Adapted by Nourlo: amounts read into grams and nutrition estimated from USDA data.")
            // Links are underlined in ink: grey like the text around them, they didn't read as links.
            Link(destination: CookbookLibrary.licenseURL) { Text("Licence: CC BY-SA 4.0").underline() }
        }
        .font(.caption)
        .foregroundStyle(Color.labelSecondary)
        .tint(Color.labelPrimary)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("cookbook.credit")
    }
}
