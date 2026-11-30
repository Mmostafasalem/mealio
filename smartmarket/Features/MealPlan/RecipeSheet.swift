import SwiftUI

// MARK: - RecipeSheet

/// The recipe on its own, in a sheet (the week view's meals).
struct RecipeSheet: View {
    let mealName: String
    var recipe: Recipe? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            RecipeView(mealName: mealName, recipe: recipe)
                .navigationTitle(mealName)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                            .fontWeight(.semibold)
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(Radius.sheet)
    }
}

// MARK: - RecipeView

/// How to make a meal: the AI recipe when online AI is offered, else the Wikibooks
/// recipes that use its foods. Needs a NavigationStack around it (cookbook links).
struct RecipeView: View {

    let mealName: String
    /// The meal a cookbook recipe's "I cooked this" logs to first.
    let slot: MealSlot?
    @State private var recipe: Recipe?
    @State private var isLoading: Bool
    @State private var failed = false
    /// Wikibooks recipes for this meal's foods, shown when AI recipes aren't available.
    @State private var cookbook: [CookbookRecipe]? = nil
    /// Why the last load failed: the error screen says so, instead of always blaming the connection.
    @State private var failure = Failure.connection
    @State private var speaker = ReadAlongSpeaker()
    @State private var ratings = RecipeRatingStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Step numbers grow with the text.
    @ScaledMetric(relativeTo: .subheadline) private var stepBadge: CGFloat = 28

    /// `recipe` shows a recipe without loading it (previews).
    init(mealName: String, recipe: Recipe? = nil, slot: MealSlot? = nil) {
        self.mealName = mealName; self.slot = slot
        _recipe = State(initialValue: recipe)
        _isLoading = State(initialValue: recipe == nil)
    }

    private var language: String { AppState.shared.lang }

    private var rating: Binding<Int> {
        Binding(get: { ratings.rating(for: mealName) },
                set: { ratings.setRating($0, for: mealName) })
    }

