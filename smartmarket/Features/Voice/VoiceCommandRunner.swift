import Foundation

// MARK: - A command made concrete
//
// The rule book says what was meant ("log two eggs"); this turns it into the
// exact thing the app will do (which food from the catalogue, how many grams)
// so it can be shown for confirmation, carried out and undone.

/// One spoken food matched to a food in Nourlo's on-device nutrition data.
struct VoiceFoodMatch: Identifiable, Equatable {
    let id = UUID()
    let phrase: VoiceFoodPhrase
    var food: NutritionFood
    var amount: Double
    /// Other foods the name could mean, best first (the chosen one included).
    var alternatives: [NutritionFood]
    /// The amount was worked out from a typical size ("2 eggs" → 100 g), not said in grams.
    var estimated: Bool
    /// The food or its amount is a guess (a bare name, grams said for a food
    /// counted in servings): shown for a tap, never saved by the countdown.
    var guessed = false
    /// The person's own calories for this portion, typed on the review card.
    var kcalOverride: Int? = nil
    /// One piece ("veggie burger", "slice"), in the food's unit, when it was counted
    /// ("2 veggie burgers") or the food comes in pieces; nil when it's only weighed.
    var pieceAmount: Double? = nil
    /// What one piece is called, singular ("veggie burger").
    var pieceName: String? = nil

    /// How many pieces the amount is ("2"), when the food is counted.
    var count: Double? {
        guard let piece = pieceAmount, piece > 0 else { return nil }
        return ((amount / piece) * 100).rounded() / 100
    }

    /// "2 × veggie burger · 220 g · 493 kcal" (or "150 g · 200 kcal" when not counted).
    var summary: String {
        let amountText = LogFoodSheet.amountText(amount, basis: food.basis)
        var parts: [String] = []
        if let count, let pieceName, let spoon = Self.spoons[pieceName] {
            // "2 tbsp · about 30 g": a spoon is a measure, and its weight an estimate.
            parts.append("\(count.formatted(.number.precision(.fractionLength(0...2)))) \(spoon)")
            parts.append(String(localized: "about \(amountText)", bundle: .app))
        } else {
            if let count, let pieceName { parts.append("\(count.formatted(.number.precision(.fractionLength(0...2)))) × \(pieceName)") }
            parts.append(amountText)
        }
        parts.append(String(localized: "\((kcal).formatted()) kcal", bundle: .app))
        return parts.joined(separator: " · ")
    }

    /// Spoon measures, as the summary writes them.
    private static let spoons = ["tablespoon": "tbsp", "teaspoon": "tsp"]

    /// The calories that will be logged: the person's own figure, else the estimate.
    var kcal: Int { kcalOverride ?? estimatedKcal }
    var estimatedKcal: Int { Int(food.portion(amount).kcal.rounded()) }

    static func == (a: VoiceFoodMatch, b: VoiceFoodMatch) -> Bool {
        a.id == b.id && a.food.id == b.food.id && a.amount == b.amount && a.kcalOverride == b.kcalOverride && a.pieceAmount == b.pieceAmount
    }
}

enum VoicePlan: Equatable {
    case food(matches: [VoiceFoodMatch], missing: [String], slot: MealSlot)
    case cart(items: [CatalogItem], missing: [String])
    case checklist([String])
    case workout(kind: ExerciseKind?, minutes: Int?)
    case open(VoiceScreen)
    case exercise(Exercise)
    /// A question answered from Nourlo's own data: shown as a card and read aloud.
    case reply(VoiceAnswer)
    case notUnderstood(String)
    /// Foods to put into My Stock.
    case stock(matches: [VoiceFoodMatch], missing: [String])
    case removeCart(lines: [CartItem], missing: [String])
    case removeChecklist(rows: [GroceryItem], missing: [String])
    case removeStock(items: [StockItem], missing: [String])
    /// Take the last food logged today off the log.
    case undoLog(FoodLogEntry)
    /// Log the last food again with another amount.
    case amendLog(entry: FoodLogEntry, amount: Double)
    case focus(VoiceWorkoutFocus, minutes: Int?)
    case water(millilitres: Double)
    case weight(kilograms: Double)
    case reminder(kind: Reminder.Kind, hour: Int, minute: Int)
    case regenerate
    case recipes(String)
    /// Handed to Ask Nourlo with the sentence.
    case chat(String)
    /// Several commands from one sentence, shown together and run in order.
    case several([VoicePlan])

    /// Changes saved data in a way worth checking first, so it is shown for confirmation before it runs.
    var needsConfirmation: Bool {
        switch self {
        case .food, .cart, .checklist, .stock, .removeCart, .removeChecklist, .removeStock: return true
        case .several(let plans): return plans.contains { $0.needsConfirmation }
        default: return false
        }
    }

    /// Something in it was guessed, so it waits for a tap instead of saving itself.
    var isGuessed: Bool {
        switch self {
        case .food(let matches, _, _), .stock(let matches, _): return matches.contains { $0.guessed }
        case .several(let plans): return plans.contains { $0.isGuessed }
        default: return false
        }
    }

