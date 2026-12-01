import UIKit
import XCTest
@testable import smartmarket

/// Every diet, allergy and goal against real catalogue foods: what it must hide and what it
/// must leave alone. Allergies are strict (a food that usually contains the allergen is
/// hidden); diets are not stricter than they say. Also: which choices turn each other off,
/// the stored values, migration, the macro split, and the meal plan's extra rules.
@MainActor
final class DietRulesTests: XCTestCase {

    private struct Rule {
        let diet: DietaryPreference
        let hides: [String]
        let allows: [String]
    }

    private let rules: [Rule] = [
        Rule(diet: .vegan,
             hides: ["chicken-breast", "salmon-fillet", "shrimp", "eggs-10", "greek-yogurt", "butter", "cheddar", "honey", "gelatin",
                     "mayonnaise", "ice-cream", "meal-replacement-shake", "goat-milk", "fish-sauce", "croissants", "worcestershire"],
             allows: ["oat-milk", "soy-yogurt", "vegan-cheese", "vegan-butter", "tofu", "soy-mince-tvp", "seitan", "lamb-s-lettuce",
                      "oyster-mushrooms", "red-lentils", "dark-chocolate", "wheat-biscuits-cereal", "cream-of-tartar", "vegan-mayonnaise",
                      "coconut-yogurt", "peanut-butter", "maple-syrup", "vegan-sausages", "butter-beans"]),
        Rule(diet: .vegetarian,
             hides: ["chicken-breast", "bacon", "salmon-fillet", "shrimp", "gelatin", "fish-sauce", "caesar-dressing", "worcestershire",
                     "beef-broth", "lard"],
             allows: ["eggs-10", "cheddar", "greek-yogurt", "honey", "tofu", "lamb-s-lettuce", "oyster-mushrooms", "vegan-sausages"]),
        Rule(diet: .pescatarian,
             hides: ["chicken-breast", "bacon", "beef-broth", "gelatin", "ground-beef"],
             allows: ["salmon-fillet", "shrimp", "eggs-10", "cheddar", "fish-sauce", "canned-tuna"]),
        Rule(diet: .lactoVegetarian,
             hides: ["eggs-10", "mayonnaise", "chicken-breast", "salmon-fillet", "egg-noodles"],
             allows: ["cheddar", "greek-yogurt", "milk-25", "oat-milk"]),
        Rule(diet: .ovoVegetarian,
             hides: ["cheddar", "milk-25", "butter", "chicken-breast"],
             allows: ["eggs-10", "oat-milk", "tofu"]),
        Rule(diet: .flexitarian, hides: [], allows: ["chicken-breast", "beef-steak", "salmon-fillet", "tofu"]),
        Rule(diet: .mediterranean,
             hides: ["bacon", "salami", "hot-dogs", "gummy-sweets", "cola", "lard", "margarine"],
             allows: ["olive-oil", "salmon-fillet", "chickpeas-canned", "chicken-breast", "feta", "whole-grain-bread", "beef-steak"]),
        Rule(diet: .carnivore,
             hides: ["croissants", "brioche", "baklava", "butter-cookies", "frozen-garlic-bread", "condensed-milk", "broccoli", "apple",
                     "white-rice", "oats", "tofu", "olive-oil"],
             allows: ["beef-steak", "salmon-fillet", "eggs-10", "butter", "cheddar", "lard", "salt", "still-water", "ground-beef", "bacon"]),
        Rule(diet: .whole30,
             hides: ["white-rice", "oats", "chickpeas-canned", "cheddar", "white-sugar", "honey", "beer", "soy-sauce", "tamari"],
             allows: ["chicken-breast", "broccoli", "sweet-potato", "almond-milk", "ghee", "eggs-10", "olive-oil", "snow-peas"]),
        Rule(diet: .paleo,
             hides: ["white-bread", "white-rice", "red-lentils", "milk-25", "cheddar", "oats"],
             allows: ["chicken-breast", "broccoli", "sweet-potato", "almonds", "olive-oil", "eggs-10"]),
        Rule(diet: .keto,
             hides: ["white-rice", "potato", "banana", "apple", "oats", "spaghetti", "red-lentils", "honey", "cola", "parsnip", "beet",
                     "fresh-peas"],
             allows: ["avocado", "eggs-10", "cheddar", "broccoli", "spinach", "salmon-fillet", "almonds", "olive-oil", "strawberries",
                      "tofu", "beet-greens"]),
        Rule(diet: .lowCarb,
             hides: ["white-bread", "spaghetti", "potato", "white-sugar", "cola", "gummy-sweets"],
             allows: ["whole-grain-bread", "brown-rice", "quinoa", "chicken-breast", "broccoli", "eggs-10"]),
        Rule(diet: .highProtein, hides: [], allows: ["chicken-breast", "white-rice", "banana", "greek-yogurt"]),
        Rule(diet: .lowFat,
             hides: ["butter", "heavy-cream", "bacon", "croissants", "mayonnaise", "potato-chips"],
             allows: ["skimmed-milk", "chicken-breast", "cod-fillet", "low-fat-yogurt", "apple", "white-rice"]),
        Rule(diet: .lowSodium,
             hides: ["bacon", "salami", "pickles", "salted-crisps", "soy-sauce", "bouillon-cubes", "feta"],
             allows: ["chicken-breast", "broccoli", "unsalted-butter", "oats", "apple"]),
        Rule(diet: .lowSugar,
             hides: ["cola", "gummy-sweets", "honey", "orange-juice", "raisins", "jam", "white-sugar"],
             allows: ["apple", "diet-cola", "stevia", "plain-yogurt", "no-sugar-ketchup", "chicken-breast"]),
        Rule(diet: .dash,
             hides: ["bacon", "potato-chips", "butter", "heavy-cream", "gummy-sweets", "soy-sauce"],
             allows: ["skimmed-milk", "oats", "broccoli", "salmon-fillet", "olive-oil"]),
        Rule(diet: .halal,
             hides: ["pork-chops", "bacon", "beer", "gelatin", "chicken-breast", "red-wine", "non-alcoholic-beer"],
             allows: ["halal-chicken-breast", "salmon-fillet", "shrimp", "cheddar", "eggs-10"]),
        Rule(diet: .kosher,
             hides: ["pork-chops", "bacon", "shrimp", "rabbit", "catfish-fillet", "gelatin", "chicken-breast", "frozen-lasagne", "mussels"],
             allows: ["kosher-chicken-breast", "kosher-ground-beef", "salmon-fillet", "cheddar", "eggs-10"]),
        Rule(diet: .noPork,
             hides: ["pork-chops", "bacon", "ham", "salami", "lard", "gelatin", "sausages"],
             allows: ["chicken-sausages", "turkey-bacon", "beef-steak", "chicken-breast"]),
        Rule(diet: .noBeef,
             hides: ["beef-steak", "ground-beef", "veal-cutlets", "beef-broth", "bolognese-sauce"],
             allows: ["chicken-breast", "pork-chops", "lamb-chops"]),
        Rule(diet: .noAlcohol,
             hides: ["beer", "red-wine", "vodka", "cider", "mirin"],
             allows: ["non-alcoholic-beer", "red-wine-vinegar", "cola"]),
        Rule(diet: .glutenFree,
             hides: ["white-bread", "spaghetti", "oats", "couscous", "soy-sauce", "beer", "salted-sticks", "liquorice", "cornflakes",
                     "bouillon-cubes", "seitan", "crab-sticks", "sausages", "malted-drink-powder", "wasabi-peas", "all-purpose-flour",
                     "digestive-biscuits"],
             allows: ["white-rice", "quinoa", "buckwheat", "potato", "gluten-free-bread", "gluten-free-pasta", "tamari", "rice-flour",
                      "chicken-breast"]),
        Rule(diet: .wheatAllergy,
             hides: ["white-bread", "spaghetti", "couscous", "soy-sauce", "seitan", "all-purpose-flour"],
             allows: ["oats", "rye-flakes", "barley", "oat-milk", "white-rice", "rye-flour"]),
        Rule(diet: .lactoseFree,
             hides: ["milk-25", "greek-yogurt", "ice-cream", "kefir"],
             allows: ["lactose-free-milk", "lactose-free-yogurt", "oat-milk", "soy-yogurt"]),
        Rule(diet: .dairyFree,
             hides: ["milk-25", "lactose-free-milk", "butter", "ghee", "protein-powder", "croissants", "goat-milk"],
             allows: ["oat-milk", "vegan-butter", "coconut-yogurt", "peanut-butter", "butter-beans", "cream-of-tartar", "cocoa-powder"]),
        Rule(diet: .eggAllergy,
             hides: ["eggs-10", "quail-eggs", "mayonnaise", "egg-noodles", "fresh-egg-pasta", "brioche", "pancakes", "sponge-cake", "tartar-sauce"],
             allows: ["vegan-mayonnaise", "vegan-egg-substitute", "eggplant", "spaghetti", "cream-of-tartar"]),
        Rule(diet: .fishAllergy,
             hides: ["salmon-fillet", "canned-tuna", "anchovies", "fish-sauce", "worcestershire", "caesar-dressing", "crab-sticks", "fish-fingers"],
             allows: ["shrimp", "mussels", "chicken-breast", "sushi-rice", "cream-of-tartar"]),
        Rule(diet: .shellfishAllergy,
             hides: ["shrimp", "prawns", "mussels", "squid", "crab-meat", "oyster-sauce", "seafood-mix", "red-curry-paste", "frozen-shrimp"],
             allows: ["salmon-fillet", "cod-fillet", "oyster-mushrooms", "chicken-breast"]),
        Rule(diet: .peanutAllergy,
             hides: ["peanuts", "peanut-butter", "peanut-oil", "mixed-nuts", "trail-mix"],
             allows: ["almonds", "walnuts", "sunflower-seeds"]),
        Rule(diet: .treeNutAllergy,
             hides: ["almonds", "walnuts", "cashews", "almond-milk", "pesto", "marzipan", "hazelnut-chocolate-spread", "chestnut-puree"],
             allows: ["peanuts", "peanut-butter", "sunflower-seeds", "pumpkin-seeds", "desiccated-coconut", "water-chestnuts", "nutmeg"]),
        Rule(diet: .nutAllergy,
             hides: ["peanuts", "almonds", "almond-milk", "peanut-butter", "pesto", "sunflower-seeds", "chocolate-with-nuts", "granola-bars",
                     "walnuts", "marzipan"],
             allows: ["oat-milk", "potato-chips", "water-chestnuts", "nutmeg", "coconut-milk"]),
        Rule(diet: .soyAllergy,
             hides: ["tofu", "soy-milk", "soy-sauce", "edamame", "miso-paste", "tempeh", "soy-mince-tvp", "tamari"],
             allows: ["chicken-breast", "oat-milk", "chickpeas-canned"]),
        Rule(diet: .sesameAllergy,
             hides: ["sesame-seeds", "tahini", "hummus", "sesame-oil", "halva", "za-atar"],
             allows: ["sunflower-seeds", "olive-oil", "white-rice"]),
        Rule(diet: .lowFODMAP,
             hides: ["onion", "garlic", "apple", "white-bread", "red-kidney-beans", "honey", "milk-25", "mushrooms", "cauliflower"],
             allows: ["lactose-free-milk", "white-rice", "carrot", "potato", "strawberries", "firm-tofu", "chicken-breast", "cheddar"]),
    ]

