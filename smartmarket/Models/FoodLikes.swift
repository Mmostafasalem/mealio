import Foundation

// MARK: - "What do you like to eat?"
//
// One onboarding screen of big chips (Chicken, Fish, Rice, Salads…, and cuisines) that
// picks many foods at once, so nobody has to walk the whole food list. Each chip is a
// list of catalogue foods, most typical first; the foods a diet rules out drop off, and
// a chip with fewer than two foods left isn't shown. The choices are stored
// (`foodLikes_v1`) and can be changed in Profile › Food & diet › What you like.

struct FoodLike: Identifiable, Hashable {
    enum Kind { case taste, cuisine }

    let id: String
    let title: String
    let symbol: String
    let kind: Kind
    /// Catalogue ids, most typical first.
    let foods: [String]
    /// How many of its foods go on the starting list (eggs: two, not three kinds of the same egg).
    var take: Int { kind == .cuisine ? 6 : (id == "eggs" ? 2 : 4) }
}

enum FoodLikes {
    static let storageKey = "foodLikes_v1"

    static let all: [FoodLike] = tastes + cuisines

    static let tastes: [FoodLike] = [
        FoodLike(id: "chicken", title: "Chicken & turkey", symbol: "bird.fill", kind: .taste,
                 foods: ["chicken-breast", "chicken-thighs", "turkey-breast", "ground-turkey", "chicken-drumsticks", "whole-chicken",
                         "ground-chicken", "chicken-wings", "halal-chicken-breast", "halal-chicken-thighs"]),
        FoodLike(id: "beef", title: "Beef", symbol: "fork.knife", kind: .taste,
                 foods: ["ground-beef", "beef-steak", "stewing-beef", "beef-sirloin-steak", "beef-burgers", "halal-ground-beef"]),
        FoodLike(id: "pork", title: "Pork", symbol: "fork.knife.circle.fill", kind: .taste,
                 foods: ["pork-chops", "pork-tenderloin", "ground-pork", "ham", "bacon", "pork-shoulder"]),
        FoodLike(id: "lamb", title: "Lamb", symbol: "flame.fill", kind: .taste,
                 foods: ["lamb-chops", "ground-lamb", "lamb-leg", "lamb-shoulder", "halal-lamb-mince"]),
        FoodLike(id: "fish", title: "Fish", symbol: "fish.fill", kind: .taste,
                 foods: ["salmon-fillet", "cod-fillet", "canned-tuna", "trout-fillet", "mackerel", "herring", "tuna-steak", "smoked-salmon"]),
        FoodLike(id: "seafood", title: "Seafood", symbol: "water.waves", kind: .taste,
                 foods: ["shrimp", "mussels", "squid", "prawns", "frozen-shrimp", "scallops"]),
        FoodLike(id: "eggs", title: "Eggs", symbol: "oval.fill", kind: .taste,
                 foods: ["eggs-10", "free-range-eggs", "liquid-egg-whites"]),
        FoodLike(id: "dairy", title: "Cheese & yogurt", symbol: "drop.fill", kind: .taste,
                 foods: ["greek-yogurt", "cottage-cheese", "cheddar", "milk-25", "mozzarella", "feta", "kefir", "plain-yogurt", "skyr",
                         "lactose-free-milk", "lactose-free-yogurt", "lactose-free-cheese"]),
        FoodLike(id: "plantDairy", title: "Plant milks & yogurts", symbol: "leaf.circle.fill", kind: .taste,
                 foods: ["oat-milk", "soy-yogurt", "almond-milk", "soy-milk", "coconut-yogurt", "vegan-cheese", "rice-milk"]),
        FoodLike(id: "rice", title: "Rice", symbol: "square.grid.3x3.fill", kind: .taste,
                 foods: ["brown-rice", "basmati-rice", "white-rice", "jasmine-rice", "wild-rice"]),
        FoodLike(id: "pasta", title: "Pasta & noodles", symbol: "line.3.horizontal", kind: .taste,
                 foods: ["spaghetti", "penne", "whole-wheat-spaghetti", "egg-noodles", "rice-noodles", "fusilli", "gluten-free-pasta",
                         "lentil-pasta"]),
        FoodLike(id: "bread", title: "Bread", symbol: "rectangle.roundedtop.fill", kind: .taste,
                 foods: ["whole-grain-bread", "rye-bread", "sourdough-bread", "pita-bread", "tortillas", "gluten-free-bread", "corn-tortillas"]),
        FoodLike(id: "potatoes", title: "Potatoes", symbol: "circle.hexagongrid.fill", kind: .taste,
                 foods: ["potato", "sweet-potato", "baby-potatoes", "red-potatoes"]),
        FoodLike(id: "beans", title: "Beans & lentils", symbol: "circle.grid.2x2.fill", kind: .taste,
                 foods: ["red-lentils", "chickpeas-canned", "black-beans", "white-beans", "green-lentils", "red-kidney-beans", "hummus"]),
        FoodLike(id: "tofu", title: "Tofu & plant proteins", symbol: "leaf.fill", kind: .taste,
                 foods: ["tofu", "firm-tofu", "tempeh", "frozen-edamame", "veggie-burgers", "soy-mince-tvp", "seitan", "falafel"]),
        FoodLike(id: "salads", title: "Salads & greens", symbol: "leaf", kind: .taste,
                 foods: ["lettuce", "spinach", "cucumber", "tomato", "arugula", "cherry-tomatoes", "avocado", "romaine-lettuce", "kale"]),
        FoodLike(id: "roastedVeg", title: "Roasted veg", symbol: "carrot.fill", kind: .taste,
                 foods: ["broccoli", "carrot", "zucchini", "bell-pepper", "cauliflower", "eggplant", "pumpkin", "mushrooms",
                         "butternut-squash", "brussels-sprouts"]),
        FoodLike(id: "fruit", title: "Fruit", symbol: "basket.fill", kind: .taste,
                 foods: ["banana", "apple", "orange", "strawberries", "blueberries", "grapes-green", "pear", "mango", "frozen-berries",
                         "raspberries", "avocado", "lemon"]),
        FoodLike(id: "nuts", title: "Nuts & seeds", symbol: "oval.portrait.fill", kind: .taste,
                 foods: ["almonds", "walnuts", "mixed-nuts", "peanut-butter", "pumpkin-seeds", "chia-seeds", "cashews", "sunflower-seeds"]),
        FoodLike(id: "breakfast", title: "Cereals & oats", symbol: "sunrise.fill", kind: .taste,
                 foods: ["oats", "muesli", "granola", "buckwheat", "cornflakes", "instant-oats", "puffed-rice-cereal"]),
        FoodLike(id: "soups", title: "Soups", symbol: "mug.fill", kind: .taste,
                 foods: ["vegetable-broth", "chicken-broth", "leek", "celery", "canned-tomatoes", "red-lentils", "onion", "carrot", "potato"]),
        FoodLike(id: "spicy", title: "Spicy food", symbol: "flame", kind: .taste,
                 foods: ["chili-pepper", "hot-sauce", "chili-flakes", "curry-powder", "sriracha", "jalapeno", "cayenne-pepper"]),
        FoodLike(id: "sweet", title: "Sweet treats", symbol: "heart.fill", kind: .taste,
                 foods: ["dark-chocolate", "honey", "granola-bars", "ice-cream", "digestive-biscuits", "milk-chocolate", "dates", "jam"]),
        FoodLike(id: "drinks", title: "Coffee & tea", symbol: "cup.and.saucer.fill", kind: .taste,
                 foods: ["ground-coffee", "black-tea", "green-tea", "instant-coffee", "herbal-tea"]),
    ]