    /// Nothing was left unmatched, so it can be saved without the person choosing anything.
    var isComplete: Bool {
        switch self {
        case .food(let matches, let missing, _): return !matches.isEmpty && missing.isEmpty
        case .stock(let matches, let missing): return !matches.isEmpty && missing.isEmpty
        case .cart(let items, let missing): return !items.isEmpty && missing.isEmpty
        case .checklist(let names): return !names.isEmpty
        case .removeCart(let lines, let missing): return !lines.isEmpty && missing.isEmpty
        case .removeChecklist(let rows, let missing): return !rows.isEmpty && missing.isEmpty
        case .removeStock(let items, let missing): return !items.isEmpty && missing.isEmpty
        case .several(let plans): return plans.allSatisfy { $0.isComplete }
        default: return true
        }
    }

    /// There is something in it that confirming would do.
    var hasSomethingToDo: Bool {
        switch self {
        case .food(let matches, _, _), .stock(let matches, _): return !matches.isEmpty
        case .cart(let items, _): return !items.isEmpty
        case .checklist(let names): return !names.isEmpty
        case .removeCart(let lines, _): return !lines.isEmpty
        case .removeChecklist(let rows, _): return !rows.isEmpty
        case .removeStock(let items, _): return !items.isEmpty
        case .several(let plans): return plans.contains { $0.hasSomethingToDo }
        case .notUnderstood: return false
        default: return true
        }
    }

    /// What was said but not found, across the plan.
    var missing: [String] {
        switch self {
        case .food(_, let missing, _), .stock(_, let missing), .cart(_, let missing), .removeCart(_, let missing),
             .removeChecklist(_, let missing), .removeStock(_, let missing): return missing
        case .several(let plans): return plans.flatMap(\.missing)
        default: return []
        }
    }

    static func == (a: VoicePlan, b: VoicePlan) -> Bool {
        switch (a, b) {
        case let (.food(m1, x1, s1), .food(m2, x2, s2)): return m1 == m2 && x1 == x2 && s1 == s2
        case let (.stock(m1, x1), .stock(m2, x2)): return m1 == m2 && x1 == x2
        case let (.cart(i1, x1), .cart(i2, x2)): return i1 == i2 && x1 == x2
        case let (.checklist(n1), .checklist(n2)): return n1 == n2
        case let (.workout(k1, m1), .workout(k2, m2)): return k1 == k2 && m1 == m2
        case let (.open(s1), .open(s2)): return s1 == s2
        case let (.exercise(e1), .exercise(e2)): return e1.id == e2.id
        case let (.reply(t1), .reply(t2)): return t1 == t2
        case let (.notUnderstood(t1), .notUnderstood(t2)): return t1 == t2
        case let (.removeCart(l1, x1), .removeCart(l2, x2)): return l1 == l2 && x1 == x2
        case let (.removeChecklist(r1, x1), .removeChecklist(r2, x2)): return r1.map(\.id) == r2.map(\.id) && x1 == x2
        case let (.removeStock(i1, x1), .removeStock(i2, x2)): return i1 == i2 && x1 == x2
        case let (.undoLog(e1), .undoLog(e2)): return e1.id == e2.id
        case let (.amendLog(e1, a1), .amendLog(e2, a2)): return e1.id == e2.id && a1 == a2
        case let (.focus(f1, m1), .focus(f2, m2)): return f1 == f2 && m1 == m2
        case let (.water(w1), .water(w2)): return w1 == w2
        case let (.weight(w1), .weight(w2)): return w1 == w2
        case let (.reminder(k1, h1, m1), .reminder(k2, h2, m2)): return k1 == k2 && h1 == h2 && m1 == m2
        case (.regenerate, .regenerate): return true
        case let (.recipes(q1), .recipes(q2)): return q1 == q2
        case let (.chat(t1), .chat(t2)): return t1 == t2
        case let (.several(p1), .several(p2)): return p1 == p2
        default: return false
        }
    }
}

/// Where a finished command sends the app (handled by `MainTabView`).
enum VoiceNavigation: Equatable {
    case screen(VoiceScreen)
    case workout(kind: ExerciseKind?, minutes: Int?)
    case exercise(String)
    case focus(VoiceWorkoutFocus, minutes: Int?)
    /// Meals, with a fresh plan being built.
    case regenerate
    /// Cook with what I have, searched for these words.
    case recipes(String)
    /// Ask Nourlo, with the sentence already asked.
    case chat(String)
}

/// What happened, in words, with a way back when data was changed.
struct VoiceOutcome {
    let message: String
    var undo: (() -> Void)?
    var navigation: VoiceNavigation?
    /// Shown as a card and read aloud.
    var answer: VoiceAnswer?
}

// MARK: - Runner

@MainActor
enum VoiceCommandRunner {

    /// Searches Nourlo's on-device foods (offline list, logged products, own dishes).
    typealias FoodSearch = (String) -> [NutritionFood]

