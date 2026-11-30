import XCTest

/// Screenshots of the Meals area for the polish pass: the meal plan (top, scrolled, a meal
/// open, another day), the review-and-log sheet with its recipe tab, My Stock and a stock
/// item, Cook with what I have, a cookbook recipe and "I cooked this", the empty kitchen,
/// and "Add a recipe" (paste and review). Pictures go to `NOURLO_SHOTS_DIR`;
/// `NOURLO_SHOTS_STYLE` = `light`, `dark`, `large` (accessibility XL text), `de` or `ar`.
/// The last three take the main screens only.
@MainActor
final class PolishMealsShotTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
    }

    private var style: String { ProcessInfo.processInfo.environment["NOURLO_SHOTS_STYLE"] ?? "light" }
    /// Light and dark take every screen; the other styles the main ones.
    private var full: Bool { style == "light" || style == "dark" }

    private var styleArguments: [String] {
        switch style {
        case "dark": return ["-AppleInterfaceStyle", "Dark", "-appearanceOverride_v1", "dark", "-voiceLanguage_v1", "en"]
        case "large": return ["-AppleInterfaceStyle", "Light", "-voiceLanguage_v1", "en",
                              "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        case "de", "ar": return ["-AppleInterfaceStyle", "Light", "-voiceLanguage_v1", style]
        default: return ["-AppleInterfaceStyle", "Light", "-voiceLanguage_v1", "en"]
        }
    }

    private func launch(empty: Bool, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-NourloUITesting", "YES", "-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES",
                               "-enabledFeatures_v1", "tracking,meals,groceries,workouts", "-aiSharingConsent_v1", "NO"]
            + (empty ? ["-NourloEmptyKitchen"] : []) + extra + styleArguments
        app.launch()
        return app
    }

    private func pause(_ seconds: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    private func shot(_ name: String) {
        pause(1)
        let dir = ProcessInfo.processInfo.environment["NOURLO_SHOTS_DIR"] ?? NSTemporaryDirectory()
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(style)-\(name).png"))
    }

    private func element(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func first(_ prefix: String, _ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
    }

    /// Taps until `next` shows (a tap while something is still settling can be lost).
    private func tap(_ button: XCUIElement, until next: XCUIElement, tries: Int = 4) -> Bool {
        for _ in 0..<tries {
            if button.exists, button.isHittable { button.tap() }
            if next.waitForExistence(timeout: 8) { return true }
        }
        return next.exists
    }

    private func openMeals(_ app: XCUIApplication) -> Bool {
        let meals = app.tabBars.buttons.element(boundBy: 1)
        guard meals.waitForExistence(timeout: 60) else { return false }
        let day = element("meals.day.0", app)
        for _ in 0..<4 {
            if meals.isHittable { meals.tap() }
            if day.waitForExistence(timeout: 10) { return true }
            // A sheet (the weekly fresh-start question) may be in the way.
            if app.buttons["Not now"].exists { app.buttons["Not now"].tap() }
            shot("debug-meals")
        }
        return day.exists
    }

    private func toTop(_ app: XCUIApplication) {
        for _ in 0..<4 { app.swipeDown(velocity: .fast) }
        pause(0.5)
    }

    private func openStock(_ app: XCUIApplication) -> Bool {
        // By identifier: the label is translated in German and Arabic.
        let stock = app.buttons["meals.stock"].firstMatch
        guard stock.waitForExistence(timeout: 10) else { return false }
        return tap(stock, until: element("stock.add", app))
    }

    private func back(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        pause(1)
    }

    func testMealsFilled() {
        // A filled kitchen: a few foods in My Stock (one long name), so the stock list,
        // its item sheet and Cook with what I have have something to show.
        let app = launch(empty: false, extra: ["-NourloSeedStock",
            "Pasta, dry, enriched=500|Bananas, raw=600|Bread, whole-wheat, commercially prepared=600:20:slice|Veggie burger, on bun=440"])
        guard openMeals(app) else { return XCTFail("Meals did not open") }
        let meal = app.buttons.matching(identifier: "mealPlan.meal").firstMatch
        _ = meal.waitForExistence(timeout: 30)
        pause(2)
        shot("meals-1")
        app.swipeUp(velocity: .slow)
        shot("meals-2")
        if full {
            app.swipeUp(velocity: .slow)
            shot("meals-3")
            app.swipeUp(velocity: .slow)
            shot("meals-4")
        }
        toTop(app)

        // A meal open.
        let review = app.buttons["mealPlan.reviewRecipeLog"]
        if tap(meal, until: review) {
            pause(1.5)
            shot("meal-open")
            for _ in 0..<4 where !review.isHittable { app.swipeUp() }
            if full { shot("meal-open-2") }
            // The review-and-log sheet.
            let tabs = app.segmentedControls["mealReview.tabs"]
            if tap(review, until: tabs) {
                pause(1.5)
                shot("review-1")
                if full {
                    app.collectionViews.firstMatch.swipeUp()
                    shot("review-2")
                }
                let recipe = tabs.buttons.element(boundBy: 1)
                for _ in 0..<4 where !recipe.isSelected { recipe.tap(); pause(1) }
                if element("recipe.cookbook", app).waitForExistence(timeout: 30) {
                    pause(1)
                    shot("review-recipes")
                }
                app.navigationBars.buttons.element(boundBy: app.navigationBars.buttons.count - 1).tap()
                pause(1.5)
            }
        }
        toTop(app)

        if full {
            let day = element("meals.day.3", app)
            if day.exists { day.tap(); pause(1.5); shot("meals-day3") }
            let today = element("meals.day.0", app)
            if today.exists { today.tap(); pause(1) }
        }

        // My Stock, a stock item, Cook with what I have, a recipe.
        guard openStock(app) else { return XCTFail("My Stock did not open") }
        pause(1)
        shot("stock-1")
        if full {
            app.swipeUp(velocity: .slow)
            shot("stock-2")
            toTop(app)
            let item = first("stock.item.", app)
            if item.exists {
                item.tap()
                if element("stock.amount", app).waitForExistence(timeout: 8) {
                    shot("stock-item")
                    app.swipeUp(velocity: .slow)
                    shot("stock-item-2")
                    app.navigationBars.buttons.firstMatch.tap()
                    pause(1.5)
                }
            }
        }
        let cook = element("stock.cook", app)
        let firstRecipe = first("cookbook.recipe.", app)
        if tap(cook, until: firstRecipe) {
            pause(2)
            shot("cook-1")
            if full {
                app.swipeUp(velocity: .slow)
                shot("cook-2")
                toTop(app)
            }
            let cooked = app.buttons["cookbook.cooked"]
            // The recipe page is a lazy list: wait for the list row to leave instead.
            firstRecipe.tap()
            if firstRecipe.waitForNonExistence(timeout: 10) {
                pause(1.5)
                shot("recipe-1")
                app.swipeUp(velocity: .slow)
                shot("recipe-2")
                if full {
                    for _ in 0..<8 where !cooked.isHittable { app.swipeUp() }
                    shot("recipe-3")
                    if tap(cooked, until: app.buttons["cookbook.log"]) {
                        pause(1.5)
                        shot("cooked-sheet")
                        app.buttons["Cancel"].firstMatch.tap()
                        pause(1)
                    }
                }
            }
        }
    }

    func testMealsEmpty() {
        guard full else { return }
        let app = launch(empty: true)
        guard openMeals(app) else { return XCTFail("Meals did not open") }
        _ = element("meals.addMissing", app).waitForExistence(timeout: 20)
        pause(2)
        shot("empty-meals-1")
        app.swipeUp(velocity: .slow)
        shot("empty-meals-2")
        toTop(app)
        guard openStock(app) else { return XCTFail("My Stock did not open") }
        pause(1)
        shot("empty-stock")
        let cook = element("stock.cook", app)
        if cook.exists {
            cook.tap()
            pause(3)
            shot("empty-cook")
        }
    }

    func testRecipeImport() {
        let recipe = "Spaghetti bolognese|Serves 4|Ingredients|400 g spaghetti|500 g minced beef|1 onion|2 tbsp olive oil|400 g chopped tomatoes|Salt to taste|Method|Cook everything."
        let app = launch(empty: true, extra: ["-NourloRecipeTestText", recipe, "-NourloSeedStock", "Pasta, dry, enriched=500"])
        let plus = app.buttons["navigation.quickActions"].firstMatch
        guard plus.waitForExistence(timeout: 60) else { return XCTFail("no quick actions") }
        let row = app.buttons["quickActions.logFood"].firstMatch
        // Log food waits behind "More" in Nourlo's menu (UX review N09).
        let more = app.buttons["quickActions.more"].firstMatch
        for _ in 0..<3 where !row.exists {
            if !more.exists { plus.tap(); _ = more.waitForExistence(timeout: 5) }
            if more.exists, more.isHittable { more.tap() }
            _ = row.waitForExistence(timeout: 5)
        }
        let add = app.buttons["logFood.addRecipe"]
        guard tap(row, until: add) else { return XCTFail("Add Food did not open") }
        // At the largest text sizes the button sits further down the sheet.
        for _ in 0..<5 where !add.isHittable { app.swipeUp(velocity: .slow) }
        let read = app.buttons["recipe.read"]
        guard tap(add, until: read) else { return XCTFail("Add a recipe did not open") }
        pause(1)
        shot("import-input")
        if full {
            let link = app.segmentedControls["recipe.source"].buttons.element(boundBy: 1)
            if link.exists { link.tap(); shot("import-link") }
            let photo = app.segmentedControls["recipe.source"].buttons.element(boundBy: 2)
            if photo.exists { photo.tap(); shot("import-photo") }
            let text = app.segmentedControls["recipe.source"].buttons.element(boundBy: 0)
            if text.exists { text.tap(); pause(1) }
        }
        let servings = element("recipe.servings", app)
        guard tap(read, until: servings) else { return XCTFail("recipe was not read") }
        pause(1.5)
        shot("import-review-1")
        app.swipeUp(velocity: .slow)
        shot("import-review-2")
        if full {
            app.swipeUp(velocity: .slow)
            shot("import-review-3")
            app.swipeUp(velocity: .slow)
            shot("import-review-4")
            let done = element("recipe.done", app)
            if tap(app.buttons["recipe.logToolbar"], until: done) { shot("import-done") }
        }
    }
}
