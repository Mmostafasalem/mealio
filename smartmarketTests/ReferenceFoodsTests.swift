import XCTest
@testable import smartmarket

/// Foods from other countries' official tables (`ReferenceFoods.json`).
@MainActor
final class ReferenceFoodsTests: XCTestCase {
    func testEveryReferenceFoodIsValidAndNamesItsTable() {
        let foods = NutritionDatabase.loadReference()
        XCTAssertGreaterThan(foods.count, 6000)
        XCTAssertEqual(Set(foods.map(\.id)).count, foods.count, "ids are unique")
        for dataset in ["ciqual", "cofid", "mext", "bls", "frida", "matvaretabellen", "livsmedelsverket"] {
            let some = foods.filter { $0.dataset == dataset }
            XCTAssertGreaterThan(some.count, 1000, dataset)
            XCTAssertNotEqual(some[0].referenceCountry, "food table", dataset)
            let food = some[0]
            XCTAssertEqual(food.source, .reference)
            XCTAssertTrue(food.id.hasPrefix("reference:\(dataset)-"))
            XCTAssertNotEqual(food.sourceName, "National food table", "\(dataset) has its own credit")
            XCTAssertNotNil(food.sourceURL)
            XCTAssertFalse(food.sourceExplanation.isEmpty)
        }
        XCTAssertTrue(foods.allSatisfy { $0.basis == .grams && $0.isValid })
    }

    func testAReferenceFoodSurvivesSavingAndLoading() async throws {
        await NutritionCatalogService.shared.loadReference()
        let food = try XCTUnwrap(NutritionDatabase.loadReference().first { $0.dataset == "ciqual" })
        let decoded = try JSONDecoder().decode(NutritionFood.self, from: JSONEncoder().encode(food))
        XCTAssertEqual(decoded, food)
        XCTAssertEqual(NutritionCatalogService.shared.find(food.id), food)
    }

    func testTheLoggerSearchAddsReferenceFoodsAfterTheUsualOnes() async {
        let catalog = NutritionCatalogService.shared
        await catalog.loadReference()
        // A French cheese the USDA list doesn't have.
        let comte = catalog.searchEverything("comté")
        XCTAssertTrue(comte.contains { $0.source == .reference && $0.dataset == "ciqual" })
        // A common word: the usual foods lead, reference foods take the last places, 60 in all.
        let bread = catalog.searchEverything("bread")
        XCTAssertEqual(bread.count, 60)
        XCTAssertNotEqual(bread.first?.source, .reference)
        let firstReference = try? XCTUnwrap(bread.firstIndex { $0.source == .reference })
        XCTAssertEqual(firstReference, 60 - NutritionCatalogService.referencePlaces)
        XCTAssertTrue(bread.suffix(NutritionCatalogService.referencePlaces).allSatisfy { $0.source == .reference })
        // French and Japanese names find their foods.
        XCTAssertTrue(catalog.searchEverything("lieu noir").contains { $0.dataset == "ciqual" })
        XCTAssertTrue(catalog.searchEverything("えだまめ").contains { $0.dataset == "mext" })
    }

    func testVoiceSiriAndThePlanKeepReadingTheUsualFoodsOnly() async {
        let catalog = NutritionCatalogService.shared
        await catalog.loadReference()
        XCTAssertTrue(catalog.referenceLoaded)
        for word in ["bread", "rice", "cheese", "comté", "natto"] {
            XCTAssertFalse(catalog.searchLocal(word).contains { $0.source == .reference }, word)
            XCTAssertFalse(catalog.searchIngredients(word).contains { $0.source == .reference }, word)
        }
        XCTAssertFalse(catalog.foods.contains { $0.source == .reference })
    }
}

/// Household portions (`FoodPortions.json`), from USDA and Matvaretabellen.
final class FoodPortionsTests: XCTestCase {
    func testCommonFoodsHaveTheirPortions() {
        // Pizza from a restaurant, thin crust: a large slice is 86 g.
        XCTAssertTrue(FoodPortions.portions(for: "usda:2708615").contains { $0.name == "1 piece, large pizza" && $0.grams == 86 })
        XCTAssertEqual(FoodPortions.portions(for: "usda:2707408").first?.name, "1 patty", "falafel")
        XCTAssertTrue(FoodPortions.portions(for: "usda:2706166").contains { $0.name == "1 regular" && $0.grams == 57 }, "hot dog")
        XCTAssertTrue(FoodPortions.portions(for: "usda:2705709").contains { $0.name == "1 slice" && $0.grams == 21 }, "cheddar")
        XCTAssertTrue(FoodPortions.portions(for: "usda:2705709").allSatisfy { !$0.name.lowercased().contains("quantity not specified") })
        XCTAssertTrue(FoodPortions.portions(for: "usda:does-not-exist").isEmpty)
    }
}
