import Foundation

/// A way of eating, a religious rule, an allergy or a health goal. Raw values are stored
/// (`Constants.Storage.selectedDietaryFilters`) and synced, so the ten first ones keep theirs.
nonisolated enum DietaryPreference: String, Codable, CaseIterable, Identifiable {
    // The first ten (stored values must not change).
    case glutenFree      = "gluten_free"
    case lactoseFree     = "lactose_free"
    case vegan           = "vegan"
    case vegetarian      = "vegetarian"
    case keto            = "keto"
    case paleo           = "paleo"
    case nutAllergy      = "nut_allergy"
    case shellfishAllergy = "shellfish_allergy"
    case halal           = "halal"
    case noPork          = "no_pork"
    // Ways of eating
    case pescatarian     = "pescatarian"
    case ovoVegetarian   = "ovo_vegetarian"
    case lactoVegetarian = "lacto_vegetarian"
    case flexitarian     = "flexitarian"
    case mediterranean   = "mediterranean"
    case carnivore       = "carnivore"
    case whole30         = "whole30"
    // Religious
    case kosher          = "kosher"
    case noBeef          = "no_beef"
    case noAlcohol       = "no_alcohol"
    // Health goals
    case lowCarb         = "low_carb"
    case highProtein     = "high_protein"
    case lowFat          = "low_fat"
    case lowSodium       = "low_sodium"
    case lowSugar        = "low_sugar"
    case dash            = "dash"
    // Allergies and intolerances
    case dairyFree       = "dairy_free"
    case eggAllergy      = "egg_allergy"
    case fishAllergy     = "fish_allergy"
    case peanutAllergy   = "peanut_allergy"
    case treeNutAllergy  = "tree_nut_allergy"
    case soyAllergy      = "soy_allergy"
    case sesameAllergy   = "sesame_allergy"
    case wheatAllergy    = "wheat_allergy"
    case lowFODMAP       = "low_fodmap"

    var id: String { rawValue }

    /// The four headings the diet screens use.
    enum Group: String, CaseIterable, Identifiable {
        case eating, religious, allergies, health
        var id: String { rawValue }
        var title: String {
            switch self {
            case .eating: return "Way of eating"
            case .religious: return "Religious"
            case .allergies: return "Allergies and intolerances"
            case .health: return "Health goals"
            }
        }
        var symbol: String {
            switch self {
            case .eating: return "fork.knife"
            case .religious: return "moon.stars.fill"
            case .allergies: return "exclamationmark.triangle.fill"
            case .health: return "heart.fill"
            }
        }
        /// The group's choices, in the order they are shown.
        var preferences: [DietaryPreference] {
            switch self {
            case .eating: return [.vegetarian, .vegan, .pescatarian, .flexitarian, .lactoVegetarian, .ovoVegetarian,
                                  .mediterranean, .keto, .paleo, .whole30, .carnivore]
            case .religious: return [.halal, .kosher, .noPork, .noBeef, .noAlcohol]
            case .allergies: return [.glutenFree, .wheatAllergy, .lactoseFree, .dairyFree, .eggAllergy, .nutAllergy, .peanutAllergy,
                                     .treeNutAllergy, .fishAllergy, .shellfishAllergy, .soyAllergy, .sesameAllergy, .lowFODMAP]
            case .health: return [.highProtein, .lowCarb, .lowFat, .lowSugar, .lowSodium, .dash]
            }
        }
    }

    var group: Group { Group.allCases.first { $0.preferences.contains(self) } ?? .eating }

    /// Allergies are checked strictly, and adding a food they rule out asks first.
    var isAllergy: Bool {
        switch self {
        case .nutAllergy, .shellfishAllergy, .eggAllergy, .fishAllergy, .peanutAllergy, .treeNutAllergy,
             .soyAllergy, .sesameAllergy, .wheatAllergy, .glutenFree, .dairyFree:
            return true
        default: return false
        }
    }

    var displayName: String {
        switch self {
        case .glutenFree:       return "Gluten-free (coeliac)"
        case .lactoseFree:      return "Lactose-free"
        case .vegan:            return "Vegan"
        case .vegetarian:       return "Vegetarian"
        case .keto:             return "Keto"
        case .paleo:            return "Paleo"
        case .nutAllergy:       return "Nut allergy"
        case .shellfishAllergy: return "Shellfish allergy"
        case .halal:            return "Halal"
        case .noPork:           return "No pork"
        case .pescatarian:      return "Pescatarian"
        case .ovoVegetarian:    return "Ovo-vegetarian"
        case .lactoVegetarian:  return "Lacto-vegetarian"
        case .flexitarian:      return "Flexitarian"
        case .mediterranean:    return "Mediterranean"
        case .carnivore:        return "Carnivore"
        case .whole30:          return "Whole30"
        case .kosher:           return "Kosher"
        case .noBeef:           return "No beef"
        case .noAlcohol:        return "No alcohol"
        case .lowCarb:          return "Low-carb"
        case .highProtein:      return "High-protein"
        case .lowFat:           return "Low-fat"
        case .lowSodium:        return "Low-salt"
        case .lowSugar:         return "Low-sugar"
        case .dash:             return "DASH"
        case .dairyFree:        return "Dairy-free"
        case .eggAllergy:       return "Egg allergy"
        case .fishAllergy:      return "Fish allergy"
        case .peanutAllergy:    return "Peanut allergy"
        case .treeNutAllergy:   return "Tree nut allergy"
        case .soyAllergy:       return "Soy allergy"
        case .sesameAllergy:    return "Sesame allergy"
        case .wheatAllergy:     return "Wheat allergy"
        case .lowFODMAP:        return "Low-FODMAP"
        }
    }

    /// One plain line under the name: what it leaves out or changes.
    var summary: String {
        switch self {
        case .glutenFree:       return "No wheat, rye, barley or oats, and nothing made from them."
        case .lactoseFree:      return "No ordinary dairy. Lactose-free dairy and plant-based alternatives are fine."
        case .vegan:            return "No meat, fish, eggs, dairy or honey."
        case .vegetarian:       return "No meat or fish. Eggs and dairy are fine."
        case .keto:             return "Very low carb: no grains, sugar, potatoes or most fruit. Fat makes up most calories."
        case .paleo:            return "No grains, beans, dairy or white potatoes."
        case .nutAllergy:       return "No peanuts or tree nuts, and nothing that often contains them."
        case .shellfishAllergy: return "No prawns, crab, lobster, mussels, squid or other shellfish, and nothing made with them. Fish stays."
        case .halal:            return "No pork or alcohol. Meat is suggested only when it is labelled halal."
        case .noPork:           return "No pork, bacon, ham or pork sausages."
        case .pescatarian:      return "No meat or poultry. Fish, eggs and dairy are fine."
        case .ovoVegetarian:    return "No meat, fish or dairy. Eggs are fine."
        case .lactoVegetarian:  return "No meat, fish or eggs. Dairy is fine."
        case .flexitarian:      return "Mostly plants. Meat shows up in your plan only now and then."
        case .mediterranean:    return "Vegetables, beans, fish and olive oil first. No processed meat or sweets, little red meat."
        case .carnivore:        return "Meat, fish, eggs and dairy only."
        case .whole30:          return "No grains, beans, dairy, added sugar or alcohol."
        case .kosher:           return "No pork, shellfish or rabbit, and meat and dairy never share a meal. Meat is suggested only when labelled kosher."
        case .noBeef:           return "No beef or veal."
        case .noAlcohol:        return "No beer, wine or spirits."
        case .lowCarb:          return "No sugar, sweets, white bread, pasta or potatoes. Whole grains stay; carbs are about a quarter of calories."
        case .highProtein:      return "More protein in your targets and more protein foods on your list."
        case .lowFat:           return "No fried food, fatty meat, butter, cream or pastries. Fat is about a fifth of calories."
        case .lowSodium:        return "No cured meat, pickles, salty snacks, stock cubes or salty sauces."
        case .lowSugar:         return "No sugar, sweets, sugary drinks, juice or dried fruit. Suits a diabetic-friendly way of eating; follow your own care plan."
        case .dash:             return "For blood pressure: low salt, no sweets or fatty meat, little butter and cream."
        case .dairyFree:        return "No milk, cheese, butter, yogurt or cream at all. Plant-based alternatives are fine."
        case .eggAllergy:       return "No eggs, and nothing usually made with them (mayonnaise, cakes, fresh pasta)."
        case .fishAllergy:      return "No fish, and no sauces made from it."
        case .peanutAllergy:    return "No peanuts or peanut butter, and no nut mixes."
        case .treeNutAllergy:   return "No almonds, walnuts, cashews, hazelnuts or other tree nuts. Peanuts stay."
        case .soyAllergy:       return "No soy, tofu, tempeh, soy sauce or miso."
        case .sesameAllergy:    return "No sesame, tahini, hummus or halva."
        case .wheatAllergy:     return "No wheat or anything made from it. Plain oats, rye and barley stay."
        case .lowFODMAP:        return "Leaves out common triggers: onion, garlic, wheat, beans, some fruit and ordinary milk. A careful first list, not a medical plan."
        }
    }

    var sfSymbol: String {
        switch self {
        case .glutenFree:       return "xmark.circle"
        case .lactoseFree:      return "drop.fill"
        case .vegan:            return "leaf.fill"
        case .vegetarian:       return "leaf"
        case .keto:             return "bolt.fill"
        case .paleo:            return "fossil.shell.fill"
        case .nutAllergy:       return "exclamationmark.triangle.fill"
        case .shellfishAllergy: return "exclamationmark.triangle"
        case .halal:            return "moon.fill"
        case .noPork:           return "nosign"
        case .pescatarian:      return "fish.fill"
        case .ovoVegetarian:    return "oval.fill"
        case .lactoVegetarian:  return "mug.fill"
        case .flexitarian:      return "leaf.arrow.triangle.circlepath"
        case .mediterranean:    return "sun.max.fill"
        case .carnivore:        return "fork.knife"
        case .whole30:          return "30.circle.fill"
        case .kosher:           return "checkmark.seal.fill"
        case .noBeef:           return "nosign"
        case .noAlcohol:        return "wineglass"
        case .lowCarb:          return "arrow.down.circle.fill"
        case .highProtein:      return "dumbbell.fill"
        case .lowFat:           return "scalemass.fill"
        case .lowSodium:        return "minus.circle.fill"
        case .lowSugar:         return "cube.fill"
        case .dash:             return "heart.fill"
        case .dairyFree:        return "drop"
        case .eggAllergy, .fishAllergy, .peanutAllergy, .treeNutAllergy, .soyAllergy, .sesameAllergy, .wheatAllergy:
            return "exclamationmark.triangle.fill"
        case .lowFODMAP:        return "cross.case.fill"
        }
    }

    // MARK: Choices that can't go together

    /// Only one of these at a time: each says which animal foods are eaten.
    private static let baseDiets: Set<DietaryPreference> =
        [.vegan, .vegetarian, .ovoVegetarian, .lactoVegetarian, .pescatarian, .flexitarian, .carnivore]

    /// Choosing this turns these off: they contradict it (vegan and pescatarian, keto and
    /// low-fat). Allergies never turn each other off: a nut allergy with a peanut allergy,
    /// or gluten-free with a wheat allergy, simply keeps both rules.
    var incompatible: Set<DietaryPreference> {
        var out: Set<DietaryPreference> = []
        if Self.baseDiets.contains(self) { out.formUnion(Self.baseDiets) }
        switch self {
        case .carnivore:      out.formUnion([.mediterranean, .dash, .lowFat, .paleo, .whole30, .lowCarb])
        case .mediterranean, .dash, .paleo, .whole30: out.insert(.carnivore)
        case .keto:           out.formUnion([.lowCarb, .lowFat])
        case .lowCarb:        out.formUnion([.keto, .lowFat, .carnivore])
        case .lowFat:         out.formUnion([.keto, .lowCarb, .carnivore])
        default: break
        }
        out.remove(self)
        return out
    }
}