    private func item(_ id: String, file: StaticString = #filePath, line: UInt = #line) -> CatalogItem? {
        let found = CatalogItem.byID[id]
        if found == nil { XCTFail("no catalogue food \(id)", file: file, line: line) }
        return found
    }

    func testEveryDietHasItsRule() {
        XCTAssertEqual(Set(rules.map(\.diet)), Set(DietaryPreference.allCases), "a table row for every choice")
        XCTAssertEqual(DietaryPreference.allCases.count, 35)
    }

    func testEachDietHidesAndAllowsTheRightFoods() {
        for rule in rules {
            for id in rule.hides {
                guard let food = item(id) else { continue }
                XCTAssertFalse(Set([rule.diet]).allows(food), "\(rule.diet.rawValue) should hide \(food.name)")
            }
            for id in rule.allows {
                guard let food = item(id) else { continue }
                XCTAssertTrue(Set([rule.diet]).allows(food), "\(rule.diet.rawValue) should allow \(food.name)")
            }
        }
    }

    func testHalalAndKosherTrustMeatThePersonBought() {
        let chicken = CatalogItem.byID["chicken-breast"]!
        XCTAssertFalse(Set([DietaryPreference.halal]).allows(chicken), "not suggested unlabelled")
        XCTAssertTrue(Set([DietaryPreference.halal]).allows(chicken, owned: true), "their own meat is their call")
        XCTAssertTrue(Set([DietaryPreference.kosher]).allows(chicken, owned: true))
        // Never, even when owned.
        for (diet, id) in [(DietaryPreference.halal, "bacon"), (.halal, "beer"), (.kosher, "shrimp"), (.kosher, "pork-chops")] {
            XCTAssertFalse(Set([diet]).allows(CatalogItem.byID[id]!, owned: true), "\(diet.rawValue) \(id)")
        }
    }