    static func plan(for command: VoiceCommand, language: VoiceLanguage = .english, now: Date = Date(), search: FoodSearch? = nil) -> VoicePlan {
        // The catalogue search, re-ordered so the plain, common form of a food comes first.
        let search = search ?? { VoiceFoodRanker.foods(for: $0) }
        switch command {
        case .logFood(let phrases, let slot):
            return foodPlan(phrases, slot: slot ?? MealSlot.suggested(at: now), search: search)
        case .addToCart(let names):
            var items: [CatalogItem] = []
            var missing: [String] = []
            for name in names {
                if let item = catalogItem(for: name) {
                    if !items.contains(item) { items.append(item) }
                } else {
                    missing.append(name)
                }
            }
            return .cart(items: items, missing: missing)
        case .addToChecklist(let names):
            return .checklist(names.map(displayName))
        case .startWorkout(let kind, let minutes):
            return .workout(kind: kind, minutes: minutes.map { min(max($0, 5), 120) })
        case .open(let screen):
            return .open(screen)
        case .showExercise(let name):
            if let exercise = ExerciseEntityQuery.search(name, limit: 1).first { return .exercise(exercise) }
            return .notUnderstood(String(localized: "I couldn't find an exercise called \"\(name)\".", bundle: .app))
        case .caloriesLeft:
            return .reply(VoiceAnswers.answer(.caloriesLeft, language: language, now: now))
        case .ask(let question):
            return .reply(VoiceAnswers.answer(question, language: language, now: now))
        case .addToStock(let phrases):
            guard case .food(let matches, let missing, _) = foodPlan(phrases, slot: .snack, search: search, forStock: true) else {
                return .notUnderstood("I couldn't find that food.")
            }
            return .stock(matches: matches, missing: missing)
        case .removeFromCart(let names):
            let cart = ShoppingCartService.shared.cartItems
            var lines: [CartItem] = []
            var missing: [String] = []
            for name in names {
                let found = IntentSearch.filter(cart, query: name, name: \.name, limit: 1).first
                    ?? catalogItem(for: name).flatMap { item in cart.first { $0.catalogId == item.id } }
                if let found {
                    if !lines.contains(found) { lines.append(found) }
                } else {
                    missing.append(name)
                }
            }
            return .removeCart(lines: lines, missing: missing)
        case .removeFromChecklist(let names):
            let list = GroceryStorage.load().filter { !$0.isBought }
            var rows: [GroceryItem] = []
            var missing: [String] = []
            for name in names {
                if let row = IntentSearch.filter(list, query: name, name: \.foodName, limit: 1).first {
                    if !rows.contains(where: { $0.id == row.id }) { rows.append(row) }
                } else {
                    missing.append(name)
                }
            }
            return .removeChecklist(rows: rows, missing: missing)
        case .removeFromStock(let names):
            let stock = StockStore.shared.items
            var items: [StockItem] = []
            var missing: [String] = []
            for name in names {
                var found = IntentSearch.filter(stock, query: name, name: { VoiceAnswers.displayName($0.food.name) }, limit: 1).first
                    ?? IntentSearch.filter(stock, query: name, name: \.food.name, limit: 1).first
                if found == nil, let food = search(name).first { found = stock.first { StockStore.isSame($0.food, as: food) } }
                if let found {
                    if !items.contains(found) { items.append(found) }
                } else {
                    missing.append(name)
                }
            }
            return .removeStock(items: items, missing: missing)
        case .undoLastLog:
            guard let last = lastEntry(now: now) else { return .notUnderstood("There's nothing logged today to take off.") }
            return .undoLog(last)
        case .changeLastAmount(let quantity, let unit):
            guard let last = lastEntry(now: now), let food = last.nutritionFood else {
                return .notUnderstood("There's nothing logged today to change.")
            }
            let phrase = VoiceFoodPhrase(name: VoiceAnswers.displayName(food.name).lowercased(), quantity: quantity, unit: unit)
            // A bare number for a food that was weighed is that many times the usual amount.
            let amount = VoiceAmounts.amount(for: phrase, food: food).amount
            return .amendLog(entry: last, amount: amount)
        case .startFocus(let focus, let minutes):
            return .focus(focus, minutes: minutes.map { min(max($0, 5), 120) })
        case .logWater(let millilitres):
            return .water(millilitres: millilitres)
        case .logWeight(let kilograms):
            return .weight(kilograms: kilograms)
        case .setReminder(let kind, let hour, let minute):
            return .reminder(kind: kind, hour: hour, minute: minute)
        case .regeneratePlan:
            return .regenerate
        case .findRecipe(let words):
            return .recipes(words)
        case .chat(let text):
            return .chat(text)
        case .multiple(let commands):
            let plans = commands.map { plan(for: $0, language: language, now: now, search: search) }
            return plans.count == 1 ? plans[0] : .several(plans)
        case .unknown(let text):
            // A bare food name ("banana") is still worth a try before giving up, but only
            // when it plainly names the food, and only as a guess: "stop" or "no" log nothing.
            let phrases = VoiceRuleBook.foodPhrases(text, language.lexicon).filter { !$0.name.isEmpty }
            if !phrases.isEmpty, phrases.count <= 4,
               case .food(let matches, let missing, let slot) = foodPlan(phrases, slot: MealSlot.suggested(at: now), search: search, bareNames: true),
               !matches.isEmpty, missing.isEmpty {
                return .food(matches: matches, missing: [], slot: slot)
            }
            return .notUnderstood(text.isEmpty ? "I didn't catch that." : String(localized: "I'm not sure what to do with \"\(text)\".", bundle: .app))
        }
    }