// MARK: - Persistence
extension Set where Element == DietaryPreference {
    static func load() -> Set<DietaryPreference> {
        guard let raw = UserDefaults.standard.stringArray(forKey: Constants.Storage.selectedDietaryFilters) else {
            return []
        }
        return decoded(raw)
    }

    /// Stored raw values as diets. Unknown values (from a newer version) are dropped, and
    /// a saved set that holds two choices that can't go together keeps the stricter one
    /// (an earlier version let vegan and vegetarian be on together: vegan stays).
    static func decoded(_ raw: [String]) -> Set<DietaryPreference> {
        let stored = Set(raw.compactMap { DietaryPreference(rawValue: $0) })
        let strictFirst: [DietaryPreference] = [.vegan, .ovoVegetarian, .lactoVegetarian, .vegetarian, .pescatarian, .carnivore, .flexitarian]
        var out: Set<DietaryPreference> = []
        for pref in strictFirst + DietaryPreference.allCases.filter({ !strictFirst.contains($0) })
        where stored.contains(pref) && out.isDisjoint(with: pref.incompatible) {
            out.insert(pref)
        }
        return out
    }

    func save() {
        let raw = map(\.rawValue).sorted()
        UserDefaults.standard.set(raw, forKey: Constants.Storage.selectedDietaryFilters)
    }

    /// Turns `pref` on or off; turning it on turns off what can't go with it.
    mutating func toggle(_ pref: DietaryPreference) {
        if contains(pref) { remove(pref); return }
        subtract(pref.incompatible)
        insert(pref)
    }

