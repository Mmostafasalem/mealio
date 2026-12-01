import XCTest
@testable import smartmarket

/// The bigger shop catalogue (the first 336 foods plus the additions built by
/// scripts/build-catalogue-additions.py): every food has what the app needs of it.
@MainActor
final class CatalogueAdditionsTests: XCTestCase {

    func testTheCatalogueIsAboutAThousandFoods() {
        XCTAssertEqual(CatalogItem.base.count, 336)
        XCTAssertTrue((900...1150).contains(CatalogItem.all.count), "\(CatalogItem.all.count)")
        XCTAssertEqual(CatalogItem.all.count, CatalogItem.base.count + CatalogItem.additions.count)
        XCTAssertEqual(CatalogItem.countText(1103), "1,103")
        for category in CatalogCategory.allCases {
            XCTAssertGreaterThan(CatalogItem.additions.filter { $0.category == category }.count, 4, category.rawValue)
        }
        // Category by category, the first catalogue's foods before the additions.
        XCTAssertEqual(CatalogItem.all.map(\.category), CatalogItem.all.map(\.category).sorted {
            CatalogCategory.allCases.firstIndex(of: $0)! < CatalogCategory.allCases.firstIndex(of: $1)!
        })
        XCTAssertEqual(CatalogItem.all.first { $0.category == .meat }?.id, "chicken-breast")
    }