    func testFreeTextFoodsFollowTheSameRules() {
        // The plan, the log and voice pass plain names with no shop category.
        XCTAssertTrue(DietaryPreference.vegan.conflicts(name: "Chicken breast"))
        XCTAssertFalse(DietaryPreference.vegan.conflicts(name: "Lamb's lettuce"))
        XCTAssertFalse(DietaryPreference.wheatAllergy.conflicts(name: "Rolled Oats · 1 bowl (70g dry)"))
        XCTAssertTrue(DietaryPreference.glutenFree.conflicts(name: "Rolled Oats"))
        XCTAssertTrue(DietaryPreference.shellfishAllergy.conflicts(name: "Prawn curry"))
        XCTAssertFalse(DietaryPreference.shellfishAllergy.conflicts(name: "Salmon fillet", category: "seafood"))
        XCTAssertFalse(DietaryPreference.fishAllergy.conflicts(name: "Prawns", category: "seafood"))
        XCTAssertTrue(DietaryPreference.fishAllergy.conflicts(name: "Cod fillet", category: "seafood"))
    }

    // MARK: Choices that can't go together

    func testTurningOneOnTurnsOffWhatContradictsIt() {
        var diets: Set<DietaryPreference> = [.vegetarian, .glutenFree]
        diets.toggle(.vegan)
        XCTAssertEqual(diets, [.vegan, .glutenFree], "vegan replaces vegetarian; the allergy stays")
        diets.toggle(.carnivore)
        XCTAssertEqual(diets, [.carnivore, .glutenFree])
        diets.toggle(.mediterranean)
        XCTAssertEqual(diets, [.mediterranean, .glutenFree], "carnivore can't be Mediterranean")
        diets.toggle(.keto)
        diets.toggle(.lowFat)
        XCTAssertFalse(diets.contains(.keto), "keto and low-fat can't go together")
        diets.toggle(.lowFat)
        XCTAssertFalse(diets.contains(.lowFat), "a second tap turns it off")
    }