    /// The Shop product a spoken name means.
    static func catalogItem(for name: String) -> CatalogItem? {
        IntentSearch.filter(CatalogItem.all, query: name, name: \.name, limit: 1).first
    }

    /// The food logged last today (by hand or by voice; food eaten from My Stock's own screen isn't touched).
    static func lastEntry(now: Date) -> FoodLogEntry? {
        FoodLogStore.shared.ownEntries(on: now).last
    }

    /// `bareNames`: the phrase had no verb, meal or amount, so a food is taken
    /// only when the name plainly names it, and the match is marked as a guess.
    private static func foodPlan(_ phrases: [VoiceFoodPhrase], slot: MealSlot, search: FoodSearch, bareNames: Bool = false,
                                 forStock: Bool = false) -> VoicePlan {
        var matches: [VoiceFoodMatch] = []
        var missing: [String] = []
        for said in phrases {
            var phrase = said
            var found = search(phrase.name).filter { $0.isValid }
            var loosened = false
            // "pollo asado", "grilled chicken thing": a describing word the food list doesn't use
            // goes, as long as what is left still names a food. Shown as a guess.
            if found.isEmpty, !bareNames, let simpler = simplified(phrase.name, search: search) {
                phrase.name = simpler.name
                found = simpler.foods
                loosened = true
            }
            if bareNames { found = found.filter { VoiceFoodRanker.plainlyNames(phrase.name, $0) } }
            guard let food = found.first else {
                missing.append(said.name)
                continue
            }
            let (amount, estimated) = VoiceAmounts.amount(for: phrase, food: food)
            var match = VoiceFoodMatch(phrase: phrase, food: food, amount: amount, alternatives: found, estimated: estimated)
            match.guessed = bareNames || loosened || VoiceAmounts.isUnsure(phrase, food: food)
            (match.pieceAmount, match.pieceName) = VoiceAmounts.pieces(for: phrase, food: food, amount: amount)
            matches.append(match)
        }
        return .food(matches: matches, missing: missing, slot: slot)
    }

    /// A name with the words the food list doesn't know taken out, when the rest finds a food.
    private static func simplified(_ name: String, search: FoodSearch) -> (name: String, foods: [NutritionFood])? {
        let words = name.split(separator: " ").map(String.init)
        guard words.count >= 2, words.count <= 6 else { return nil }
        let known = words.filter { word in word.count > 2 && !search(word).isEmpty }
        guard !known.isEmpty, known.count < words.count else { return nil }
        // The longest run of known words first, then each word by itself.
        let joined = known.joined(separator: " ")
        let foods = search(joined).filter { $0.isValid }
        if !foods.isEmpty { return (joined, foods) }
        for word in known {
            let foods = search(word).filter { $0.isValid }
            if !foods.isEmpty { return (word, foods) }
        }
        return nil
    }

    /// "olive oil" → "Olive oil".
    static func displayName(_ name: String) -> String {
        name.prefix(1).uppercased() + name.dropFirst()
    }

    // MARK: Carrying it out