    static let cuisines: [FoodLike] = [
        FoodLike(id: "mediterranean", title: "Mediterranean", symbol: "sun.max.fill", kind: .cuisine,
                 foods: ["olive-oil", "tomato", "cucumber", "feta", "chickpeas-canned", "olives", "lemon", "eggplant", "salmon-fillet",
                         "garlic", "hummus", "whole-grain-bread", "bell-pepper"]),
        FoodLike(id: "middleEastern", title: "Middle Eastern", symbol: "moon.stars.fill", kind: .cuisine,
                 foods: ["pita-bread", "hummus", "chickpeas-canned", "tahini", "bulgur", "eggplant", "labneh", "red-lentils", "fresh-parsley",
                         "falafel", "ground-lamb", "halal-lamb-mince", "dates", "za-atar", "pomegranate-molasses", "cucumber", "tomato"]),
        FoodLike(id: "italian", title: "Italian", symbol: "fork.knife", kind: .cuisine,
                 foods: ["spaghetti", "canned-tomatoes", "mozzarella", "parmesan", "olive-oil", "garlic", "penne", "basil", "pesto",
                         "arborio-rice", "tomato-pasta-sauce", "zucchini", "gluten-free-pasta"]),
        FoodLike(id: "asian", title: "East Asian", symbol: "takeoutbag.and.cup.and.straw.fill", kind: .cuisine,
                 foods: ["jasmine-rice", "soy-sauce", "rice-noodles", "ginger", "tofu", "bok-choy", "spring-onion", "sesame-oil",
                         "frozen-edamame", "stir-fry-vegetable-mix", "shrimp", "garlic", "tamari", "napa-cabbage"]),
        FoodLike(id: "indian", title: "Indian", symbol: "sparkles", kind: .cuisine,
                 foods: ["basmati-rice", "red-lentils", "chickpeas-canned", "curry-powder", "garam-masala", "turmeric", "plain-yogurt",
                         "ginger", "coconut-milk", "naan", "paneer", "cumin", "spinach", "onion", "garlic"]),
        FoodLike(id: "mexican", title: "Mexican", symbol: "sun.haze.fill", kind: .cuisine,
                 foods: ["tortillas", "black-beans", "avocado", "corn", "salsa", "lime", "bell-pepper", "ground-beef", "cheddar",
                         "fresh-coriander", "taco-seasoning", "corn-tortillas", "tomato", "white-rice"]),
        FoodLike(id: "easternEuropean", title: "Eastern European", symbol: "snowflake", kind: .cuisine,
                 foods: ["potato", "beet", "cabbage", "rye-bread", "buckwheat", "kefir", "sour-cream-15", "cottage-cheese", "dill",
                         "sauerkraut", "herring", "pickles", "mushrooms", "carrot", "onion"]),
        FoodLike(id: "american", title: "American", symbol: "star.fill", kind: .cuisine,
                 foods: ["ground-beef", "burger-buns", "cheddar", "potato", "eggs-10", "peanut-butter", "corn", "bacon", "chicken-wings",
                         "bbq-sauce", "bagels", "lettuce", "tomato"]),
    ]