    /// In the screens' order (group by group), for lists and summaries.
    var ordered: [DietaryPreference] {
        DietaryPreference.Group.allCases.flatMap(\.preferences).filter(contains)
    }

    /// The plan uses meat sparingly (flexitarian), or red meat sparingly (Mediterranean, DASH).
    var limitsMeat: Bool { contains(.flexitarian) }
    var limitsRedMeat: Bool { contains(.mediterranean) || contains(.dash) }
}

// MARK: - Conflict check (the one diet rule)
nonisolated extension DietaryPreference {
    /// Whether this diet rules a food out, from the food's name, its shop category and any
    /// ingredient words known for it (`CatalogItem.contents`). Diets match whole words, so
    /// buckwheat isn't wheat, eggplant isn't egg and a pear isn't a pea. False alarms are
    /// acceptable for allergies; a missed conflict is not, so anything ambiguous counts.
    /// `owned`: the food is the person's own (cart or stock), so their choice of meat is
    /// trusted under halal and kosher.
    func conflicts(name: String, category: String = "", allergens: [String] = [], owned: Bool = false) -> Bool {
        FoodText(name: name, category: category, allergens: allergens).conflicts(with: self, owned: owned)
    }
}

/// A food's words, read once, with the questions every diet rule asks.
nonisolated private struct FoodText {
    let text: String
    let tokens: Set<String>
    /// The name and ingredient words without the shop category ("nuts" on the shelf isn't in the food).
    let nameTokens: Set<String>
    /// The same as text, without the shop category.
    let nameText: String
    /// The name alone, folded ("soy" and "milk" in the ingredients don't make a soy milk).
    let plainName: String
    let cat: String
    private typealias K = DietKeywords

    init(name: String, category: String, allergens: [String]) {
        func folded(_ parts: [String]) -> String {
            var out = parts.joined(separator: " ").lowercased().folding(options: .diacriticInsensitive, locale: nil)
                .replacingOccurrences(of: "\u{2019}", with: "'")
            // Names whose words mislead: a cherry tomato isn't a cherry, a rice cake isn't a cake.
            for (phrase, plain) in K.misleading { out = out.replacingOccurrences(of: phrase, with: plain) }
            return out
        }
        func words(_ text: String) -> Set<String> { Set(text.components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty }) }
        text = folded([name, category] + allergens)
        tokens = words(text)
        nameText = folded([name] + allergens)
        nameTokens = words(nameText)
        plainName = folded([name])
        cat = category.lowercased()
    }

    /// Whole words (plurals count); a phrase with a space or hyphen matches as written.
    func has(_ words: [String]) -> Bool {
        words.contains { k in
            if k.contains(where: { !$0.isLetter }) { return text.contains(k) }
            if K.stems.contains(k) { return tokens.contains { $0.hasPrefix(k) } }
            return tokens.contains(k) || tokens.contains(k + "s") || tokens.contains(k + "es")
        }
    }
    /// Letters anywhere in the text (the two first allergies are this strict).
    func anywhere(_ words: [String]) -> Bool { words.contains { text.contains($0) } }
    /// Letters anywhere in the name and ingredients (not the shop category: "seafood" on the shelf isn't shellfish).
    func anywhereNamed(_ words: [String]) -> Bool { words.contains { nameText.contains($0) } }
    /// Whole words of the name and ingredients only (not the shop category).
    func named(_ words: [String]) -> Bool {
        words.contains { k in
            if k.contains(where: { !$0.isLetter }) { return nameText.contains(k) }
            if K.stems.contains(k) { return nameTokens.contains { $0.hasPrefix(k) } }
            return nameTokens.contains(k) || nameTokens.contains(k + "s") || nameTokens.contains(k + "es")
        }
    }
    func inCategory(_ list: [String]) -> Bool { list.contains(cat) }

    // MARK: What the food is

    var greenBeans: Bool { tokens.contains("green") && (tokens.contains("beans") || tokens.contains("bean")) }
    /// Sold as made without animal products: "Vegan Sausages", "Veggie Burgers".
    var meatless: Bool { has(["vegan", "veggie", "vegetarian", "meatless", "plant-based", "meat-free", "tvp", "soy mince", "seitan"]) }
    /// A plant milk, yogurt, cream or cheese (sold next to dairy, contains none).
    var plantDairy: Bool {
        if has(["vegan", "plant-based", "dairy-free"]) { return true }
        // "Oat milk", "coconut yogurt": the plant and the product side by side in the name.
        // Whole words: goat milk isn't oat milk.
        let padded = " " + plainName
        return K.plantSources.contains { source in
            K.plantProducts.contains { padded.contains(" " + source + " " + $0) }
        }
    }
    /// Nut and seed butters, butter beans and cream of tartar aren't dairy.
    var notReallyDairy: Bool {
        (tokens.contains("butter") && has(["peanut", "almond", "cashew", "nut", "seed", "bean", "cocoa", "apple"]))
            || (tokens.contains("cream") && tokens.contains("tartar"))
    }
    /// Dried fruit ("dried" on a herb or a mushroom isn't).
    var driedFruit: Bool {
        tokens.contains("dried") && (inCategory(["fruits", "fruit", "snacks"]) || has(["fruit", "mango", "apricot", "fig", "cranberr", "apple"]))
    }
    /// "Burger Buns" and "Hot Dog Buns" are bread.
    private var buns: Bool { has(["bun"]) }
    var dairy: Bool {
        if plantDairy { return false }
        if cat == "dairy" { return true }
        if notReallyDairy && !has(K.dairy.filter { $0 != "butter" && $0 != "cream" }) { return false }
        return has(K.dairy) || (tokens.contains("chocolate") && !tokens.contains("dark") && !text.contains("baking chocolate"))
    }
    /// Ordinary dairy with its lactose (not labelled lactose-free).
    var lactose: Bool { dairy && !has(["lactose-free", "lactose free"]) }
    var egg: Bool {
        if has(["vegan"]) { return false }
        return cat == "eggs" || has(K.eggs)
    }
    /// Egg, or something usually made with it (cakes, fresh pasta, mayonnaise).
    var eggAny: Bool { !has(["vegan"]) && (egg || has(K.eggsHidden)) }
    /// Pork, or a cured meat that is pork unless the label says otherwise.
    var pork: Bool {
        if meatless || buns { return false }
        if has(K.pork) { return true }
        return has(K.usuallyPork) && !has(["chicken", "turkey", "beef", "lamb", "veal", "halal", "kosher", "fish", "salmon"])
    }
    var beef: Bool {
        if meatless || buns || inCategory(["seafood", "fish"]) { return false }
        if has(["beef", "veal", "brisket", "ribeye", "pastrami", "bolognese", "tallow", "oxtail"]) { return true }
        return has(["steak", "burger"]) && !has(K.fish + ["chicken", "turkey", "lamb", "pork"])
    }
    var redMeat: Bool { pork || beef || (!meatless && has(["lamb", "mutton", "venison", "goat", "rabbit"])) }
    /// Meat and poultry (not fish).
    var meat: Bool {
        if meatless || buns { return false }
        if inCategory(["meat", "poultry"]) || pork { return true }
        if inCategory(["seafood", "fish"]) { return false }
        // A tuna steak or a salmon burger is fish.
        if has(K.fish) || shellfish { return has(K.landAnimals) }
        return has(K.meat)
    }
    var shellfish: Bool { named(K.shellfish) }
    var fish: Bool { has(K.fish) || inCategory(["fish", "seafood"]) }
    var animalFlesh: Bool { meat || fish || shellfish || has(["gelatin"]) }
    var alcohol: Bool {
        if has(["vinegar"]) { return false }
        return has(K.alcohol)
    }
    var processedMeat: Bool { !meatless && has(K.processedMeat) }
    var gluten: Bool {
        if has(["gluten-free", "gluten free"]) { return false }
        return glutenous(oats: true)
    }
    /// Wheat, rye, barley (and oats when `oats`), or made from them.
    func glutenous(oats: Bool) -> Bool {
        if has(["gluten-free", "gluten free"]) { return false }
        let words = oats ? K.gluten : K.gluten.filter { !["oat", "oatmeal", "oatcake"].contains($0) }
        if cat == "baking" {
            // Sugar, cocoa and raising agents hold no gluten; flour does unless it is a gluten-free one.
            if tokens.contains("flour") || tokens.contains("starch") { return !has(K.glutenFreeFlours) || has(["wheat", "rye", "spelt"]) }
            return has(words.filter { $0 != "flour" } + ["mix", "custard", "marzipan"])
        }
        return has(words) || inCategory(["bread", "bakery", "pasta"]) || (cat == "grains" && !has(K.glutenFreeGrains))
    }
    var legume: Bool { has(K.legumes) && !greenBeans }
    /// Peas in the pod and fresh green peas are vegetables to Whole30.
    private var greenPeas: Bool { has(["snap", "snow peas", "fresh peas", "frozen peas", "green peas"]) }
    /// Confectionery, sweet bakes, ice cream and sugary fizzy drinks.
    var treat: Bool {
        if sugarFreeLabel { return false }
        if tokens.contains("chocolate") && tokens.contains("dark") && !has(["cookie", "cake", "spread"]) { return false }
        return has(K.treats)
    }
    var sweetener: Bool { !sugarFreeLabel && has(K.sweeteners) }
    /// Sweet without being a sweet: juice, dried fruit, sweet sauces, sweetened dairy and cereals.
    var sugaryFood: Bool { !sugarFreeLabel && (has(K.sugaryFoods) || driedFruit) }
    var sugarFreeLabel: Bool { has(["no-sugar", "no sugar", "sugar-free", "sugarless", "unsweetened", "diet"]) }
    var wholeGrain: Bool { has(K.wholeGrains) }
    var starchy: Bool {
        if has(["cauliflower rice", "almond flour", "coconut flour", "chickpea flour", "lentil pasta", "chickpea pasta"]) { return false }
        if has(K.potato) { return true }
        // "Rice" in rice milk or rice vinegar isn't a plate of rice.
        let named = !inCategory(["dairy", "condiments", "beverages", "oils", "spices"]) && has(K.starches)
        return (named || inCategory(["bread", "bakery", "pasta", "grains", "rice"])) && !wholeGrain
    }
    var salty: Bool {
        if has(["low sodium", "low-sodium", "no salt", "unsalted", "reduced salt", "without salt"]) { return false }
        if cat == "spices" { return has(["salt", "seasoning", "rub", "za'atar"]) }
        return processedMeat || has(K.salty)
    }
    var fatty: Bool {
        if has(["low-fat", "low fat", "light", "skimmed", "fat-free", "lean"]) { return false }
        if has(K.fatty) { return true }
        if (tokens.contains("butter") || tokens.contains("cream")) && !notReallyDairy { return true }
        // Cheese is fatty unless it is a curd cheese.
        return dairy && has(K.cheese) && !has(["cottage", "quark", "curd", "ricotta"])
    }

    // MARK: The rules

    func conflicts(with diet: DietaryPreference, owned: Bool) -> Bool {
        switch diet {
        case .nutAllergy:
            // Peanuts and tree nuts, the whole nuts and seeds shelf, and sweets, bars and bakes that often hold nuts.
            if conflicts(with: .peanutAllergy, owned: owned) || conflicts(with: .treeNutAllergy, owned: owned) { return true }
            if named(K.nuts) || inCategory(["nuts", "bakery"]) { return true }
            return inCategory(["snacks"]) && has(["chocolate", "bar", "mix", "granola", "muesli", "cereal", "biscuit", "cookie", "cake",
                                                  "brownie", "wafer", "nougat", "praline", "turkish delight", "halva", "shortbread"])
        case .treeNutAllergy:
            if named(K.treeNuts) { return true }
            // The nuts shelf, unless it is plainly peanuts or seeds.
            return cat == "nuts" && !(has(["peanut", "seed", "linseed", "coconut", "psyllium"]) && !has(["mix", "mixed", "trail"]))
        case .peanutAllergy:
            return has(K.peanuts)
        case .shellfishAllergy:
            // Prawns, crab, mussels, squid… and anything sold as mixed seafood; plain fish is fine.
            return anywhereNamed(K.shellfish) || named(K.shellfishHidden)
        case .fishAllergy:
            // Fish, and what is made from it; prawns and mussels are shellfish (their own allergy).
            return named(K.fish) || named(K.fishHidden) || (inCategory(["seafood", "fish"]) && !shellfish)
        case .eggAllergy:
            return eggAny
        case .soyAllergy:
            return has(K.soy)
        case .sesameAllergy:
            return has(K.sesame)
        case .glutenFree:
            return gluten
        case .wheatAllergy:
            if has(["gluten-free", "gluten free"]) { return false }
            // Plain oats, rye and barley hold no wheat; bread and bakes made from them usually do.
            if !inCategory(["bread", "bakery", "snacks", "baking"]) && has(["oat", "oats", "rye", "barley"])
                && !has(["wheat", "cereal", "granola", "muesli", "biscuit", "bar", "cookie", "bread", "cracker"]) { return false }
            if cat == "baking" && has(["rye flour", "oat flour"]) { return false }
            return gluten
        case .lactoseFree:
            return lactose
        case .dairyFree:
            return dairy
        case .vegetarian:
            return animalFlesh
        case .lactoVegetarian:
            return animalFlesh || eggAny
        case .ovoVegetarian:
            return animalFlesh || dairy
        case .vegan:
            return animalFlesh || dairy || eggAny || has(["honey"]) || cat == "bakery"
        case .pescatarian:
            return meat || has(["gelatin"])
        case .flexitarian, .highProtein:
            return false
        case .mediterranean:
            return processedMeat || treat || has(["lard", "shortening", "tallow", "margarine"])
        case .carnivore:
            return !animalOnly
        case .keto:
            if treat || sweetener || sugaryFood { return true }
            // Tofu and tempeh are low in carbs, whatever shelf they are on.
            if has(["tofu", "tempeh"]) { return false }
            return (has(K.highCarb + K.gluten + K.starchyVeg) && !greenBeans)
                || inCategory(["grains", "pasta", "bread", "bakery", "rice", "legumes", "baking"])
                || (["fruit", "fruits"].contains(cat) && !has(K.ketoFruit))
        case .lowCarb:
            return treat || sweetener || sugaryFood || starchy
        case .paleo:
            // Sweet potatoes are paleo; grains, beans, dairy and white potatoes aren't.
            if has(["sweet potato", "sweet potatoes"]) && !has(["fries"]) { return false }
            return (has(K.gluten + K.glutenFreeGrains + K.legumes + K.dairy) && !(greenBeans && !has(K.gluten + K.dairy)))
                || inCategory(["grains", "pasta", "bread", "bakery", "rice", "legumes", "dairy", "baking"])
        case .whole30:
            if has(["ghee"]) { return false }
            if treat || sweetener || alcohol || (legume && !greenPeas) || has(["stevia", "xylitol", "soy sauce", "tamari"]) { return true }
            if has(K.gluten + K.grainWords) || inCategory(["grains", "pasta", "bread", "bakery", "rice", "legumes", "baking", "snacks"]) { return true }
            // Unsweetened nut and coconut milks are fine; everything else from the dairy shelf isn't.
            if cat == "dairy" { return !(plantDairy && has(["almond", "coconut", "cashew", "hazelnut"]) && has(["milk", "drink"])) }
            return dairy
        case .halal:
            // Pork and alcohol are never halal; other meat is only safe when labelled.
            if pork || alcohol || has(["gelatin", "non-alcoholic"]) { return true }
            // Unlabelled meat isn't suggested; meat the person bought themselves is their call.
            if owned || inCategory(["seafood", "fish"]) { return false }
            return meat && !text.contains("halal")
        case .kosher:
            if pork || shellfish || has(K.notKosher + ["gelatin"]) { return true }
            // Meat and milk in one food (a lasagne, a cheeseburger).
            if meat && dairy { return true }
            if owned || inCategory(["seafood", "fish"]) { return false }
            return meat && !text.contains("kosher")
        case .noPork:
            return pork || has(["gelatin"])
        case .noBeef:
            return beef
        case .noAlcohol:
            return alcohol && !has(["non-alcoholic"])
        case .lowFat:
            return fatty
        case .lowSodium:
            return salty
        case .lowSugar:
            return treat || sweetener || sugaryFood
        case .dash:
            return salty || treat || (has(["lard", "shortening", "tallow", "butter", "ghee", "cream"]) && !plantDairy && !notReallyDairy)
        case .lowFODMAP:
            return highFODMAP
        }
    }

    /// Meat, fish, eggs and dairy, animal fats, salt, water and broth; nothing from plants.
    private var animalOnly: Bool {
        // Bakes, ready meals, sweets and anything with flour are made from plants too (a croissant's butter doesn't make it animal food).
        let made = ["breaded", "nugget", "finger", "patty", "ring", "curry", "lasagne", "lasagna", "paella", "burrito", "dumpling",
                    "stick", "salad", "pastry", "soup", "sauce", "seasoning", "pizza", "ravioli", "stew", "chili", "spring roll",
                    "chocolate", "fruit", "vanilla", "pudding", "snack bar", "rice", "ice cream", "sorbet", "substitute",
                    "croissant", "brioche", "scone", "danish", "cinnamon", "cookie", "biscuit", "cake", "baklava", "garlic bread",
                    "kibinai", "dough"]
        let flour = K.gluten.filter { !["burger", "sausage", "hot dog", "frankfurter", "luncheon"].contains($0) }
        if has(made) || has(flour) || treat || sweetener || sugaryFood || has(["condensed"]) { return false }
        if has(["water"]) && cat == "beverages" && !has(["coconut", "flavoured", "tonic"]) { return true }
        if tokens.contains("salt") && !has(["sticks", "crisps", "nuts", "peanuts"]) { return true }
        if has(["lard", "tallow", "ghee", "duck fat"]) || (tokens.contains("butter") && dairy) { return true }
        if meatless || plantDairy { return false }
        if inCategory(["meat", "poultry", "fish", "seafood", "eggs", "dairy"]) { return true }
        // Frozen and tinned meat and fish, and foods with no shop category (My Stock): by their words.
        guard inCategory(["", "frozen", "canned"]) else { return false }
        return has(K.meat + K.pork + K.usuallyPork + K.fish + K.shellfish + ["egg"]) || (cat.isEmpty && dairy)
    }

    private var highFODMAP: Bool {
        if has(K.fodmap) || driedFruit { return true }
        // Wheat, rye and barley (not gluten-free bakes, oats, rice, corn or quinoa).
        if glutenous(oats: false) { return true }
        // Beans, lentils and peas; firm tofu and tempeh are fine, peanuts too.
        if tokens.contains("tofu") { return tokens.contains("silken") }
        if tokens.contains("tempeh") { return false }
        if cat == "legumes" || (has(K.legumes.filter { $0 != "peanut" }) && !greenBeans) { return true }
        // Sweetcorn (corn flour, tortillas, grits and popcorn are fine).
        if tokens.contains("corn") && !has(["tortilla", "oil", "flour", "grits", "puff", "flakes", "starch", "roasted"]) { return true }
        // Ordinary milk, yogurt and soft cheese; hard cheese and lactose-free are fine.
        if has(["lactose-free", "lactose free"]) { return false }
        if plantDairy { return has(["soy", "soya", "oat", "pea", "cashew"]) }
        if dairy {
            let hard = ["cheddar", "parmesan", "gouda", "edam", "emmental", "gruyere", "pecorino", "manchego", "mozzarella", "brie",
                        "camembert", "feta", "halloumi", "dziugas", "tilsit", "provolone", "butter", "ghee"]
            return !has(hard)
        }
        return false
    }
}

