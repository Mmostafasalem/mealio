import Foundation

// MARK: - Which foods are offered, and the ready-made starting list
//
// "Your foods" (onboarding) and Profile › Favourite foods offer what the person's diet
// allows, with the same rule the meal plan and the weekly groceries use
// (`DietaryPreference.conflicts`). What the diet rules out is not lost: the picker says
// what it hid ("Hidden for your diet: Meat & Poultry, Fish & Seafood") and "Show anyway"
// brings those foods back, marked, to be added on purpose (`DietExceptions`). When a diet
// leaves only plant-based foods in Dairy (vegan, dairy-free), the section becomes
// "Dairy alternatives".
//
// The starting list is what this person most likely buys: the foods behind what they
// said they like (`FoodLikes`), topped up with everyday staples for every part the plan
// gives a food (breakfast grain, fruit, dairy or plant milk, proteins, the plate's carb,
// vegetables, nuts), chosen by diet and goal: 30 to 60 foods with likes, 25 to 40 without.

/// A section of the food picker: a catalogue category, or Dairy shown as "Dairy alternatives".
struct FoodSection: Identifiable, Hashable {
    let category: CatalogCategory
    let items: [CatalogItem]
    /// True when only plant-based foods are left of Dairy.
    let isPlantMilk: Bool

    var id: String { isPlantMilk ? "plantMilk" : category.rawValue }
    var title: String { isPlantMilk ? "Dairy alternatives" : category.displayName }
    var symbol: String { isPlantMilk ? "leaf.circle.fill" : category.symbol }
}

/// What a diet took out of the picker.
struct HiddenFoods: Equatable {
    /// Sections with nothing left to offer, in catalogue order.
    let sections: [CatalogCategory]
    /// Every food the diet rules out.
    let items: [CatalogItem]

    var isEmpty: Bool { items.isEmpty }

    /// "Meat & Poultry, Fish & Seafood" or, when no whole section went, "84 foods".
    var summary: String {
        if sections.isEmpty { return "\(CatalogItem.countText(items.count)) food\(items.count == 1 ? "" : "s")" }
        let inSections = items.filter { sections.contains($0.category) }.count
        let rest = items.count - inSections
        let names = sections.map(\.displayName).joined(separator: ", ")
        return rest > 0 ? "\(names) and \(CatalogItem.countText(rest)) other food\(rest == 1 ? "" : "s")" : names
    }
}

enum FoodChoices {

    /// True when the diet allows the food. A halal diet still offers meat (the person
    /// buys halal meat); pork, alcohol and gelatin are never offered.
    static func offers(_ item: CatalogItem, diets: Set<DietaryPreference>) -> Bool {
        diets.allows(item, owned: true)
    }

    /// Every food the diet allows, in catalogue order.
    static func offeredItems(diets: Set<DietaryPreference>) -> [CatalogItem] {
        diets.isEmpty ? CatalogItem.all : CatalogItem.all.filter { offers($0, diets: diets) }
    }

    /// The sections that still have a food for this diet, in catalogue order. With
    /// `includingHidden` every section and food is there (the hidden ones are marked by the view).
    static func sections(diets: Set<DietaryPreference>, includingHidden: Bool = false) -> [FoodSection] {
        let offered = offeredItems(diets: diets)
        let byCategory = Dictionary(grouping: offered, by: \.category)
        return CatalogCategory.allCases.compactMap { cat in
            let items = byCategory[cat] ?? []
            if includingHidden {
                return FoodSection(category: cat, items: CatalogItem.all.filter { $0.category == cat }, isPlantMilk: false)
            }
            guard !items.isEmpty else { return nil }
            let plantOnly = cat == .dairy && items.allSatisfy { isPlantMilk($0) }
            return FoodSection(category: cat, items: items, isPlantMilk: plantOnly)
        }
    }

    /// What the diet hides: whole sections, and every food.
    static func hidden(diets: Set<DietaryPreference>) -> HiddenFoods {
        guard !diets.isEmpty else { return HiddenFoods(sections: [], items: []) }
        let offered = Set(offeredItems(diets: diets).map(\.id))
        let items = CatalogItem.all.filter { !offered.contains($0.id) }
        let gone = CatalogCategory.allCases.filter { cat in
            !CatalogItem.all.contains { $0.category == cat && offered.contains($0.id) }
        }
        return HiddenFoods(sections: gone, items: items)
    }

    /// A plant-based milk, yogurt, cream, butter or cheese on the dairy shelf.
    static func isPlantMilk(_ item: CatalogItem) -> Bool {
        guard item.category == .dairy else { return false }
        return !DietaryPreference.dairyFree.conflicts(name: item.name, category: item.category.rawValue, allergens: item.contents)
    }

    // MARK: Starting list

    /// The part a food plays in the day, for the starting list.
    enum Role: CaseIterable { case breakfastGrain, fruit, dairy, protein, carb, vegetable, nuts, basics }