    static func perform(_ plan: VoicePlan, now: Date = Date(), loggedAt: Date? = nil, language: VoiceLanguage = .english) -> VoiceOutcome {
        switch plan {
        case .food(let matches, _, let slot):
            var added: [FoodLogEntry] = []
            for match in matches {
                guard var entry = try? LogFoodIntent.makeEntry(food: match.food, amount: match.amount, slot: slot, now: now,
                                                               kcal: match.kcalOverride) else { continue }
                // A meal photo finished later is logged at the time it was taken.
                if let loggedAt {
                    entry = FoodLogEntry(nutritionFood: match.food, slot: slot, amount: match.amount, kcal: match.kcalOverride, loggedAt: loggedAt)
                }
                if match.food.source == .openFoodFacts { NutritionCatalogService.shared.remember(match.food) }
                FoodLogStore.shared.add(entry)
                added.append(entry)
            }
            guard !added.isEmpty else { return VoiceOutcome(message: "Nothing was logged.") }
            NourloTips.foodLogged()
            let kcal = added.reduce(0) { $0 + $1.calories }
            let what = added.count == 1 ? added[0].name : String(localized: "\(added.count) foods", bundle: .app)
            let fromStock = added.filter { !StockStore.shared.draws(for: $0.id).isEmpty }.count
            let stockNote = fromStock == 0 ? "" : fromStock == added.count ? " Taken out of My Stock." : String(localized: " \(fromStock) taken out of My Stock.", bundle: .app)
            // Undo takes the food off the log and puts what it took back into My Stock.
            return VoiceOutcome(message: String(localized: "Logged \(what) to \(slot.title.lowercased()), \((kcal).formatted()) kcal.\(stockNote)", bundle: .app),
                                undo: { added.forEach { FoodLogStore.shared.remove($0) } })

        case .cart(let items, _):
            guard !items.isEmpty else { return VoiceOutcome(message: "Nothing was added.") }
            let cart = ShoppingCartService.shared
            items.forEach { cart.add($0, store: .catalog) }
            let what = items.count == 1 ? items[0].name : String(localized: "\(items.count) items", bundle: .app)
            return VoiceOutcome(message: String(localized: "Added \(what) to your cart.", bundle: .app),
                                undo: { items.forEach { cart.remove($0.id, store: ShopStore.catalog.name) } })

        case .checklist(let names):
            var list = GroceryStorage.load()
            var addedIDs: [String] = []
            for name in names where !list.contains(where: { $0.foodName.caseInsensitiveCompare(name) == .orderedSame && !$0.isBought }) {
                let id = "voice_" + UUID().uuidString
                list.append(GroceryItem(id: id, foodId: id, foodName: name, quantity: "1", estimatedPrice: 0,
                                        storeId: "unassigned", storeName: "", isBought: false, priceKnown: false))
                addedIDs.append(id)
            }
            guard !addedIDs.isEmpty else { return VoiceOutcome(message: "Already on your checklist.") }
            GroceryStorage.save(list)
            NotificationCenter.default.post(name: .groceryListDidChange, object: nil)
            let what = addedIDs.count == 1 ? names.first ?? "1 item" : String(localized: "\(addedIDs.count) items", bundle: .app)
            return VoiceOutcome(message: String(localized: "Added \(what) to your checklist.", bundle: .app), undo: {
                GroceryStorage.save(GroceryStorage.load().filter { !addedIDs.contains($0.id) })
                NotificationCenter.default.post(name: .groceryListDidChange, object: nil)
            })

        case .workout(let kind, let minutes):
            let length = minutes.map { String(localized: "\($0)-minute ", bundle: .app) } ?? ""
            let name = kind.map { $0.title.lowercased() + " " } ?? ""
            return VoiceOutcome(message: String(localized: "Opening a \(length)\(name)workout.", bundle: .app), navigation: .workout(kind: kind, minutes: minutes))

        case .open(let screen):
            return VoiceOutcome(message: String(localized: "Opening \(screen.spokenName).", bundle: .app), navigation: .screen(screen))

        case .exercise(let exercise):
            return VoiceOutcome(message: String(localized: "Showing \(exercise.name).", bundle: .app), navigation: .exercise(exercise.id))

        case .reply(let answer):
            return VoiceOutcome(message: answer.text, answer: answer)

        case .notUnderstood(let text):
            return VoiceOutcome(message: text)

        case .stock(let matches, _):
            let store = StockStore.shared
            let before = Set(store.items.map(\.id))
            var names: [String] = []
            for match in matches where (try? store.add(food: match.food, amount: match.amount)) != nil {
                names.append(VoiceAnswers.displayName(match.food.name))
            }
            guard !names.isEmpty else { return VoiceOutcome(message: "Nothing was added.") }
            let added = store.items.map(\.id).filter { !before.contains($0) }
            let what = names.count == 1 ? names[0] : String(localized: "\(names.count) foods", bundle: .app)
            return VoiceOutcome(message: String(localized: "Added \(what) to My Stock.", bundle: .app), undo: { added.forEach { try? store.remove(id: $0) } })

        case .removeCart(let lines, _):
            guard !lines.isEmpty else { return VoiceOutcome(message: "That isn't in your cart.") }
            let cart = ShoppingCartService.shared
            var restock: [String: Double] = [:]
            for line in lines { restock[line.catalogId] = cart.removeLine(catalogId: line.catalogId, store: line.store) }
            let what = lines.count == 1 ? lines[0].name : String(localized: "\(lines.count) items", bundle: .app)
            return VoiceOutcome(message: String(localized: "Removed \(what) from your cart.", bundle: .app), undo: { cart.restoreRemovedLines(lines, restock: restock) })

        case .removeChecklist(let rows, _):
            guard !rows.isEmpty else { return VoiceOutcome(message: "That isn't on your checklist.") }
            let ids = Set(rows.map(\.id))
            let cart = ShoppingCartService.shared
            // A row the cart put on the list goes with its cart line.
            var lines: [CartItem] = []
            var restock: [String: Double] = [:]
            for row in rows {
                guard let key = ShoppingCartService.parseCartRowId(row.id) else { continue }
                lines += cart.cartItems.filter { $0.catalogId == key.catalogId && $0.store == key.store }
                restock[key.catalogId] = cart.removeLine(catalogId: key.catalogId, store: key.store)
            }
            let own = rows.filter { ShoppingCartService.parseCartRowId($0.id) == nil }
            GroceryStorage.save(GroceryStorage.load().filter { !ids.contains($0.id) })
            NotificationCenter.default.post(name: .groceryListDidChange, object: nil)
            let what = rows.count == 1 ? rows[0].foodName : String(localized: "\(rows.count) items", bundle: .app)
            return VoiceOutcome(message: String(localized: "Removed \(what) from your checklist.", bundle: .app), undo: {
                if !lines.isEmpty { cart.restoreRemovedLines(lines, restock: restock) }
                var list = GroceryStorage.load()
                for row in own where !list.contains(where: { $0.id == row.id }) { list.append(row) }
                GroceryStorage.save(list)
                NotificationCenter.default.post(name: .groceryListDidChange, object: nil)
            })

        case .removeStock(let items, _):
            guard !items.isEmpty else { return VoiceOutcome(message: "That isn't in My Stock.") }
            let store = StockStore.shared
            items.forEach { try? store.remove(id: $0.id) }
            let what = items.count == 1 ? VoiceAnswers.displayName(items[0].food.name) : String(localized: "\(items.count) foods", bundle: .app)
            return VoiceOutcome(message: String(localized: "Removed \(what) from My Stock.", bundle: .app), undo: {
                items.forEach { try? store.add(food: $0.food, amount: $0.amount, expiresAt: $0.expiryDay()) }
            })

        case .undoLog(let entry):
            let log = FoodLogStore.shared
            log.remove(entry)
            return VoiceOutcome(message: String(localized: "Took \(VoiceAnswers.displayName(entry.name)) (\((entry.calories).formatted()) kcal) off today's log.", bundle: .app),
                                undo: { log.add(entry) })

        case .amendLog(let entry, let amount):
            guard let food = entry.nutritionFood else { return VoiceOutcome(message: "That entry can't be changed by voice.") }
            let log = FoodLogStore.shared
            let changed = FoodLogEntry(nutritionFood: food, slot: entry.slot, amount: amount, loggedAt: entry.loggedAt)
            log.remove(entry)
            log.add(changed)
            let text = LogFoodSheet.amountText(amount, basis: food.basis)
            return VoiceOutcome(message: String(localized: "Changed \(VoiceAnswers.displayName(entry.name)) to \(text), \((changed.calories).formatted()) kcal.", bundle: .app), undo: {
                log.remove(changed)
                log.add(entry)
            })

        case .focus(let focus, let minutes):
            let length = minutes.map { String(localized: "\($0)-minute ", bundle: .app) } ?? ""
            return VoiceOutcome(message: String(localized: "Opening a \(length)\(focus.title.lowercased()) workout.", bundle: .app), navigation: .focus(focus, minutes: minutes))

        case .water(let millilitres):
            let store = WaterStore.shared
            store.add(millilitres, on: now)
            let total = store.millilitres(on: now)
            func text(_ value: Double) -> String { value >= 1000 ? VoiceAnswers.litres(value) : "\(Int(value.rounded())) ml" }
            let answer = VoiceAnswer(symbol: "drop.fill", title: "Water today", value: text(total), detail: String(localized: "Added \(text(millilitres)).", bundle: .app),
                                     spoken: VoiceAnswerWords.words(for: language).water(Int(total.rounded())))
            return VoiceOutcome(message: String(localized: "Added \(text(millilitres)) of water. \(text(total)) today.", bundle: .app), undo: { store.add(-millilitres, on: now) }, answer: answer)

        case .weight(let kilograms):
            let model = ProfileViewModel()
            let before = model.profile.weight
            model.profile.weight = kilograms
            _ = model.save()
            let value = kilograms.formatted(.number.precision(.fractionLength(0...1)))
            let change = kilograms - before
            let note = abs(change) < 0.05 ? "" : " \(change > 0 ? "Up" : "Down") \(abs(change).formatted(.number.precision(.fractionLength(0...1)))) kg; your targets follow it."
            return VoiceOutcome(message: String(localized: "Your weight is now \(value) kg.\(note)", bundle: .app), undo: {
                let model = ProfileViewModel()
                model.profile.weight = before
                _ = model.save()
            })

        case .reminder(let kind, let hour, let minute):
            let store = ReminderStore.shared
            guard let before = store.reminders.first(where: { $0.kind == kind }) else { return VoiceOutcome(message: "That reminder isn't available.") }
            var changed = before
            changed.hour = hour
            changed.minute = minute
            changed.isOn = true
            store.update(changed)
            let wasEnabled = store.isEnabled
            if !wasEnabled { Task { await store.setEnabled(true) } }
            return VoiceOutcome(message: String(localized: "\(changed.title) reminder set for \(changed.timeText), every day.", bundle: .app), undo: {
                store.update(before)
                if !wasEnabled { Task { await store.setEnabled(false) } }
            })

        case .regenerate:
            return VoiceOutcome(message: "Building a new meal plan.", navigation: .regenerate)

        case .recipes(let words):
            return VoiceOutcome(message: String(localized: "Looking for recipes with \(words).", bundle: .app), navigation: .recipes(words))

        case .chat(let text):
            guard AIAccountService.shared.offersOnlineAI else {
                return VoiceOutcome(message: "I can't answer that one yet. Try \u{201C}how many calories do I have left\u{201D} or \u{201C}what's for dinner\u{201D}.")
            }
            return VoiceOutcome(message: "Asking Nourlo.", navigation: .chat(text))

        case .several(let plans):
            // Each part runs in order; one undo takes them all back, last first.
            var messages: [String] = []
            var undos: [() -> Void] = []
            var navigation: VoiceNavigation?
            var answer: VoiceAnswer?
            for part in plans where part.hasSomethingToDo {
                let outcome = perform(part, now: now, loggedAt: loggedAt, language: language)
                messages.append(outcome.message)
                if let undo = outcome.undo { undos.append(undo) }
                navigation = navigation ?? outcome.navigation
                answer = answer ?? outcome.answer
            }
            guard !messages.isEmpty else { return VoiceOutcome(message: "Nothing was done.") }
            return VoiceOutcome(message: messages.joined(separator: "\n"),
                                undo: undos.isEmpty ? nil : { undos.reversed().forEach { $0() } },
                                navigation: navigation, answer: answer)
        }
    }
}