/// The word lists behind the rules.
nonisolated private enum DietKeywords {
    /// Words that match as the start of a word ("berr" is berry and berries).
    static let stems: Set<String> = ["berr", "strawberr", "raspberr", "blackberr", "anchov", "cherr", "cranberr"]
    /// Phrases rewritten before matching, so their words don't trip a rule meant for something else.
    static let misleading: [(String, String)] = [
        ("cherry tomato", "small tomato"), ("plum tomato", "long tomato"), ("sugar snap", "snap"),
        ("rice cake", "rice round"), ("fish cake", "fish patty"), ("crab cake", "crab patty"),
        ("lamb's lettuce", "cornsalad"), ("lambs lettuce", "cornsalad"), ("oyster mushroom", "pleurotus mushroom"),
        ("cream of tartar", "tartaric raising agent"), ("wheat biscuits cereal", "shredded wheat cereal"),
        ("sushi rice", "short-grain rice"), ("lasagna sheets", "pasta sheets"), ("lasagne sheets", "pasta sheets"),
        ("water chestnut", "water caltrop"), ("butter beans", "lima beans"), ("butter bean", "lima bean"),
    ]
    static let plantSources = ["oat", "almond", "soy", "soya", "rice", "coconut", "cashew", "hazelnut", "pea"]
    static let plantProducts = ["milk", "yogurt", "yoghurt", "drink", "cream"]
    static let landAnimals = ["chicken", "turkey", "beef", "lamb", "duck", "veal", "pork", "goose", "venison", "rabbit", "mutton",
                              "bacon", "ham", "salami", "sausage", "chorizo", "meat"]
    static let glutenFreeFlours = ["rice", "corn", "chickpea", "coconut", "buckwheat", "almond", "potato", "tapioca", "cornstarch"]

    static let nuts = ["nut", "almond", "peanut", "cashew", "pistachio", "pecan", "hazelnut",
                       "macadamia", "praline", "marzipan", "pesto", "muesli", "granola", "nutella", "baklava", "trail mix", "bombay mix"]
    static let treeNuts = ["almond", "walnut", "cashew", "pistachio", "pecan", "hazelnut", "macadamia", "brazil", "chestnut",
                           "pine nut", "praline", "marzipan", "nougat", "pesto", "nutella", "baklava", "frangipane", "amaretto",
                           "mixed nuts", "nut mix", "trail mix", "nut and raisin", "nut bar", "candied nuts", "chocolate with nuts",
                           "muesli", "granola", "dukkah", "bombay mix", "turkish delight", "halva", "nut"]
    static let peanuts = ["peanut", "groundnut", "satay", "mixed nuts", "nut mix", "trail mix", "nut and raisin", "nut bar",
                          "candied nuts", "chocolate with nuts", "bombay mix", "chocolate bar", "granola bar", "muesli bar", "protein bar"]
    static let shellfish = ["shrimp", "prawn", "crab", "lobster", "mussel", "oyster", "clam",
                            "scallop", "squid", "octopus", "calamari", "shellfish", "crayfish", "seafood", "surimi", "paella"]
    static let pork = ["pork", "prosciutto", "pancetta", "chorizo", "lard", "kiaul", "pepperoni", "mortadella", "bratwurst",
                       "skilandis", "carbonara", "scratchings"]
    /// Pork unless the name says chicken, turkey, beef, lamb or halal.
    static let usuallyPork = ["bacon", "ham", "salami", "sausage", "hot dog", "frankfurter", "luncheon", "pate", "meatball", "koldunai"]
    static let meat = ["chicken", "turkey", "beef", "lamb", "duck", "veal", "steak", "burger", "meat", "mince", "kebab", "goose",
                       "venison", "jerky", "rabbit", "pastrami", "ribeye", "brisket", "meatball", "mutton", "bolognese", "tallow", "liver",
                       "bacon", "ham", "salami", "sausage", "hot dog", "pate", "poultry", "rotisserie", "nugget", "kibinai", "koldunai"]
    static let processedMeat = ["bacon", "ham", "salami", "sausage", "hot dog", "frankfurter", "prosciutto", "pancetta", "chorizo",
                                "pepperoni", "mortadella", "bratwurst", "pastrami", "corned", "jerky", "luncheon", "skilandis",
                                "pate", "smoked pork", "scratchings", "nugget", "roast beef slices", "turkey slices", "sliced chicken"]
    static let fish = ["fish", "salmon", "tuna", "cod", "hake", "pollock", "tilapia", "bass", "trout", "mackerel", "herring",
                       "sardine", "anchov", "caesar", "haddock", "halibut", "sole", "pangasius", "catfish", "carp", "perch",
                       "bream", "swordfish", "sprat", "monkfish", "mullet", "eel", "roe", "caviar"]
    static let fishHidden = ["worcestershire", "surimi", "crab stick", "paella", "sushi", "seafood", "tartar sauce", "omega", "fish sauce",
                             "caesar", "anchov", "kimchi", "curry paste", "oyster sauce"]
    /// Often made with shellfish: Thai curry pastes (shrimp paste), kimchi (salted shrimp), mixed seafood.
    static let shellfishHidden = ["curry paste", "kimchi", "seafood", "paella", "fish sauce", "oyster sauce", "surimi", "crab stick", "bouillabaisse"]
    static let notKosher = ["rabbit", "eel", "catfish", "pangasius", "swordfish", "monkfish", "sturgeon", "caviar", "shark", "lard"]
    static let dairy = ["milk", "yogurt", "yoghurt", "cheese", "cottage", "feta", "mozzarella", "cheddar", "parmesan", "butter",
                        "cream", "kefir", "whey", "curd", "caesar", "pancake", "latte", "buttermilk", "ghee", "skyr", "quark",
                        "halloumi", "paneer", "mascarpone", "burrata", "ricotta", "gouda", "edam", "brie", "camembert", "labneh",
                        "ayran", "tzatziki", "lassi", "custard", "mousse", "cheesecake", "croissant", "brioche", "waffle",
                        "cookie", "biscuit", "shortbread", "toffee", "fudge", "alfredo", "carbonara", "ranch", "korma",
                        "tikka masala", "naan", "scone", "danish", "pain au chocolat", "doughnut", "baklava", "sakotis",
                        "protein shake", "protein powder", "malted", "pizza", "lasagne", "lasagna", "cinnamon roll", "tortellini",
                        "ravioli", "pesto", "garlic bread", "kibinai", "blueberry muffin", "horchata", "sponge cake", "brownie",
                        "puff pastry", "shortcrust", "wafer", "milk chocolate", "white chocolate", "meal replacement"]
    static let cheese = ["cheese", "feta", "mozzarella", "cheddar", "parmesan", "halloumi", "paneer", "mascarpone", "burrata",
                         "gouda", "edam", "brie", "camembert", "emmental", "gruyere", "provolone", "pecorino", "manchego",
                         "tilsit", "dziugas"]
    static let eggs = ["egg", "omelette", "omelet", "mayonnaise", "mayo", "pancake", "caesar", "aioli", "tartar sauce", "brioche",
                       "custard", "mousse", "meringue", "waffle", "carbonara", "thousand island"]
    /// Usually made with egg: an allergy counts them, a diet's whole-word rule doesn't need to.
    static let eggsHidden = ["cake", "cheesecake", "brownie", "cookie", "doughnut", "muffin", "tortellini", "ravioli", "gnocchi",
                             "meatball", "pastry", "croissant", "danish", "scone", "pain au chocolat", "cinnamon roll", "biscuit",
                             "shortbread", "wafer", "gingerbread", "sakotis", "baklava", "marshmallow", "ranch",
                             "fish patty", "salmon burger", "breaded", "nugget", "fish finger", "dumpling",
                             "koldunai", "kibinai", "lasagne", "lasagna", "spring roll", "ice cream", "protein bar", "marzipan"]
    static let soy = ["soy", "soya", "soybean", "tofu", "tempeh", "edamame", "miso", "tamari", "teriyaki", "hoisin", "tvp",
                      "veggie burger", "vegan sausage", "vegan nugget", "vegetable oil", "vegan protein", "meal replacement",
                      "protein bar", "gochujang", "worcestershire", "instant noodle", "ramen", "gyoza", "spring roll",
                      "vegan cheese", "vegan mayonnaise", "vegan butter", "margarine", "shortening", "oyster sauce", "bouillon",
                      "stock cube", "chocolate", "soy mince"]
    static let sesame = ["sesame", "tahini", "hummus", "halva", "baba ganoush", "za'atar", "zaatar", "dukkah", "falafel", "bagel",
                         "burger bun", "seeded", "multigrain", "seed mix", "gochujang", "sushi", "gyoza", "breadstick",
                         "bombay mix", "rice cracker", "furikake", "chili oil", "simit", "pretzel roll", "kaiser"]
    static let gluten = ["gluten", "bread", "toast", "pasta", "spaghetti", "penne", "fusilli", "noodle",
                         "wheat", "rye", "barley", "couscous", "oat", "oatmeal", "muesli", "granola", "wrap",
                         "pancake", "bun", "burger", "flour", "bulgur", "seitan", "cracker",
                         "biscuit", "cereal", "croissant", "pizza", "spelt", "semolina", "freekeh", "farro", "macaroni",
                         "linguine", "fettuccine", "farfalle", "vermicelli", "cannelloni", "tortellini", "ravioli", "gnocchi",
                         "lasagne", "lasagna", "dumpling", "gyoza", "koldunai", "kibinai", "samosa", "spring roll", "pastry",
                         "cake", "cheesecake", "cookie", "brownie", "doughnut", "waffle", "wafer", "shortbread", "gingerbread",
                         "crouton", "breaded", "nugget", "fish finger", "breadcrumb", "panko", "pretzel", "rusk", "breadstick",
                         "baklava", "sakotis", "soy sauce", "teriyaki", "hoisin", "beer", "kvass", "malted", "bagel", "muffin",
                         "scone", "naan", "lavash", "chapati", "pita", "focaccia", "brioche", "baguette", "ciabatta",
                         "pumpernickel", "crumpet", "tortilla", "taco", "burrito", "ramen", "udon", "bran", "oatcake",
                         "digestive", "gravy", "seitan", "bombay mix", "garlic bread", "kepta duona", "onion ring", "tempura",
                         // Made with wheat or barley malt more often than not: a coeliac checks the label first.
                         "malt", "cornflakes", "salted sticks", "liquorice", "licorice", "wasabi peas", "bouillon", "stock cube",
                         "worcestershire", "miso", "sausage", "hot dog", "frankfurter", "protein bar", "meal replacement", "luncheon"]
    static let glutenFreeGrains = ["rice", "buckwheat", "quinoa", "corn", "millet", "amaranth", "potato", "cornmeal", "polenta",
                                   "teff", "sorghum", "grits", "glass noodles", "tapioca"]
    static let grainWords = ["rice", "buckwheat", "quinoa", "corn", "millet", "amaranth", "cornmeal", "polenta", "teff", "sorghum",
                             "grits", "cornflakes", "popcorn", "nachos", "tortilla", "cornstarch", "starch"]
    static let wholeGrains = ["whole", "wholegrain", "multigrain", "seeded", "rye", "oat", "oats", "quinoa", "buckwheat", "brown",
                              "wild", "black rice", "red rice", "barley", "bulgur", "millet", "amaranth", "teff", "spelt",
                              "farro", "freekeh", "bran", "pumpernickel", "sorghum", "lentil pasta", "chickpea pasta",
                              "almond flour", "coconut flour", "chickpea flour", "wheat berries", "oatcake", "crispbread"]
    static let starches = ["bread", "toast", "pasta", "spaghetti", "penne", "fusilli", "noodle", "rice", "couscous", "semolina",
                           "flour", "starch", "cornstarch", "cereal", "cornflakes", "cracker", "pretzel", "chips", "crisps",
                           "popcorn", "nachos", "pizza", "dumpling", "pastry", "pancake", "waffle", "bun", "bagel", "tortilla",
                           "wrap", "breadcrumb", "panko", "crouton", "gnocchi", "polenta", "cornmeal", "grits", "rusk",
                           "breadstick", "samosa", "spring roll", "burrito", "lasagne", "lasagna", "ravioli", "tortellini",
                           "macaroni", "puffs", "taco", "naan", "pita", "lavash", "baguette", "ciabatta", "focaccia"]
    static let potato = ["potato", "fries", "wedges", "hash brown", "mashed", "cassava", "yam", "plantain", "taro"]
    static let legumes = ["lentil", "bean", "chickpea", "pea", "soy", "tofu", "tempeh", "edamame", "hummus", "peanut", "dal",
                          "falafel", "soybean", "lupin", "soya", "miso", "tvp"]
    static let highCarb = ["rice", "potato", "banana", "apple", "pear", "orange", "grape",
                           "mango", "quinoa", "buckwheat", "corn", "lentil", "bean", "chickpea",
                           "hummus", "honey", "sugar", "juice", "jam", "oat", "muesli", "fries", "wedges", "cassava", "yam",
                           "plantain", "taro", "millet", "polenta", "cornmeal", "dal", "falafel", "raisin", "sultana", "dates",
                           "prune", "nectar", "smoothie", "cola", "soda", "lemonade", "popcorn", "chips", "crisps"]
    /// Starchy vegetables and peas keto leaves out (carrots and pumpkin stay).
    static let starchyVeg = ["parsnip", "beetroot", "jerusalem", "fresh peas", "frozen peas", "green peas", "canned peas",
                             "peas and carrots", "chestnut", "sweetcorn", "baby corn"]
    static let ketoFruit = ["berr", "strawberr", "raspberr", "blackberr", "avocado", "lemon", "olive", "coconut", "lime"]
    static let alcohol = ["wine", "beer", "rum", "vodka", "liqueur", "brandy", "whisky", "whiskey", "gin", "cider", "mirin",
                          "kvass", "sake", "champagne", "prosecco"]
    static let treats = ["candy", "candies", "sweets", "chocolate", "cookie", "biscuit", "cake", "cheesecake", "brownie",
                         "doughnut", "danish", "pain au chocolat", "cinnamon roll", "blueberry muffin", "ice cream", "sorbet",
                         "lollies", "pudding", "custard", "mousse", "jelly", "marshmallow", "toffee", "liquorice", "gummy",
                         "turkish delight", "baklava", "halva", "wafer", "shortbread", "gingerbread", "sprinkles", "marzipan",
                         "soda", "cola", "lemonade", "energy drink", "sakotis", "sweet popcorn", "sesame snaps", "curd snack",
                         "frozen yogurt", "fudge", "chewing gum", "tonic", "ginger ale", "chips", "crisps", "nachos",
                         "corn puffs"]
    static let sweeteners = ["sugar", "syrup", "honey", "jam", "marmalade", "molasses", "agave", "sweetener", "glaze", "nectar"]
    static let sugaryFoods = ["juice", "smoothie", "iced tea", "kvass", "sports drink", "hot chocolate", "chocolate milk",
                              "condensed", "fruit yogurt", "vanilla yogurt", "drinking yogurt", "cereal", "granola", "muesli",
                              "cornflakes", "bar", "raisin", "sultana", "dates", "prune", "banana chips", "goji",
                              "ketchup", "bbq", "sweet chili", "teriyaki", "hoisin", "chutney", "cranberry sauce", "compote",
                              "canned peaches", "canned pineapple", "canned mandarins", "malted", "cider", "liqueur",
                              "baked beans", "horchata", "lassi", "mango nectar", "tamarind drink"]
    static let salty = ["smoked", "salted", "cured", "pickled", "pickle", "gherkin", "olives", "olive snack", "capers", "sauerkraut", "kimchi",
                        "anchov", "sprat", "soup", "broth", "bouillon", "stock cube", "miso", "soy sauce", "tamari",
                        "fish sauce", "oyster sauce", "teriyaki", "hoisin", "worcestershire", "bbq", "hot sauce", "sriracha",
                        "tabasco", "sambal", "gochujang", "harissa", "pesto", "pasta sauce", "arrabbiata", "bolognese",
                        "alfredo", "carbonara", "salsa", "gravy", "dressing", "seasoning", "rub", "salt", "chips", "crisps",
                        "pretzel", "cracker", "nachos", "corn puffs", "bombay mix", "breadstick", "seaweed snacks", "instant noodle", "instant mashed",
                        "ramen", "feta", "halloumi", "blue cheese", "processed", "parmesan", "pecorino", "cheese spread",
                        "roe", "caviar", "pizza", "lasagne", "lasagna", "burrito", "fish finger", "breaded", "baked beans",
                        "refried", "canned chili", "canned stew", "canned ravioli", "ketchup", "yellow mustard", "dijon", "wholegrain mustard", "mayonnaise",
                        "yeast extract", "tikka", "korma", "curry paste", "enchilada", "crab stick", "surimi", "cheese cracker",
                        "garlic bread", "kepta duona", "crouton", "ajvar", "zhug", "toum", "chimichurri"]
    static let fatty = ["ghee", "lard", "tallow", "duck fat", "shortening", "margarine", "mascarpone",
                        "fried", "fries", "chips", "crisps", "nachos", "puffs", "pastry", "croissant", "doughnut", "danish",
                        "brioche", "cake", "cookie", "biscuit", "shortbread", "brownie", "baklava", "halva", "chocolate",
                        "mayonnaise", "aioli", "tartar", "ranch", "caesar", "thousand island", "pesto", "alfredo", "carbonara",
                        "bacon", "sausage", "salami", "chorizo", "pepperoni", "mortadella", "pancetta", "bratwurst", "hot dog",
                        "pork belly", "ribs", "duck breast", "duck leg", "goose", "ground pork", "ground lamb", "luncheon", "pate", "scratchings",
                        "nugget", "fish finger", "breaded", "calamari ring", "onion ring", "hash brown", "wedges", "pizza", "lasagne", "lasagna",
                        "burrito", "coconut milk", "condensed", "skilandis", "ribeye", "toffee", "wafer", "pain au chocolat",
                        "cinnamon roll", "garlic bread", "kepta duona", "samosa", "spring roll", "kibinai", "cheesecake"]
    /// High-FODMAP foods, a conservative first-phase list.
    static let fodmap = ["onion", "shallot", "leek", "garlic", "cashew", "pistachio", "apple", "pear", "mango", "watermelon",
                         "cherr", "peach", "nectarine", "plum", "prune", "apricot", "blackberr", "fig", "date", "raisin",
                         "sultana", "lychee", "persimmon", "pomegranate", "avocado", "cauliflower", "mushroom",
                         "champignon", "chanterelle", "porcini", "asparagus", "artichoke", "celery", "beetroot", "beet",
                         "brussels", "savoy", "fennel", "sauerkraut", "kimchi", "honey", "agave", "molasses", "xylitol",
                         "sugarless", "sugar-free", "chewing gum", "coconut water", "apple juice", "multivitamin juice",
                         "rum", "chamomile", "chai", "kombucha", "ketchup", "bbq", "pesto", "hummus", "tzatziki", "sauce",
                         "salsa", "guacamole", "curry paste", "chutney", "toum", "harissa", "zhug", "chimichurri", "ajvar",
                         "aioli", "stock", "bouillon", "broth", "soup", "gravy", "seasoning", "sausage", "baba ganoush",
                         "falafel", "ice cream", "custard", "garlic bread", "borscht", "stew", "chili", "nectar", "smoothie",
                         "jam", "marmalade", "compote", "applesauce", "fruit salad", "fruit bar", "muesli", "granola",
                         "pickled", "rub", "za'atar", "salami", "chorizo", "mortadella", "pate", "meatball", "burger", "snap", "snow peas"]
}

extension Set where Element == DietaryPreference {
    /// True when no selected diet or allergy conflicts with the food.
    func allows(name: String, category: String = "", allergens: [String] = [], owned: Bool = false) -> Bool {
        guard !isEmpty else { return true }
        let food = FoodText(name: name, category: category, allergens: allergens)
        return !contains { food.conflicts(with: $0, owned: owned) }
    }

    /// The selected diets that rule the food out (for "hidden for your diet" and its mark).
    func conflicting(name: String, category: String = "", allergens: [String] = [], owned: Bool = false) -> [DietaryPreference] {
        guard !isEmpty else { return [] }
        let food = FoodText(name: name, category: category, allergens: allergens)
        return ordered.filter { food.conflicts(with: $0, owned: owned) }
    }
}