    var body: some View {
        Group {
            if isLoading {
                loadingView
            } else if let recipe {
                recipeContent(recipe)
            } else if let cookbook {
                cookbookList(cookbook)
            } else if failed {
                errorView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(reduceMotion ? .none : .easeOut(duration: 0.2), value: isLoading)
        .task { if recipe == nil && cookbook == nil { await loadRecipe() } }
        // Speech never outlives the sheet.
        .onDisappear { speaker.stop() }
    }

    // MARK: - Loading

    private var loadingView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                RoundedRectangle(cornerRadius: Radius.tile, style: .continuous).frame(height: 72)
                ForEach(0..<2) { _ in
                    Capsule().frame(width: 130, height: 20)
                    VStack(spacing: Spacing.md) {
                        ForEach(0..<4) { _ in
                            RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).frame(height: 24)
                        }
                    }
                }
            }
            .foregroundStyle(Color.surfaceSecondary)
            .padding(Spacing.lg)
            .shimmer()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading recipe")
        .accessibilityIdentifier("recipe.loading")
    }

    // MARK: - Error

    private var errorView: some View {
        ErrorStateView(title: failure.title, message: failure.message) { Task { await loadRecipe() } }
            .accessibilityIdentifier("recipe.error")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Recipe content

    @ViewBuilder
    private func recipeContent(_ r: Recipe) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {

                // Time + servings strip
                let statsLayout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: Spacing.lg))
                    : AnyLayout(HStackLayout(spacing: 0))
                statsLayout {
                    statPill(icon: "clock",        label: "Prep",     value: String(localized: "\(r.prepTime) min", bundle: .app))
                    if !dynamicTypeSize.isAccessibilitySize { Divider().frame(height: 32) }
                    statPill(icon: "flame",        label: "Cook",     value: String(localized: "\(r.cookTime) min", bundle: .app))
                    if !dynamicTypeSize.isAccessibilitySize { Divider().frame(height: 32) }
                    statPill(icon: "person.2",     label: "Serves",   value: "\(r.servings)")
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, Spacing.md)
                .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))

                // Ingredients
                sectionHeader(icon: "cart.fill", title: "Ingredients")
                VStack(spacing: 0) {
                    ForEach(Array(r.ingredients.enumerated()), id: \.offset) { idx, ing in
                        HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                            // Sentence case: only the first letter is raised ("Chicken breast").
                            Text(Self.sentenceCase(ing.name))
                                .font(.body)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: Spacing.sm)
                            Text(ing.amount)
                                .font(.subheadline)
                                .foregroundStyle(Color.labelSecondary)
                                .multilineTextAlignment(.trailing)
                        }
                        .padding(.vertical, Spacing.md)
                        .padding(.horizontal, Spacing.lg)
                        .frame(minHeight: 44)
                        .accessibilityElement(children: .combine)
                        if idx < r.ingredients.count - 1 {
                            Divider().overlay(Color.hairline).padding(.leading, Spacing.lg)
                        }
                    }
                }
                .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))

                // Steps
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    sectionHeader(icon: "list.number", title: "Instructions")
                    Spacer(minLength: Spacing.sm)
                    if !r.steps.isEmpty { readAloudButton(r) }
                }
                VStack(alignment: .leading, spacing: Spacing.md) {
                    ForEach(Array(r.steps.enumerated()), id: \.offset) { idx, step in
                        HStack(alignment: .top, spacing: Spacing.md) {
                            // A neutral number badge: the accent is for actions and progress.
                            Text("\(idx + 1)" as String)
                                .font(.subheadline.weight(.bold)).monospacedDigit()
                                .foregroundStyle(Color.labelPrimary)
                                .frame(width: min(stepBadge, 44), height: min(stepBadge, 44))
                                .background(Color.surfaceSecondary, in: Circle())
                                .accessibilityLabel(String(localized: "Step \(idx + 1)", bundle: .app))
                            ReadAlongText(speaker: speaker, paragraph: idx, text: step, language: language)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(Spacing.lg)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
                    }
                }
                .onAppear { speaker.load(r.steps) }

                // Tip
                if let tip = r.tip, !tip.isEmpty {
                    HStack(alignment: .top, spacing: Spacing.md) {
                        Image(systemName: "lightbulb.fill")
                            .foregroundStyle(Color.labelPrimary)
                            .accessibilityHidden(true)
                        Text(tip)
                            .font(.subheadline)
                            .foregroundStyle(Color.labelPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(Spacing.lg)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.brandLight, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
                    .accessibilityElement(children: .combine)
                }

                // Rating (stored on this device only)
                StarRating(rating: rating)
                    .padding(.vertical, Spacing.lg)
                    .padding(.horizontal, Spacing.lg)
                    .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
                    .accessibilityIdentifier("recipe.rating")
            }
            .padding(Spacing.lg)
        }
        .background(Color.surfaceGrouped)
    }

    // MARK: - Helpers

    private func readAloudButton(_ r: Recipe) -> some View {
        Button {
            if speaker.isSpeaking { speaker.stop() } else {
                speaker.load(r.steps)
                speaker.start(language: language)
            }
        } label: {
            Label(speaker.isSpeaking ? "Stop" : "Read steps aloud",
                  systemImage: speaker.isSpeaking ? "stop.fill" : "speaker.wave.2.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.labelPrimary)
                .padding(.horizontal, Spacing.md)
                .frame(minHeight: 36)
                .background(Color.surfaceSecondary, in: Capsule())
                // The pill stays 36 pt; the tap area is 44.
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .contentTransition(.opacity)
        }
        .buttonStyle(ScalePressStyle())
        .accessibilityHint(speaker.isSpeaking ? "Stops reading" : "Reads the recipe steps aloud")
        .accessibilityIdentifier("recipe.readAloud")
    }

    private func statPill(icon: String, label: String, value: String) -> some View {
        VStack(spacing: Spacing.xs) {
            Image(systemName: icon)
                .font(.footnote)
                .foregroundStyle(Color.labelSecondary)
                .accessibilityHidden(true)
            Text(value)
                .font(.subheadline).fontWeight(.semibold).monospacedDigit()
            Text(label)
                .font(.caption)
                .foregroundStyle(Color.labelSecondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func sectionHeader(icon: String, title: String) -> some View {
        Label(title, systemImage: icon)
            .font(.headline)
            .foregroundStyle(Color.labelPrimary)
            .accessibilityAddTraits(.isHeader)
    }

    /// "chicken breast" -> "Chicken breast" (`.capitalized` would make it "Chicken Breast").
    static func sentenceCase(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }

    // MARK: - Data

    private func loadRecipe() async {
        isLoading = true
        failed    = false
        // Without online AI, the offline cookbook answers instead of a dead end.
        guard AIAccountService.shared.offersOnlineAI else {
            cookbook = await Self.cookbookMatches(for: mealName)
            isLoading = false
            return
        }
        do {
            recipe = try await APIService.shared.fetchRecipe(mealName: mealName)
        } catch {
            failure = Failure(error)
            if failure == .aiOff { cookbook = await Self.cookbookMatches(for: mealName) }
            failed = true
        }
        isLoading = false
    }

    /// Recipes that use this meal's main food (and ideally its other foods): "Chicken breast
    /// with brown rice & veg" finds chicken recipes, ones with rice first.
    static func cookbookMatches(for meal: String) async -> [CookbookRecipe] {
        let prefs = Set<DietaryPreference>.load()
        return await Task.detached(priority: .userInitiated) {
            let parts = meal.lowercased()
                .replacingOccurrences(of: " with ", with: ",").replacingOccurrences(of: "&", with: ",")
                .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0 != "veg" }
            guard let main = parts.first else { return [] }
            let mainKitchen = KitchenMatcher(names: [main]), all = KitchenMatcher(names: parts)
            let scored: [(CookbookRecipe, Int)] = CookbookLibrary.recipes.compactMap { r in
                guard r.course != .sauce, r.course != .dessert, r.fits(prefs),
                      r.keyIngredients.contains(where: mainKitchen.has) else { return nil }
                return (r, r.keyIngredients.filter(all.has).count)
            }
            return scored.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.title < $1.0.title }.prefix(15).map(\.0)
        }.value
    }

    private func cookbookList(_ recipes: [CookbookRecipe]) -> some View {
        List {
            Section {
                if recipes.isEmpty {
                    Label("No cookbook recipe uses these foods yet. Browse every recipe from Add Food or My Stock.",
                          systemImage: "book.closed")
                        .foregroundStyle(Color.labelSecondary)
                }
                ForEach(recipes) { r in
                    NavigationLink { CookbookRecipeView(recipe: r, slot: slot) } label: {
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            Text(verbatim: RecipeTranslations.shared.text(r.title)).font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.labelPrimary)
                            Text(CookbookRecipe.listDetails(r))
                                .font(.footnote).foregroundStyle(Color.labelSecondary)
                        }
                    }
                    .accessibilityIdentifier("recipe.cookbook.\(r.id)")
                }
            } header: {
                Text("Recipes for this meal")
            } footer: {
                Text("From the Wikibooks Cookbook, with nutrition estimated from USDA data. Your plan's portions are on the meal itself.")
            }
            Section { CookbookCredit(recipe: nil) }.listRowBackground(Color.clear)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.surfaceGrouped)
        // Titles in the app's language, as the cookbook screens show them.
        .translatesRecipeTexts(recipes.map(\.title))
        .accessibilityIdentifier("recipe.cookbook")
    }

    /// Recipes are written by the online AI, so most failures are about AI not
    /// being set up or available, not about the connection.
    enum Failure: Equatable {
        case aiOff, aiBusy(String), connection

        init(_ error: Error) {
            switch error {
            case APIError.aiConsentRequired, AIAccountError.signInRequired:
                self = .aiOff
            case let account as AIAccountError:
                self = .aiBusy(account.errorDescription ?? "Nourlo AI isn't available right now. Please try again later.")
            case APIError.unverifiedAIResponse:
                self = .aiBusy("Nourlo AI isn't available right now. Please try again later.")
            default:
                self = .connection
            }
        }

        var title: String {
            switch self {
            case .aiOff: return "Recipes need Nourlo AI"
            case .aiBusy: return "AI recipes aren't available"
            case .connection: return "Couldn't load recipe"
            }
        }

        var message: String {
            switch self {
            case .aiOff:
                return "Step-by-step recipes are written by Nourlo AI, which isn't turned on yet. Turn it on in Profile, then try again. Everything else works without it."
            case .aiBusy(let text):
                return text
            case .connection:
                return "Recipes are written by Nourlo AI, and we couldn't reach it. Check your connection and try again."
            }
        }
    }
}

#Preview("Recipe") {
    Color.surfaceGrouped
        .sheet(isPresented: .constant(true)) {
            RecipeSheet(mealName: "Buckwheat with chicken", recipe: Recipe(
                mealName: "Buckwheat with chicken", prepTime: 10, cookTime: 20, servings: 2,
                ingredients: [RecipeIngredient(name: "buckwheat", amount: "150 g"),
                              RecipeIngredient(name: "chicken breast", amount: "300 g"),
                              RecipeIngredient(name: "cucumber", amount: "1")],
                steps: ["Rinse the buckwheat and simmer it in salted water for 15 minutes.",
                        "Slice the chicken, season it and fry for 6 minutes on each side.",
                        "Serve with sliced cucumber."],
                tip: "Toast the buckwheat in a dry pan first for a nuttier taste."))
        }
}
