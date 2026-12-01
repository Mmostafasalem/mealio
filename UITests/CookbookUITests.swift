import XCTest

/// Food in stock shows the recipes it can make; a recipe opens with its credit, and "I cooked this" logs it.
@MainActor
final class CookbookUITests: XCTestCase {
    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }

    func testCookWithWhatIHave() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO", "-enabledFeatures_v1", "tracking,meals,groceries,workouts",
                               "-NourloUITesting", "YES", "-NourloEmptyKitchen",
                               // Food At home (the Shopping list only fills it once food is bought).
                               "-NourloSeedStock", "Egg, whole, raw, fresh=600|Milk, reduced fat (2%)=1000|Bananas, raw=500|Rice, white, long-grain, regular, raw, enriched=1000|Potatoes, flesh and skin, raw=1000"]
        app.launch()

        app.tab("Meals").tap()
        let atHome = app.navigationBars.buttons["At home"]
        XCTAssertTrue(atHome.waitForExistence(timeout: 15))
        atHome.tap()
        let cook = app.buttons["stock.cook"]
        XCTAssertTrue(cook.waitForExistence(timeout: 10))
        cook.tap()

        let first = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cookbook.recipe.'")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 20), "food in stock suggests recipes")
        shot("cookbook-list")
        first.tap()

        let cooked = app.buttons["cookbook.cooked"]
        XCTAssertTrue(app.staticTexts["Ingredients"].waitForExistence(timeout: 10) || cooked.waitForExistence(timeout: 1))
        shot("cookbook-recipe")
        for _ in 0..<8 where !cooked.isHittable { app.swipeUp() }
        XCTAssertTrue(app.descendants(matching: .any)["cookbook.credit"].exists, "the Wikibooks credit stays under every recipe")
        shot("cookbook-method")
        cooked.tap()

        let log = app.buttons["cookbook.log"]
        XCTAssertTrue(log.waitForExistence(timeout: 5))
        shot("cookbook-cooked")
        log.tap()
        XCTAssertFalse(log.waitForExistence(timeout: 2))
    }

    /// Add Food finds Wikibooks recipes by name and logs a serving; the browse list opens recipes.
    func testAddFoodOffersWikibooksRecipes() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO", "-enabledFeatures_v1", "tracking,meals,groceries,workouts",
                               "-NourloUITesting", "YES"]
        app.launch()
        let plus = app.buttons["navigation.quickActions"]
        XCTAssertTrue(plus.waitForExistence(timeout: 10))
        let logFood = app.buttons["quickActions.logFood"].firstMatch
        // Log food waits behind "More" in Nourlo's menu (UX review N09).
        let more = app.buttons["quickActions.more"].firstMatch
        for _ in 0..<3 where !logFood.exists {
            if !more.exists { plus.tap(); _ = more.waitForExistence(timeout: 3) }
            if more.exists, more.isHittable { more.tap() }
            _ = logFood.waitForExistence(timeout: 3)
        }
        // A tap while the quick-actions sheet is still sliding up is lost; tap again until Add Food opens.
        let browse = app.buttons["logFood.browseRecipes"]
        for _ in 0..<3 where !browse.exists {
            if logFood.exists && logFood.isHittable { logFood.tap() }
            if browse.waitForExistence(timeout: 8) { break }
        }
        XCTAssertTrue(browse.waitForExistence(timeout: 20))
        shot("logfood-recipes-entry")

        let search = app.textFields["logFood.search"]
        // The sheet may still be settling; tap until the field really has focus, then type.
        let focused = NSPredicate(format: "hasKeyboardFocus == true")
        for _ in 0..<4 {
            search.tap()
            if XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: focused, object: search)], timeout: 2) == .completed { break }
        }
        search.typeText("omelette")
        let recipe = app.buttons["logFood.food.cookbook:cheese-omelette"]
        XCTAssertTrue(recipe.waitForExistence(timeout: 10), "recipes show up in the food search")
        shot("logfood-recipe-search")
        recipe.tap()
        let add = app.buttons["logFood.addServing"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        shot("logfood-recipe-serving")
        add.tap()
        // The button shows "Added" for a moment, then the sheet closes.
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: add)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 30), .completed, "the serving is logged and the sheet closes")
    }
}