    func testAllergiesNeverTurnEachOtherOff() {
        var diets: Set<DietaryPreference> = [.nutAllergy]
        diets.toggle(.peanutAllergy)
        diets.toggle(.glutenFree)
        diets.toggle(.wheatAllergy)
        diets.toggle(.dairyFree)
        diets.toggle(.lactoseFree)
        XCTAssertEqual(diets, [.nutAllergy, .peanutAllergy, .glutenFree, .wheatAllergy, .dairyFree, .lactoseFree])
        for allergy in DietaryPreference.allCases where allergy.isAllergy {
            XCTAssertTrue(allergy.incompatible.allSatisfy { !$0.isAllergy }, allergy.rawValue)
        }
    }

    func testIncompatibilityIsSymmetric() {
        for a in DietaryPreference.allCases {
            XCTAssertFalse(a.incompatible.contains(a), a.rawValue)
            for b in a.incompatible { XCTAssertTrue(b.incompatible.contains(a), "\(a.rawValue) / \(b.rawValue)") }
        }
    }

    func testEveryChoiceHasANameASummaryAGroupAndASymbol() {
        let grouped = DietaryPreference.Group.allCases.flatMap(\.preferences)
        XCTAssertEqual(grouped.count, Set(grouped).count, "each choice in one group")
        XCTAssertEqual(Set(grouped), Set(DietaryPreference.allCases))
        for pref in DietaryPreference.allCases {
            XCTAssertFalse(pref.displayName.isEmpty)
            XCTAssertTrue(pref.summary.hasSuffix("."), pref.rawValue)
            XCTAssertNotNil(UIImage(systemName: pref.sfSymbol), "\(pref.rawValue): \(pref.sfSymbol)")
        }
    }

    // MARK: Stored values and migration