    func testEveryFoodHasAUniqueKebabCaseIdAndName() {
        var ids = Set<String>(), names = Set<String>()
        for item in CatalogItem.all {
            XCTAssertTrue(ids.insert(item.id).inserted, "id twice: \(item.id)")
            XCTAssertTrue(names.insert(item.name.lowercased()).inserted, "name twice: \(item.name)")
            XCTAssertNotNil(item.id.range(of: "^[a-z0-9]+(-[a-z0-9]+)*$", options: .regularExpression), item.id)
            XCTAssertFalse(item.name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        XCTAssertEqual(CatalogItem.byID.count, CatalogItem.all.count)
    }

    func testEveryFoodHasItsOwnSensiblePrice() {
        for item in CatalogItem.all {
            XCTAssertNotNil(CatalogItem.itemBasePrices[item.id] ?? CatalogItem.additionPrices[item.id], "no price for \(item.id)")
            let price = item.estimatedPrice(for: .catalog)
            XCTAssertTrue((0.2...20).contains(price), "\(item.name) \(price)")
        }
        // Additions sit at the level of the first catalogue: the median pack costs much the same.
        func median(_ items: [CatalogItem]) -> Double {
            let sorted = items.map { $0.estimatedPrice(for: .catalog) }.sorted()
            return sorted[sorted.count / 2]
        }
        XCTAssertEqual(median(CatalogItem.additions), median(CatalogItem.base), accuracy: 0.8)
        XCTAssertTrue(Set(CatalogItem.additionPrices.keys).isSubset(of: Set(CatalogItem.additions.map(\.id))))
    }

    func testEveryPinnedRecordExistsAndEveryPlanFoodHasOne() {
        _ = NutritionCatalogService.shared
        for (id, name) in CatalogItem.additionRecords {
            XCTAssertNotNil(CatalogItem.byID[id], "record for a food that isn't there: \(id)")
            XCTAssertEqual(CartStockLink.record(named: name)?.name, name, "\(id): no USDA record named \(name)")
        }
        for (id, name) in CartStockLink.pinned where CatalogItem.byID[id] != nil {
            XCTAssertNotNil(CartStockLink.record(named: name), "\(id): \(name)")
        }
        var missing: [String] = []
        for item in CatalogItem.all where FallbackData.planRole(name: item.name, category: item.category.rawValue) != nil {
            guard let food = CartStockLink.food(for: item) else { missing.append(item.name); continue }
            let pack = CartStockLink.packAmount(for: item, food: food)
            XCTAssertTrue((20...3000).contains(pack), "\(item.name) pack \(pack)")
        }
        XCTAssertEqual(missing, [], "these have a part in the plan but no food record")
        // A food with no record gets none (no made-up nutrition).
        for id in CatalogItem.additionsWithoutRecord { XCTAssertNil(CartStockLink.food(for: CatalogItem.byID[id]!), id) }
        // Every added food names its pack (the category's usual one is rarely right).
        for item in CatalogItem.additions {
            XCTAssertNotNil(CatalogItem.additionPacks[item.id], "no pack for \(item.id)")
        }
    }

    func testEveryFoodSitsInOneSubgroupAndFewAreLeftOver() {
        for category in CatalogCategory.allCases {
            let items = CatalogItem.all.filter { $0.category == category }
            let groups = CatalogSubgroups.groups(of: items, in: category)
            XCTAssertEqual(groups.reduce(0) { $0 + $1.items.count }, items.count, category.rawValue)
            XCTAssertEqual(Set(groups.map(\.title)).count, groups.count, category.rawValue)
            for group in groups { XCTAssertLessThanOrEqual(group.items.count, 45, "\(category.rawValue) › \(group.title) is too long to scan") }
        }
        func group(_ id: String) -> String? { CatalogItem.byID[id]?.subgroup }
        XCTAssertEqual(group("tofu"), "Tofu and meat alternatives")
        XCTAssertEqual(group("soy-yogurt"), "Plant-based")
        XCTAssertEqual(group("rice-pudding"), "Puddings")
        XCTAssertEqual(group("halloumi"), "Cheese")
        XCTAssertEqual(group("fresh-parsley"), "Fresh herbs")
        XCTAssertEqual(group("bean-sprouts"), "Peas, beans and corn")
        XCTAssertEqual(group("brussels-sprouts"), "Cabbage and broccoli")
        XCTAssertEqual(group("dried-cranberries"), "Dried fruit")
        XCTAssertEqual(group("muesli"), "Breakfast cereals")
        XCTAssertEqual(group("rice-vermicelli"), "Pasta and noodles")
        XCTAssertEqual(group("naan"), "Flatbreads and wraps")
        XCTAssertEqual(group("za-atar"), "Spice blends")
        XCTAssertEqual(group("water-chestnuts"), "Other tins and jars")
        XCTAssertEqual(group("ginger-ale"), "Soft drinks")
        XCTAssertEqual(group("frozen-vegetable-lasagne"), "Ready meals")
        XCTAssertEqual(group("tonic-water"), "Soft drinks")
        XCTAssertEqual(group("goat-milk"), "Milk", "goat milk isn't oat milk")
        XCTAssertEqual(group("goat-cheese"), "Cheese")
        XCTAssertEqual(group("acorn-squash"), "Tomatoes, peppers and squash", "an acorn isn't corn")
    }

    func testPlanRolesOfTheNewFoods() {
        func role(_ id: String) -> String? {
            guard let item = CatalogItem.byID[id] else { XCTFail(id); return nil }
            return FallbackData.planRole(name: item.name, category: item.category.rawValue)
        }
        XCTAssertEqual(role("tofu"), "legumes")
        XCTAssertEqual(role("tempeh"), "legumes")
        XCTAssertEqual(role("halal-chicken-breast"), "meat")
        XCTAssertEqual(role("haddock-fillet"), "seafood")
        XCTAssertEqual(role("squid"), "seafood")
        XCTAssertEqual(role("skyr"), "dairy")
        XCTAssertEqual(role("soy-yogurt"), "dairy")
        XCTAssertEqual(role("jasmine-rice"), "grains")
        XCTAssertEqual(role("baby-potatoes"), "grains")
        XCTAssertEqual(role("bok-choy"), "vegetables")
        XCTAssertEqual(role("papaya"), "fruits")
        XCTAssertEqual(role("brazil-nuts"), "nuts")
        XCTAssertEqual(role("quail-eggs"), "eggs")
        XCTAssertEqual(role("seitan"), "legumes", "a plant protein")
        XCTAssertEqual(role("soy-mince-tvp"), "legumes", "not meat")
        XCTAssertEqual(role("vegan-sausages"), "legumes")
        XCTAssertEqual(role("swordfish-steak"), "seafood")
        XCTAssertEqual(role("sprats-in-oil"), "seafood")
        XCTAssertEqual(role("tuna-in-olive-oil"), "seafood")
        XCTAssertEqual(role("frozen-calamari"), "seafood")
        XCTAssertEqual(role("lamb-s-lettuce"), "vegetables", "not lamb")
        XCTAssertEqual(role("bitter-melon"), "vegetables")
        XCTAssertEqual(role("spaghetti-squash"), "vegetables")
        XCTAssertEqual(role("cauliflower-rice"), "vegetables")
        XCTAssertEqual(role("bean-sprouts"), "vegetables")
        XCTAssertEqual(role("sugar-snap-peas"), "vegetables")
        XCTAssertEqual(role("canned-corn"), "vegetables")
        XCTAssertEqual(role("frozen-strawberries"), "fruits")
        XCTAssertEqual(role("fruit-salad"), "fruits")
        XCTAssertEqual(role("wheat-berries"), "grains")
        XCTAssertEqual(role("fresh-egg-pasta"), "grains", "pasta, not the protein")
        XCTAssertEqual(role("lentil-pasta"), "grains")
        XCTAssertEqual(role("burger-buns"), "grains")
        XCTAssertEqual(role("wheat-biscuits-cereal"), "grains")
        XCTAssertEqual(role("cassava"), "grains", "a starchy root is the plate's carb")
        XCTAssertEqual(role("butter-beans"), "legumes")
        XCTAssertEqual(role("black-eyed-peas"), "legumes")
        XCTAssertEqual(role("yellow-split-peas"), "legumes")
        XCTAssertEqual(role("coconut-milk-drink"), "dairy", "a plant milk")
        XCTAssertEqual(role("goat-milk"), "dairy")
        XCTAssertEqual(role("ayran"), "dairy")
        // Sweets, sauces, drinks, seasonings, fats and cheese play no part.
        for id in ["baklava", "gummy-sweets", "teriyaki-sauce", "tzatziki", "cola", "za-atar", "duck-fat", "halloumi", "fruit-yogurt",
                   "chocolate-milk", "condensed-milk", "rice-pudding", "frozen-lasagne", "doughnuts", "jam", "lemon-juice",
                   "fresh-parsley", "ginger", "protein-pudding", "curd-snack-bar-surelis", "ice-lollies", "sorbet", "hot-chocolate-mix",
                   "peanut-oil", "chestnut-puree", "liver-pate", "fish-fingers", "chicken-noodle-soup", "instant-noodles",
                   "vanilla-yogurt", "frozen-yogurt", "evaporated-milk", "croissants", "brioche", "pancakes", "blueberry-muffins",
                   "pizza-base", "puff-pastry", "kibinai-meat-pastry", "tomato-soup", "lentil-soup", "frozen-chicken-curry-with-rice",
                   "frozen-vegetable-spring-rolls", "frozen-potato-dumplings", "frozen-chicken-nuggets", "frozen-breaded-fish",
                   "frozen-sweet-potato-fries", "surimi-salad", "horseradish", "fresh-basil", "cumin-seeds", "nigella-seeds",
                   "poppy-seeds", "nut-bars", "candied-nuts", "vegan-egg-substitute", "hummus", "ramen-noodles", "honey-hoops-cereal",
                   "coconut-milk", "chocolate-cereal"] {
            XCTAssertNil(role(id), id)
        }
    }

    func testSearchKnowsOtherNamesForFoods() {
        func found(_ q: String) -> Set<String> { Set(CatalogSearch.filter(CatalogItem.all, query: q).map(\.id)) }
        XCTAssertTrue(found("courgette").contains("zucchini"))
        XCTAssertTrue(found("Aubergine").contains("eggplant"))
        XCTAssertTrue(found("beef mince").contains("ground-beef"))
        XCTAssertTrue(found("mince").contains("ground-turkey"))
        XCTAssertTrue(found("prawns").contains("shrimp"))
        XCTAssertTrue(found("yoghurt").contains("greek-yogurt"))
        XCTAssertTrue(found("rocket").contains("arugula"))
        XCTAssertTrue(found("garbanzo").contains("chickpeas-canned"))
        XCTAssertTrue(found("varske").contains("curd-cheese-varske"), "accents don't matter")
        XCTAssertTrue(found("CHICKEN").contains("chicken-breast"))
        XCTAssertEqual(found("").count, CatalogItem.all.count)
        XCTAssertTrue(found("zzzz").isEmpty)
    }

    /// Writes every food with its subgroup, plan role, record, pack and price to /tmp for a read-through.
    func testWritesTheReviewTable() throws {
        _ = NutritionCatalogService.shared
        var lines = ["id\tcategory\tsubgroup\trole\tpack\tprice\trecord\tkcal"]
        for item in CatalogItem.all {
            let food = CartStockLink.food(for: item)
            let role = FallbackData.planRole(name: item.name, category: item.category.rawValue) ?? "-"
            let pack = food.map { String(Int(CartStockLink.packAmount(for: item, food: $0))) } ?? "-"
            lines.append([item.name, item.category.rawValue, item.subgroup, role, pack,
                          String(format: "%.2f", item.estimatedPrice(for: .catalog)), food?.name ?? "-",
                          food.map { String(Int($0.kcal)) } ?? "-"].joined(separator: "\t"))
        }
        let dir = URL(fileURLWithPath: "/tmp/r6-food")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? lines.joined(separator: "\n").write(to: dir.appendingPathComponent("catalogue.tsv"), atomically: true, encoding: .utf8)
        var diet = ["food\thidden for"]
        for item in CatalogItem.all {
            let by = DietaryPreference.allCases.filter { $0.conflicts(name: item.name, category: item.category.rawValue, allergens: item.contents) }
            diet.append(item.name + "\t" + by.map(\.rawValue).joined(separator: " "))
        }
        try? diet.joined(separator: "\n").write(to: dir.appendingPathComponent("diets.tsv"), atomically: true, encoding: .utf8)
    }
}