    // MARK: What a diet leaves

    /// A chip's foods the diet allows (the plan's rule), in order.
    static func foods(for like: FoodLike, diets: Set<DietaryPreference>) -> [CatalogItem] {
        like.foods.compactMap { CatalogItem.byID[$0] }.filter { FoodChoices.usable($0, diets: diets) }
    }

    /// The chips shown for these diets: those with at least two foods left.
    static func offered(diets: Set<DietaryPreference>) -> [FoodLike] {
        all.filter { foods(for: $0, diets: diets).count >= 2 }
    }

    /// The chips already on when the screen opens, from the diet and goal.
    static func defaults(diets: Set<DietaryPreference>, goal: WeightGoal) -> Set<String> {
        var ids: Set<String> = ["chicken", "fish", "eggs", "dairy", "rice", "potatoes", "salads", "roastedVeg", "fruit", "nuts", "breakfast"]
        switch goal {
        case .lose:     ids.formUnion(["beans"])
        case .maintain: ids.formUnion(["bread", "pasta"])
        case .gain:     ids.formUnion(["bread", "pasta", "beef"])
        }
        if !diets.isDisjoint(with: [.vegan, .vegetarian, .lactoVegetarian, .ovoVegetarian, .flexitarian, .pescatarian]) {
            ids.formUnion(["beans", "tofu"])
        }
        if !diets.isDisjoint(with: [.vegan, .dairyFree, .lactoseFree, .ovoVegetarian]) { ids.insert("plantDairy") }
        if diets.contains(.flexitarian) { ids.remove("chicken") }
        if diets.contains(.mediterranean) { ids.formUnion(["mediterranean", "beans"]) }
        if diets.contains(.highProtein) { ids.formUnion(["beef", "beans"]) }
        if !diets.isDisjoint(with: [.carnivore, .keto, .paleo]) { ids.formUnion(["beef", "seafood"]) }
        if !diets.isDisjoint(with: [.halal, .kosher]) { ids.insert("beans") }
        let offered = Set(offered(diets: diets).map(\.id))
        return ids.intersection(offered)
    }

    /// "Surprise me": a varied handful, different each time (`seed` for tests; `SeededGenerator` is the workouts' one).
    static func surprise(diets: Set<DietaryPreference>, seed: UInt64? = nil) -> Set<String> {
        var generator = SeededGenerator(seed: seed ?? UInt64.random(in: 1...UInt64.max))
        let offered = offered(diets: diets)
        let tastes = offered.filter { $0.kind == .taste }.shuffled(using: &generator)
        let cuisines = offered.filter { $0.kind == .cuisine }.shuffled(using: &generator)
        return Set((tastes.prefix(9) + cuisines.prefix(2)).map(\.id))
    }

    /// Foods of the kinds the person saw and left off (not in any chip they chose), so
    /// the staples that fill the list skip them.
    static func avoidedFoodIDs(likes: Set<String>, diets: Set<DietaryPreference>) -> Set<String> {
        let offered = offered(diets: diets)
        let wanted = Set(offered.filter { likes.contains($0.id) }.flatMap(\.foods))
        let left = offered.filter { $0.kind == .taste && !likes.contains($0.id) }.flatMap(\.foods)
        return Set(left).subtracting(wanted)
    }

    // MARK: Storage

    /// The stored choices; nil when the person never chose (earlier users).
    static func load(defaults: UserDefaults = .standard) -> Set<String>? {
        guard let raw = defaults.stringArray(forKey: storageKey) else { return nil }
        let known = Set(all.map(\.id))
        return Set(raw).intersection(known)
    }

    static func save(_ ids: Set<String>, defaults: UserDefaults = .standard) {
        defaults.set(ids.sorted(), forKey: storageKey)
    }
}
