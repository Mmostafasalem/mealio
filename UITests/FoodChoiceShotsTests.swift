import XCTest

/// Screens of the diet list, "What do you like to eat?", "Your foods" and Shop's catalogue,
/// checked and written to /tmp/r6-food for review.
@MainActor
final class FoodChoiceShotsTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    private func shot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        let dir = URL(fileURLWithPath: "/tmp/r6-food")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? screenshot.pngRepresentation.write(to: dir.appendingPathComponent(name + ".png"))
    }

    private func settle(_ seconds: TimeInterval = 1.2) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    /// Onboarding opened straight on `step` with these diets.
    private func open(_ step: String, diets: String, edit: Bool = false, likes: String? = "default") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-NourloUITesting", "YES", "-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "NO",
                               "-aiSharingConsent_v1", "NO", "-enabledFeatures_v1", "tracking,meals,groceries,workouts",
                               "-NourloOnboardingJump", step, "-NourloOnboardingDiets", diets]
        if let likes { app.launchArguments += ["-NourloOnboardingLikes", likes] }
        if edit { app.launchArguments += ["-NourloOnboardingEditFoods", "YES"] }
        app.launch()
        return app
    }

    private func tapWhenThere(_ element: XCUIElement, _ what: String) {
        XCTAssertTrue(element.waitForExistence(timeout: 20), what)
        element.tap()
    }

    func testDietScreenIsGroupedWithoutTicks() {
        let app = open("diet", diets: "vegetarian,peanut_allergy", likes: nil)
        let vegan = app.buttons["onboarding.diet.vegan"].firstMatch
        XCTAssertTrue(vegan.waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["onboarding.diet.vegetarian"].firstMatch.isSelected)
        settle()
        shot("diet-1-top")
        // Choosing vegan turns vegetarian off, and says so.
        vegan.tap()
        let off = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == false"),
                                            object: app.buttons["onboarding.diet.vegetarian"].firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [off], timeout: 10), .completed, "vegan turns vegetarian off")
        settle()
        shot("diet-2-vegan-turns-vegetarian-off")
        app.swipeUp(velocity: .slow)
        settle()
        shot("diet-3-allergies")
        app.swipeUp(velocity: .slow)
        settle()
        shot("diet-4-health-goals")
    }

    func testLikesStep() {
        let app = open("likes", diets: "", likes: nil)
        let fruit = app.buttons["likes.chip.fruit"]
        XCTAssertTrue(fruit.waitForExistence(timeout: 20))
        XCTAssertTrue(fruit.isSelected)
        XCTAssertTrue(app.buttons["likes.chip.italian"].exists || app.buttons["likes.surprise"].exists)
        settle()
        shot("likes-1-omnivore")
        app.buttons["likes.chip.seafood"].firstMatch.tap()
        settle(0.6)
        app.swipeUp(velocity: .slow)
        settle()
        shot("likes-2-cuisines")
        let next = app.buttons["onboarding.likes.continue"]
        XCTAssertTrue(next.label.hasPrefix("Continue with"), next.label)
        next.tap()
        XCTAssertTrue(app.buttons["onboarding.favorites.finish"].waitForExistence(timeout: 30), "Your foods follows")
        settle()
        shot("likes-3-your-foods-after")
    }

    func testLikesStepForAVegan() {
        let app = open("likes", diets: "vegan", likes: nil)
        XCTAssertTrue(app.buttons["likes.chip.tofu"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["likes.chip.chicken"].exists, "no meat chips for a vegan")
        XCTAssertFalse(app.buttons["likes.chip.fish"].exists)
        settle()
        shot("likes-4-vegan")
    }

    private func yourFoods(_ diets: String, _ name: String, contains: [String], lacks: [String]) {
        let app = open("favorites", diets: diets)
        let finish = app.buttons["onboarding.favorites.finish"]
        XCTAssertTrue(finish.waitForExistence(timeout: 30))
        XCTAssertTrue(finish.label.hasPrefix("Continue with"), finish.label)
        settle(1.5)
        for id in contains { XCTAssertTrue(app.buttons["favorite.item." + id].exists, "\(name): \(id)") }
        for id in lacks { XCTAssertFalse(app.buttons["favorite.item." + id].exists, "\(name): \(id)") }
        shot("foods-\(name)")
    }

    func testYourFoodsForOmnivoreVeganAndPescatarian() {
        yourFoods("", "omnivore", contains: ["chicken-breast", "salmon-fillet", "eggs-10", "oats", "banana"], lacks: [])
        yourFoods("vegan", "vegan", contains: ["tofu", "oat-milk", "red-lentils"], lacks: ["chicken-breast", "greek-yogurt", "eggs-10"])
        yourFoods("pescatarian", "pescatarian", contains: ["salmon-fillet", "eggs-10"], lacks: ["chicken-breast", "ground-beef"])
    }

    func testHiddenForYourDietAndABigCategory() {
        let app = open("favorites", diets: "vegan", edit: true)
        XCTAssertTrue(app.buttons["onboarding.favorites.finish"].waitForExistence(timeout: 30))
        let line = app.descendants(matching: .any)["favorites.hiddenLine"].firstMatch
        let list = app.scrollViews["favorites.list"]
        for _ in 0..<8 where !(line.exists && line.isHittable) { list.swipeUp(velocity: .slow) }
        XCTAssertTrue(line.waitForExistence(timeout: 10))
        settle()
        shot("hidden-1-line")
        tapWhenThere(app.buttons["favorites.showHidden"].firstMatch, "Show anyway")
        settle(3)
        shot("hidden-2-shown")
        // A section of the bigger catalogue.
        let veg = app.buttons["favorites.section.vegetables"].firstMatch
        for _ in 0..<4 where !veg.isHittable { app.swipeUp(velocity: .slow) }
        tapWhenThere(veg, "Vegetables")
        XCTAssertTrue(app.buttons["favorites.selectAll.Leafy greens"].waitForExistence(timeout: 15))
        settle()
        shot("category-1-vegetables")
        app.swipeUp(velocity: .slow)
        settle()
        shot("category-2-vegetables-more")
    }

    func testShopCatalogueCountAndDietLine() {
        let app = XCUIApplication()
        app.launchArguments = ["-NourloUITesting", "YES", "-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES",
                               "-aiSharingConsent_v1", "NO", "-enabledFeatures_v1", "tracking,meals,groceries,workouts",
                               "-selectedDietaryFilters", "(vegetarian)"]
        app.launch()
        tapWhenThere(app.tab("Shop"), "Shop tab")
        tapWhenThere(app.buttons["shop.catalog"].firstMatch, "catalogue")
        let line = app.descendants(matching: .any)["shop.hiddenLine"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 15))
        XCTAssertTrue(app.searchFields.firstMatch.placeholderValue?.hasPrefix("Search ") ?? false,
                      app.searchFields.firstMatch.placeholderValue ?? "no search field")
        settle()
        shot("shop-1-catalogue")
        tapWhenThere(app.buttons["shop.showHidden"].firstMatch, "Show all")
        settle()
        shot("shop-2-show-all")
        let search = app.searchFields.firstMatch
        search.tap()
        if !app.keyboards.firstMatch.waitForExistence(timeout: 5) { search.tap() }
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the search field takes typing")
        search.typeText("courgette")
        settle(1)
        XCTAssertTrue(app.staticTexts["Zucchini"].waitForExistence(timeout: 10), "another name finds it")
        shot("shop-3-search-courgette")
    }
}