    func testTheFirstTenStoredValuesNeverChange() {
        let first: [DietaryPreference: String] = [
            .glutenFree: "gluten_free", .lactoseFree: "lactose_free", .vegan: "vegan", .vegetarian: "vegetarian", .keto: "keto",
            .paleo: "paleo", .nutAllergy: "nut_allergy", .shellfishAllergy: "shellfish_allergy", .halal: "halal", .noPork: "no_pork",
        ]
        for (pref, raw) in first { XCTAssertEqual(pref.rawValue, raw) }
        XCTAssertEqual(Set(DietaryPreference.allCases.map(\.rawValue)).count, 35, "no stored value twice")
    }

    func testStoredDietsMigrate() {
        // Every one of the first ten, as an earlier version saved them, comes back.
        let old = ["gluten_free", "lactose_free", "keto", "paleo", "nut_allergy", "shellfish_allergy", "halal", "no_pork", "vegan"]
        XCTAssertEqual(Set<DietaryPreference>.decoded(old), Set(old.compactMap(DietaryPreference.init(rawValue:))))
        // An earlier version let vegan and vegetarian be on together: the stricter one stays, in any order.
        XCTAssertEqual(Set<DietaryPreference>.decoded(["vegetarian", "vegan", "halal"]), [.vegan, .halal])
        XCTAssertEqual(Set<DietaryPreference>.decoded(["vegan", "vegetarian"]), [.vegan])
        // Values from a newer version are dropped, not crashed on.
        XCTAssertEqual(Set<DietaryPreference>.decoded(["no_mushrooms", "keto"]), [.keto])
        XCTAssertEqual(Set<DietaryPreference>.decoded([]), [])
    }

    func testSavedDietsRoundTrip() {
        let key = Constants.Storage.selectedDietaryFilters
        let saved = UserDefaults.standard.stringArray(forKey: key)
        defer { if let saved { UserDefaults.standard.set(saved, forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) } }
        let diets: Set<DietaryPreference> = [.pescatarian, .lowFODMAP, .sesameAllergy, .glutenFree]
        diets.save()
        XCTAssertEqual(Set<DietaryPreference>.load(), diets)
    }

    // MARK: Macros

    func testMacroSplitFollowsTheDiet() {
        typealias S = BMRCalculator.MacroSplit
        func split(_ d: Set<DietaryPreference>) -> S { BMRCalculator.macroSplit(for: d) }
        XCTAssertEqual(split([]), .balanced)
        XCTAssertEqual(split([.vegan, .halal, .nutAllergy]), .balanced, "what you eat, not how much of each")
        XCTAssertEqual(split([.keto]), S(protein: 0.25, carbs: 0.05, fat: 0.70))
        XCTAssertEqual(split([.carnivore]), S(protein: 0.35, carbs: 0.02, fat: 0.63))
        XCTAssertEqual(split([.lowCarb]), S(protein: 0.30, carbs: 0.25, fat: 0.45))
        XCTAssertEqual(split([.lowFat]), S(protein: 0.25, carbs: 0.55, fat: 0.20))
        XCTAssertEqual(split([.highProtein]), S(protein: 0.40, carbs: 0.35, fat: 0.25))
        XCTAssertEqual(split([.highProtein, .keto]).carbs, 0.05, accuracy: 0.001)
        XCTAssertGreaterThan(split([.highProtein, .keto]).protein, split([.keto]).protein)
        XCTAssertGreaterThan(split([.highProtein, .lowFat]).protein, split([.lowFat]).protein)
        for pref in DietaryPreference.allCases {
            for other in [nil, DietaryPreference.highProtein] {
                let s = split(Set([pref] + (other.map { [$0] } ?? [])))
                XCTAssertEqual(s.protein + s.carbs + s.fat, 1, accuracy: 0.001, pref.rawValue)
            }
        }
        let grams = BMRCalculator.recommendedMacroTargets(calories: 2000, diets: [.keto])
        XCTAssertEqual(grams.proteinG, 125)
        XCTAssertEqual(grams.carbsG, 25)
        XCTAssertEqual(grams.fatG, 156)
        XCTAssertEqual(BMRCalculator.recommendedMacroTargets(calories: 2000, isKeto: true).carbsG, 25, "the older keto flag still works")
    }

    // MARK: The meal plan's own rules