    /// Everyday staples per part, most likely first (catalogue ids).
    static let staples: [Role: [String]] = [
        .breakfastGrain: ["oats", "whole-grain-bread", "buckwheat", "rye-bread", "millet", "quinoa"],
        .fruit: ["banana", "apple", "frozen-berries", "orange", "blueberries", "strawberries", "avocado", "raspberries", "pear", "grapes-green"],
        .dairy: ["greek-yogurt", "milk-25", "kefir", "cottage-cheese", "plain-yogurt", "oat-milk", "almond-milk",
                 "lactose-free-milk", "soy-yogurt", "coconut-yogurt"],
        .protein: ["eggs-10", "chicken-breast", "salmon-fillet", "canned-tuna", "red-lentils", "chickpeas-canned",
                   "turkey-breast", "ground-beef", "cod-fillet", "black-beans", "frozen-edamame", "green-lentils",
                   "white-beans", "soybeans", "mackerel", "tofu", "firm-tofu", "tempeh", "halal-chicken-breast",
                   "halal-ground-beef", "shrimp", "trout-fillet", "beef-steak", "chicken-thighs", "ground-turkey"],
        .carb: ["brown-rice", "potato", "spaghetti", "sweet-potato", "basmati-rice", "whole-grain-bread", "quinoa", "buckwheat",
                "whole-wheat-spaghetti", "gluten-free-pasta"],
        .vegetable: ["broccoli", "spinach", "carrot", "tomato", "bell-pepper", "cucumber", "onion", "frozen-veg-mix",
                     "zucchini", "mushrooms", "lettuce", "cauliflower", "green-beans", "kale", "eggplant", "cabbage"],
        .nuts: ["mixed-nuts", "almonds", "walnuts", "peanut-butter", "pumpkin-seeds", "chia-seeds", "sunflower-seeds"],
        .basics: ["olive-oil", "garlic", "cheddar", "butter", "lemon", "canned-tomatoes"],
    ]

    /// How many foods of each part the list starts with, by goal.
    static func counts(for goal: WeightGoal) -> [Role: Int] {
        switch goal {
        case .lose:     return [.breakfastGrain: 2, .fruit: 4, .dairy: 3, .protein: 7, .carb: 2, .vegetable: 8, .nuts: 1, .basics: 3]
        case .maintain: return [.breakfastGrain: 2, .fruit: 4, .dairy: 3, .protein: 6, .carb: 3, .vegetable: 7, .nuts: 2, .basics: 3]
        case .gain:     return [.breakfastGrain: 2, .fruit: 4, .dairy: 3, .protein: 8, .carb: 4, .vegetable: 6, .nuts: 3, .basics: 3]
        }
    }

    /// Lean proteins lead when losing weight; plants lead for a flexitarian.
    private static func proteinOrder(_ goal: WeightGoal, diets: Set<DietaryPreference>) -> [String] {
        var list = staples[.protein] ?? []
        if goal == .lose {
            let lean = ["chicken-breast", "turkey-breast", "cod-fillet", "canned-tuna", "eggs-10", "red-lentils"]
            list = lean + list.filter { !lean.contains($0) }
        }
        if diets.limitsMeat || diets.limitsRedMeat {
            // Plants, eggs and fish before meat (red meat last).
            func rank(_ id: String) -> Int {
                guard let item = CatalogItem.byID[id] else { return 9 }
                switch item.category {
                case .legumes, .frozen, .eggs: return 0
                case .seafood: return 1
                case .meat: return ["ground-beef", "beef-steak", "halal-ground-beef"].contains(id) ? 3 : 2
                default: return 1
                }
            }
            list = list.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
        }
        return list
    }

    /// The fewest foods the list holds; topped up with more staples when a strict diet
    /// leaves fewer.
    static let minimumStarter = 25
    /// With likes: the list is filled to this many, and never passes `maximumWithLikes`.
    static let targetWithLikes = 30
    static let maximumWithLikes = 60

    /// The diet allows it and the plan would use it (a halal list holds no unlabelled meat).
    static func usable(_ item: CatalogItem, diets: Set<DietaryPreference>) -> Bool {
        diets.isEmpty || diets.allows(item)
    }