extension VoiceWorkoutFocus {
    var title: String {
        switch self {
        case .push: return "Push"
        case .pull: return "Pull"
        case .legs: return "Legs"
        case .upper: return "Upper body"
        case .lower: return "Lower body"
        case .fullBody: return "Full body"
        case .core: return "Core"
        case .pilates: return "Pilates"
        case .hyrox: return "HYROX"
        }
    }
}

extension VoiceScreen {
    var spokenName: String {
        switch self {
        case .home: return "Home"
        case .meals: return "your meal plan"
        case .shop: return "the shop"
        case .train: return "Train"
        case .cart: return "your cart"
        case .checklist: return "your checklist"
        case .profile: return "your profile"
        case .logFood: return "the food logger"
        case .chat: return "the chat"
        case .scan: return "the barcode scanner"
        case .stock: return "My Stock"
        case .insights: return "your insights"
        case .cook: return "Cook with what I have"
        case .recipes: return "recipe import"
        case .reminders: return "your reminders"
        case .progress: return "your training progress"
        case .history: return "your workout history"
        case .voiceSettings: return "voice settings"
        case .programs: return "workout programmes"
        }
    }
}

// MARK: - Amounts

/// Turns a spoken amount into the food's own measure (grams, millilitres or servings).
enum VoiceAmounts {