    private func meals(_ plan: WeeklyMealPlan) -> [MealItem] {
        [plan.pirmadienis, plan.antradienis, plan.treciadienis, plan.ketvirtadienis, plan.pentadienis, plan.sestadienis, plan.sekmadienis]
            .compactMap { $0 }
            .flatMap { [$0.pusryciai, $0.pietus, $0.vakariene, $0.uzkandziai] }
            .compactMap { $0 }
    }
    private func plates(_ plan: WeeklyMealPlan) -> [MealItem] {
        [plan.pirmadienis, plan.antradienis, plan.treciadienis, plan.ketvirtadienis, plan.pentadienis, plan.sestadienis, plan.sekmadienis]
            .compactMap { $0 }.flatMap { [$0.pietus, $0.vakariene] }.compactMap { $0 }
    }
    private func has(_ meal: MealItem, _ words: [String]) -> Bool {
        let text = ([meal.pavadinimas] + meal.ingredientai).joined(separator: " ").lowercased()
        return words.contains { text.contains($0) }
    }
    private let meatWords = ["chicken", "pork", "beef", "turkey", "lamb"]
    private let redMeatWords = ["pork", "beef", "lamb"]

    /// A pantry of mostly meat: chicken, pork, salmon and eggs (no cart, no stock).
    private func plan(_ diets: Set<DietaryPreference>) -> WeeklyMealPlan {
        StockStore.shared.clearItems()
        let defaults = UserDefaults.standard
        let cart = defaults.data(forKey: "shoppingCart_v1")
        defaults.removeObject(forKey: "shoppingCart_v1")
        defer { if let cart { defaults.set(cart, forKey: "shoppingCart_v1") } }
        return FallbackData.mealPlan(targetKcal: 2000, pantry: FallbackData.deals, preferences: diets, split: .balanced, variation: 0)
    }

    func testFlexitarianPlanHasMeatOnTwoPlatesAWeek() {
        let all = plates(plan([.flexitarian]))
        XCTAssertEqual(all.count, 14)
        XCTAssertLessThanOrEqual(all.filter { has($0, meatWords) }.count, 2, all.map(\.pavadinimas).joined(separator: " | "))
        XCTAssertGreaterThan(all.filter { has($0, meatWords) }.count, 0, "now and then, not never")
        // Without the diet the same pantry puts meat on many more plates.
        XCTAssertGreaterThan(plates(plan([])).filter { has($0, meatWords) }.count, 2)
    }

    func testMediterraneanAndDASHHaveRedMeatOnOnePlateAWeek() {
        for diet in [DietaryPreference.mediterranean, .dash] {
            let all = plates(plan([diet]))
            XCTAssertLessThanOrEqual(all.filter { has($0, redMeatWords) }.count, 1, "\(diet.rawValue): " + all.map(\.pavadinimas).joined(separator: " | "))
        }
    }

    func testNoGrainDietsGetAnEggBreakfast() {
        for diet in [DietaryPreference.keto, .paleo, .carnivore, .whole30] {
            let p = plan([diet])
            let breakfasts = [p.pirmadienis, p.antradienis, p.treciadienis].compactMap { $0?.pusryciai }
            XCTAssertEqual(breakfasts.count, 3, diet.rawValue)
            for b in breakfasts {
                XCTAssertTrue(has(b, ["egg"]), "\(diet.rawValue): \(b.pavadinimas)")
                XCTAssertFalse(has(b, ["oat", "buckwheat", "bread"]), "\(diet.rawValue): \(b.pavadinimas)")
            }
        }
        // Everyone else keeps the grain bowl.
        XCTAssertTrue(has(plan([]).pirmadienis!.pusryciai!, ["oat"]))
    }

    func testKosherPlanNeverPutsMeatAndDairyInOneMeal() {
        StockStore.shared.clearItems()
        // The person's own kosher chicken and dairy in the stock.
        for name in ["Chicken, breast, boneless, skinless, raw", "Yogurt, Greek, plain, whole milk", "Milk, whole"] {
            if let food = CartStockLink.record(named: name) { try? StockStore.shared.add(food: food, amount: 500) }
        }
        defer { StockStore.shared.clearItems() }
        let dairyWords = ["yogurt", "milk", "cheese", "kefir", "cream", "butter"]
        let all = meals(FallbackData.mealPlan(targetKcal: 2000, pantry: [], preferences: [.kosher], split: .balanced, variation: 0))
        XCTAssertFalse(all.isEmpty)
        XCTAssertTrue(all.contains { has($0, ["chicken"]) }, "the person's own chicken is used")
        for meal in all { XCTAssertFalse(has(meal, meatWords) && has(meal, dairyWords), meal.ingredientai.joined(separator: ", ")) }
    }
}