    /// The ready-made list for this diet and goal, most likely first. Uses the meal
    /// plan's own rule (a halal list holds no unlabelled meat, as the plan wouldn't use it).
    /// With `likes` (ids from `FoodLikes`), the foods behind those choices come first.
    static func starterList(diets: Set<DietaryPreference>, goal: WeightGoal, likes: Set<String>? = nil) -> [CatalogItem] {
        guard let likes, !likes.isEmpty else { return stapleList(diets: diets, goal: goal) }
        let chosen = FoodLikes.offered(diets: diets).filter { likes.contains($0.id) }
        guard !chosen.isEmpty else { return stapleList(diets: diets, goal: goal) }

        // The foods behind each choice, a few from each in turn, so a long list of
        // choices doesn't let the first ones crowd out the rest.
        let perLike = chosen.map { FoodLikes.foods(for: $0, diets: diets) }
        var picked: [CatalogItem] = []
        var seen = Set<String>()
        let rounds = perLike.map(\.count).max() ?? 0
        for round in 0..<rounds {
            for (like, foods) in zip(chosen, perLike) where round < min(foods.count, like.take) && picked.count < maximumWithLikes {
                if seen.insert(foods[round].id).inserted { picked.append(foods[round]) }
            }
        }

        // Every part of the plan still needs a food: staples fill what the likes left
        // out, skipping kinds of food the person didn't choose (no fish for someone who
        // left "Fish" off) unless nothing else can fill the part.
        let avoided = FoodLikes.avoidedFoodIDs(likes: likes, diets: diets)
        let staplesInOrder = stapleList(diets: diets, goal: goal, full: true)
        func role(_ item: CatalogItem) -> String? { FallbackData.planRole(name: item.name, category: item.category.rawValue) }
        for wanted in ["grains", "fruits", "dairy", "vegetables", "nuts"] + ["protein"] {
            let covered = picked.contains { item in
                wanted == "protein" ? ["eggs", "meat", "seafood", "legumes"].contains(role(item) ?? "") : role(item) == wanted
            }
            guard !covered else { continue }
            let fills = staplesInOrder.filter { item in
                !seen.contains(item.id) && (wanted == "protein" ? ["eggs", "meat", "seafood", "legumes"].contains(role(item) ?? "") : role(item) == wanted)
            }
            for item in (fills.filter { !avoided.contains($0.id) } + fills).prefix(wanted == "vegetables" ? 3 : 2)
            where picked.count < maximumWithLikes && seen.insert(item.id).inserted {
                picked.append(item)
            }
        }
        for item in staplesInOrder where picked.count < targetWithLikes && !avoided.contains(item.id) && seen.insert(item.id).inserted {
            picked.append(item)
        }
        for item in staplesInOrder where picked.count < minimumStarter && seen.insert(item.id).inserted {
            picked.append(item)
        }
        // Shown by shelf, the way the sections are.
        let shelf = Dictionary(uniqueKeysWithValues: CatalogCategory.allCases.enumerated().map { ($0.element, $0.offset) })
        return picked.enumerated()
            .sorted { (shelf[$0.element.category] ?? 99, $0.offset) < (shelf[$1.element.category] ?? 99, $1.offset) }
            .map(\.element)
    }

    /// The staples-only list (no likes). `full`: every usable staple, for topping up.
    private static func stapleList(diets: Set<DietaryPreference>, goal: WeightGoal, full: Bool = false) -> [CatalogItem] {
        var picked: [CatalogItem] = []
        var leftovers: [[CatalogItem]] = []
        var counts = counts(for: goal)
        if diets.contains(.highProtein) { counts[.protein, default: 6] += 2 }
        for role in Role.allCases {
            let ids = role == .protein ? proteinOrder(goal, diets: diets) : (staples[role] ?? [])
            let options = ids.compactMap { CatalogItem.byID[$0] }.filter { usable($0, diets: diets) && !picked.contains($0) }
            let n = counts[role] ?? 0
            picked += options.prefix(n)
            leftovers.append(Array(options.dropFirst(n)))
        }
        // A strict diet leaves gaps: more of the other staples, one part at a time.
        var round = 0
        while picked.count < (full ? 200 : minimumStarter), leftovers.contains(where: { !$0.isEmpty }) {
            let i = round % leftovers.count
            if let next = leftovers[i].first {
                leftovers[i].removeFirst()
                if !picked.contains(next) { picked.append(next) }
            }
            round += 1
        }
        // Still short: any food the diet allows that has a part in the plan (the first
        // catalogue's everyday foods before the wider additions).
        if picked.count < minimumStarter {
            for item in CatalogItem.base + CatalogItem.additions where picked.count < minimumStarter && usable(item, diets: diets)
                && !picked.contains(item) && FallbackData.planRole(name: item.name, category: item.category.rawValue) != nil {
                picked.append(item)
            }
        }
        return picked
    }
}

// MARK: - Foods added on purpose

/// Foods the person added although their diet hides them ("Show anyway"). The weekly
/// groceries and the plan treat these as the person's own choice.
enum DietExceptions {
    static let storageKey = "dietExceptions_v1"
    private static var cached: Set<String>?

    static func load() -> Set<String> {
        if let cached { return cached }
        let loaded = Set(UserDefaults.standard.stringArray(forKey: storageKey) ?? [])
        cached = loaded
        return loaded
    }

    static func save(_ ids: Set<String>) {
        cached = ids
        if ids.isEmpty { UserDefaults.standard.removeObject(forKey: storageKey) }
        else { UserDefaults.standard.set(ids.sorted(), forKey: storageKey) }
    }

    static func contains(_ id: String) -> Bool { load().contains(id) }

    /// After stored data was erased or changed underneath (tests, Delete All Data).
    static func reload() { cached = nil }
}

// MARK: - Starred foods

/// Foods the person starred as the ones they buy most. The weekly groceries keep
/// them first when the budget is tight.
enum StarredFoods {
    static let storageKey = "starredFoodIDs_v1"

    static func load() -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: storageKey) ?? [])
    }

    static func save(_ ids: Set<String>) {
        UserDefaults.standard.set(ids.sorted(), forKey: storageKey)
    }
}