    /// Typical weight of one piece, in grams, by a word in the food's name.
    /// Used for counts ("2 eggs", "a banana"); matched on singular words.
    static let pieceGrams: [(word: String, grams: Double)] = [
        ("egg", 50), ("banana", 120), ("apple", 180), ("orange", 130), ("pear", 170), ("peach", 150), ("kiwi", 70),
        ("mandarin", 75), ("clementine", 75), ("plum", 65), ("apricot", 35), ("fig", 50), ("date", 8), ("strawberry", 12),
        ("grape", 5), ("cherry", 8), ("avocado", 150), ("tomato", 120), ("potato", 170), ("carrot", 60), ("cucumber", 200),
        ("onion", 110), ("pepper", 150), ("clove", 3), ("mushroom", 18), ("olive", 4), ("almond", 1.2), ("walnut", 5),
        ("cashew", 1.5), ("toast", 30), ("bread", 30), ("bagel", 95), ("croissant", 60), ("muffin", 110), ("donut", 60),
        ("doughnut", 60), ("pancake", 40), ("waffle", 75), ("tortilla", 45), ("wrap", 60), ("pita", 60), ("cookie", 15),
        ("biscuit", 12), ("cracker", 5), ("sausage", 75), ("nugget", 18), ("meatball", 30), ("patty", 110), ("burger", 110),
        ("breast", 170), ("thigh", 110), ("drumstick", 75), ("wing", 35), ("fillet", 150), ("steak", 200), ("chop", 150),
        ("dumpling", 20), ("sushi", 30), ("falafel", 17), ("pizza", 110), ("sandwich", 150), ("bar", 45), ("shrimp", 12), ("prawn", 12),
    ]

    private static let sliceGrams: [(word: String, grams: Double)] = [
        ("pizza", 110), ("cheese", 20), ("cake", 80), ("pie", 120), ("ham", 20), ("turkey", 20), ("salami", 8),
        ("bacon", 12), ("melon", 150), ("watermelon", 280), ("pineapple", 85), ("tomato", 20), ("cucumber", 7), ("lemon", 8),
    ]

    /// The amount to log, in the food's basis, and whether it was estimated
    /// from a typical size instead of said outright.
    static func amount(for phrase: VoiceFoodPhrase, food: NutritionFood) -> (amount: Double, estimated: Bool) {
        let result = rawAmount(for: phrase, food: food)
        let clamped = min(max(result.amount, food.minimumAmount), food.maximumAmount)
        return ((clamped * 100).rounded() / 100, result.estimated || clamped != result.amount)
    }

