import XCTest

/// TestFlight B2–B7: the quick-actions button, Home's layout, Reminders off Home,
/// the guided tour and calorie insights. Screenshots are attached to the run (and,
/// with `NOURLO_SHOTS_DIR` set, written there too).
@MainActor
final class HomeLayoutUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO",
                               "-NourloUITesting", "YES", "-bowlGuideVisible_v2", "YES",
                               "-enabledFeatures_v1", "tracking,meals,groceries,workouts"] + extra
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 20))
        return app
    }

    private func capture(_ name: String) {
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["NOURLO_SHOTS_DIR"] {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
        }
    }

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    /// Scrolls Home until `id` is fully on screen above the tab bar.
    private func scrollTo(_ id: String, in app: XCUIApplication) {
        let target = element(id, in: app)
        let bar = app.tabBars.firstMatch
        for _ in 0..<12 {
            if target.exists, target.isHittable, target.frame.maxY < bar.frame.minY - 8, target.frame.minY > 90 { return }
            app.swipeUp(velocity: .slow)
        }
    }

    /// B2/B3(a): Nourlo at the top is quick actions; B5: no bell. UX review N07, N21: the calorie
    /// card, the next meal, one grocery line and one optional line; no quests unless turned on (N15).
    func testHomeShowsWhatToDoNext() {
        let app = launch(["-dailyQuests_v1", "NO"])
        XCTAssertTrue(app.buttons["navigation.quickActions"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["home.reminders"].exists, "the bell is gone from Home")
        XCTAssertTrue(app.buttons["home.insights"].exists)
        XCTAssertTrue(app.buttons["home.logFood"].exists)
        XCTAssertTrue(app.buttons["home.voice"].exists, "the microphone sits beside Log food")
        XCTAssertFalse(app.staticTexts["Grocery estimates"].exists)
        capture("n07-home-1-hero")
        scrollTo("home.seeTodaysPlan", in: app)
        XCTAssertTrue(element("home.seeTodaysPlan", in: app).exists)
        XCTAssertFalse(element("home.mealsSection", in: app).exists, "no list of every meal on Home")
        capture("n07-home-2-next-meal")
        scrollTo("home.groceryLine", in: app)
        XCTAssertTrue(element("home.groceryLine", in: app).exists)
        XCTAssertFalse(element("home.grocerySummary", in: app).exists, "one grocery line, not the big card")
        XCTAssertTrue(element("home.workoutLine", in: app).exists, "today's workout is the optional line")
        XCTAssertFalse(element("home.quests", in: app).exists, "quests are off unless turned on")
        capture("n07-home-3-lines")
        // View list opens Shop; See today's plan opens Meals.
        element("home.groceryLine", in: app).tap()
        let selected = NSPredicate(format: "isSelected == true")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: selected, object: app.tab("Shop"))], timeout: 5), .completed)
        app.tab("Home").tap()
        scrollTo("home.seeTodaysPlan", in: app)
        element("home.seeTodaysPlan", in: app).tap()
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: selected, object: app.tab("Meals"))], timeout: 5), .completed)
    }

    /// UX review N15: with quests on, the card counts days this week, never a streak.
    func testQuestsCardCountsDaysThisWeek() {
        let app = launch(["-dailyQuests_v1", "YES"])
        scrollTo("home.quests", in: app)
        XCTAssertTrue(element("home.quests", in: app).exists)
        XCTAssertFalse(app.staticTexts["Start a streak"].exists)
        XCTAssertFalse(element("quests.streak", in: app).exists)
        XCTAssertFalse(element("home.workoutLine", in: app).exists, "one optional line: the quests")
        XCTAssertFalse(element("quest.budget", in: app).exists, "no quest rewards shopping")
        capture("n15-home-quests")
    }

    /// Tracking off: the next meal leads Home; meals off too: the groceries do.
    func testHomeLeadsWithWhatThePersonUses() {
        let noTracking = launch(["-enabledFeatures_v1", "meals,groceries,workouts", "-dailyQuests_v1", "NO"])
        XCTAssertTrue(element("home.nextMealCard", in: noTracking).waitForExistence(timeout: 10))
        XCTAssertFalse(noTracking.buttons["home.logFood"].exists)
        capture("n07-home-no-tracking")
        noTracking.terminate()
        let groceries = launch(["-enabledFeatures_v1", "groceries,workouts", "-dailyQuests_v1", "NO"])
        XCTAssertTrue(element("home.grocerySummary", in: groceries).waitForExistence(timeout: 10))
        XCTAssertTrue(element("home.workoutLine", in: groceries).exists)
        XCTAssertFalse(element("home.nextMealCard", in: groceries).exists)
        capture("n07-home-groceries-lead")
    }

    /// B3(b): My Stock from quick actions, Meals' header and Shop.
    func testMyStockIsReachableFromQuickActionsMealsAndShop() {
        let app = launch()
        app.buttons["navigation.quickActions"].tap()
        // At home waits behind "More" in Nourlo's menu (UX review N09).
        XCTAssertTrue(app.buttons["quickActions.more"].waitForExistence(timeout: 5))
        app.buttons["quickActions.more"].tap()
        XCTAssertTrue(app.buttons["quickActions.stock"].waitForExistence(timeout: 5))
        capture("b3-quick-actions-grid")
        app.buttons["quickActions.done"].tap()
        app.tab("Meals").tap()
        XCTAssertTrue(app.navigationBars.buttons["At home"].waitForExistence(timeout: 8))
        capture("b3-meals-header-stock")
        app.tab("Shop").tap()
        let shopStock = app.descendants(matching: .any)["At home"].firstMatch
        for _ in 0..<6 where !(shopStock.exists && shopStock.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(shopStock.exists)
        capture("b3-shop-stock")
    }

    /// B7: Home → Calorie insights, with the chart, streak and both ranges.
    func testCalorieInsightsOpenFromHome() {
        let app = launch()
        app.buttons["home.insights"].tap()
        XCTAssertTrue(app.navigationBars["Calorie insights"].waitForExistence(timeout: 5))
        XCTAssertTrue(element("insights.chart", in: app).exists)
        XCTAssertTrue(element("insights.streak", in: app).exists)
        capture("b7-insights-7-days")
        let month = app.buttons["30 days"]
        for _ in 0..<3 where !month.isSelected { month.tap(); sleep(1) }
        XCTAssertTrue(month.isSelected)
        capture("b7-insights-30-days")
        app.swipeUp(velocity: .slow)
        XCTAssertTrue(element("insights.macros", in: app).waitForExistence(timeout: 3))
        capture("b7-insights-macros")
        app.navigationBars.buttons.firstMatch.tap()
        // The week chart on the calorie card opens the same page.
        XCTAssertTrue(app.buttons["home.weekChart"].waitForExistence(timeout: 5))
        app.buttons["home.weekChart"].tap()
        XCTAssertTrue(app.navigationBars["Calorie insights"].waitForExistence(timeout: 5))
    }

    /// B6 and the owner's asks of 28 Nov and 2 Dec: Nourlo walks through the app once, in ten steps at most, then never comes back by itself.
    func testGuidedTourRunsOnceThroughEveryPage() {
        let app = launch(["-NourloShowTour", "YES", "-guidedTourSeen_v1", "NO"])
        let title = app.staticTexts["tour.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        var titles: [String] = []
        for step in 1...45 {
            guard title.waitForExistence(timeout: 5) else { break }
            let label = title.label
            titles.append(label)
            if [1, 2, 11, 16, 21, 26, 29].contains(step) {
                sleep(1)
                capture("b6-tour-step-\(step)")
            }
            // The next step (or the end of the tour) before reading its title. The words
            // change when the light reaches the next part, so give it a moment; a tap that
            // lands while the bubble is still gliding can miss, so tap once more if nothing moved.
            let moved = NSPredicate(format: "exists == false OR label != %@", label)
            app.buttons["tour.next"].tap()
            if XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: moved, object: title)], timeout: 8) != .completed {
                let next = app.buttons["tour.next"]
                if next.exists, title.exists, title.label == label { next.tap() }
                XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: moved, object: title)], timeout: 20),
                               .completed, "stuck on step \(step): \(label)")
            }
        }
        XCTAssertEqual(titles.first, "Hi, I'm Nourlo!")
        XCTAssertEqual(titles.last, "That's everything!")
        for page in ["Calories today", "Log food", "A meal", "To buy and At home", "Build a workout", "I'm your shortcut"] {
            XCTAssertTrue(titles.contains(page), "the tour covers \(page)")
        }
        XCTAssertLessThanOrEqual(titles.count, 10, "ten steps at most across the app")
        XCTAssertFalse(title.waitForExistence(timeout: 2), "Done ends the tour")
        app.terminate()
        let again = launch(["-NourloShowTour", "YES"])
        XCTAssertFalse(again.staticTexts["tour.title"].waitForExistence(timeout: 4), "shown once")
    }

    /// Home only scrolls up and down: a sideways drag must not move the page.
    func testHomeDoesNotSlideSideways() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-NourloUITesting", "YES",
                               "-aiSharingConsent_v1", "NO", "-enabledFeatures_v1", "tracking,meals,groceries,workouts"]
        app.launch()
        let insights = app.buttons["home.insights"]
        XCTAssertTrue(insights.waitForExistence(timeout: 20))
        let before = insights.frame.minX
        for (from, to) in [(0.8, 0.2), (0.2, 0.8)] {
            let a = app.coordinate(withNormalizedOffset: CGVector(dx: from, dy: 0.45))
            let b = app.coordinate(withNormalizedOffset: CGVector(dx: to, dy: 0.47))
            a.press(forDuration: 0.05, thenDragTo: b, withVelocity: .slow, thenHoldForDuration: 0.4)
            XCTAssertEqual(insights.frame.minX, before, accuracy: 1, "the page moved sideways")
        }
    }
}