    private static func rawAmount(for phrase: VoiceFoodPhrase, food: NutritionFood) -> (amount: Double, estimated: Bool) {
        let count = phrase.quantity ?? 1
        // Foods measured in servings (own dishes, menu items) are counted.
        if food.basis == .serving {
            // "200 grams" of one is not 200 servings: one serving, for the person to set.
            if isUnsure(phrase, food: food) { return (1, true) }
            let exact = phrase.unit == nil || phrase.unit == .serving || phrase.unit == .piece
            return (count, !exact)
        }
        let piece = pieceWeight(of: phrase.name, food: food)
        guard let unit = phrase.unit else {
            // No amount at all: one piece, or the usual 100. A bare count: typical pieces.
            guard phrase.quantity != nil else { return (piece ?? food.defaultAmount, true) }
            return (count * (piece ?? food.defaultAmount), true)
        }
        switch unit {
        case .gram: return (count, food.basis != .grams)
        case .kilogram: return (count * 1000, food.basis != .grams)
        case .ounce: return (count * 28.35, food.basis != .grams)
        case .pound: return (count * 453.6, food.basis != .grams)
        // Volumes of a food measured by weight are taken 1 ml ≈ 1 g: an estimate.
        case .millilitre: return (count, food.basis != .millilitres)
        case .litre: return (count * 1000, food.basis != .millilitres)
        case .cup: return (count * 240, true)
        case .tablespoon: return (count * 15, true)
        case .teaspoon: return (count * 5, true)
        case .glass: return (count * 250, true)
        case .bowl: return (count * 300, true)
        case .can: return (count * 330, true)
        case .bottle: return (count * 500, true)
        case .handful: return (count * 30, true)
        case .slice: return (count * (sliceWeight(of: phrase.name) ?? 30), true)
        case .piece: return (count * (piece ?? food.defaultAmount), true)
        case .serving: return (count * food.defaultAmount, true)
        }
    }

    /// The weight of one piece and its name, for counting on the review card:
    /// "2 veggie burgers" → (110 g, "veggie burger"); "3 slices of bread" → (30 g, "slice");
    /// a weighed product whose label gives its slices → (21 g, "slice"). Nil when the food is only weighed.
    static func pieces(for phrase: VoiceFoodPhrase, food: NutritionFood, amount: Double) -> (Double?, String?) {
        guard food.basis != .serving, amount > 0 else { return (nil, nil) }
        let name = pieceLabel(phrase.name)
        if let count = phrase.quantity, count > 0 {
            switch phrase.unit {
            case nil, .piece?:
                if let piece = pieceWeight(of: phrase.name, food: food) ?? food.pieceAmount { return (piece, name) }
            case .slice?: return (amount / count, "slice")
            case .can?: return (amount / count, "can")
            case .bottle?: return (amount / count, "bottle")
            case .glass?: return (amount / count, "glass")
            case .bowl?: return (amount / count, "bowl")
            case .cup?: return (amount / count, "cup")
            case .handful?: return (amount / count, "handful")
            // Spoons are counted too, so "2 tablespoons" of mayo can be stepped one at a time.
            case .tablespoon?: return (amount / count, "tablespoon")
            case .teaspoon?: return (amount / count, "teaspoon")
            default: break
            }
        }
        // Weighed (a photo, "200 g"): counted only when the package says what a piece is.
        if let piece = food.pieceAmount, piece > 0 { return (piece, food.pieceName ?? name) }
        return (nil, nil)
    }

    /// "Veggie burgers" → "veggie burger".
    static func pieceLabel(_ name: String) -> String {
        var words = name.lowercased().split(separator: " ").map(String.init)
        if let last = words.last { words[words.count - 1] = OFFPackage.singular(last) }
        return words.joined(separator: " ")
    }

    /// A weight or volume was said for a food that is counted in servings, so
    /// the amount can't be worked out and must not save by itself.
    static func isUnsure(_ phrase: VoiceFoodPhrase, food: NutritionFood) -> Bool {
        guard food.basis == .serving, let unit = phrase.unit else { return false }
        switch unit {
        case .gram, .kilogram, .ounce, .pound, .millilitre, .litre: return true
        default: return false
        }
    }

    /// Catalogue groups whose foods are never eaten by the piece ("Spices, pepper, black").
    private static let notPieces: Set<String> = ["spice", "seasoning", "sauce", "powder", "juice", "soup", "oil", "beverage", "babyfood"]

    /// The typical weight of one piece, when the piece word is what the food is:
    /// the last word of the spoken name ("boiled eggs"), not a word describing
    /// something else ("almond milk", "potato chips", "apple pie").
    static func pieceWeight(of name: String, food: NutritionFood) -> Double? {
        let lead = Set(IntentSearch.words(food.name.split(separator: ",").first.map(String.init) ?? ""))
        guard lead.isDisjoint(with: notPieces) else { return nil }
        let spoken = IntentSearch.words(name)
        if let head = spoken.last, let grams = pieceGrams.first(where: { $0.word == head })?.grams { return grams }
        // One word that isn't a piece word, for a food named by one ("Egg, whole, raw").
        if spoken.count == 1, lead.count == 1, let word = lead.first {
            return pieceGrams.first { $0.word == word }?.grams
        }
        return nil
    }

    /// The typical weight of one slice: the last word first ("cheese cake" is a cake), then any word.
    private static func sliceWeight(of name: String) -> Double? {
        let spoken = IntentSearch.words(name)
        if let head = spoken.last, let grams = sliceGrams.first(where: { $0.word == head })?.grams { return grams }
        return sliceGrams.first { spoken.contains($0.word) }?.grams
    }
}
