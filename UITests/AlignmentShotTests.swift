import XCTest

/// Walks every screen a person can reach and saves a screenshot of each, for checking
/// alignment by eye. Pictures go to `NOURLO_SHOTS_DIR` (pass it as
/// `TEST_RUNNER_NOURLO_SHOTS_DIR=…`); `NOURLO_SHOTS_STYLE` = `dark` or `large` runs the
/// same walk in dark mode or at a large Dynamic Type size (names get that prefix).
/// Nothing here asserts layout: a step that can't be reached is skipped, not failed.
@MainActor
final class AlignmentShotTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
    }

    private var style: String { ProcessInfo.processInfo.environment["NOURLO_SHOTS_STYLE"] ?? "light" }

    private var styleArguments: [String] {
        switch style {
        case "dark": return ["-AppleInterfaceStyle", "Dark"]
        case "large": return ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        default: return ["-AppleInterfaceStyle", "Light"]
        }
    }

    private func launch(_ extra: [String] = [], onboarded: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-NourloUITesting", "YES", "-enabledFeatures_v1", "tracking,meals,groceries,workouts",
                               "-hasSeenWelcome", onboarded ? "YES" : "NO",
                               "-hasCompletedOnboarding", onboarded ? "YES" : "NO",
                               "-aiSharingConsent_v1", "NO", "-bowlGuideVisible_v2", "YES"] + styleArguments + extra
        app.launch()
        if onboarded { _ = app.tabBars.firstMatch.waitForExistence(timeout: 30) }
        return app
    }

    private func pause(_ seconds: TimeInterval = 1) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    private func shot(_ name: String) {
        pause(0.8)
        let screenshot = XCUIScreen.main.screenshot()
        let full = style == "light" ? name : style + "-" + name
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = full
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["NOURLO_SHOTS_DIR"] {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(full + ".png"))
        }
    }

    private func any(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    /// Taps `element` if it shows up; returns whether it did.
    @discardableResult
    private func tapIfThere(_ element: XCUIElement, timeout: TimeInterval = 8, scroll app: XCUIApplication? = nil) -> Bool {
        guard element.waitForExistence(timeout: timeout) else { return false }
        if let app {
            for _ in 0..<10 where !element.isHittable { app.swipeUp(velocity: .slow) }
        }
        guard element.isHittable else { return false }
        element.tap()
        return true
    }

    private func back(_ app: XCUIApplication) {
        let button = app.navigationBars.buttons.firstMatch
        if button.exists && button.isHittable { button.tap() } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        }
        pause(1)
    }

    /// Closes a sheet by dragging it down.
    private func dismissSheet(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        pause(1.2)
    }

    private func scrollShots(_ prefix: String, in app: XCUIApplication, pages: Int = 3) {
        shot(prefix + "-1")
        for page in 2...max(2, pages) {
            app.swipeUp(velocity: .slow)
            shot(prefix + "-\(page)")
        }
    }

    private func openQuickAction(_ action: String, in app: XCUIApplication) -> Bool {
        let row = app.buttons["quickActions." + action].firstMatch
        let more = app.buttons["quickActions.more"].firstMatch
        for _ in 0..<3 {
            if !row.exists { _ = tapIfThere(app.buttons["navigation.quickActions"].firstMatch, timeout: 5) }
            let deadline = Date().addingTimeInterval(4)
            while Date() < deadline {
                if row.exists && row.isHittable { row.tap(); pause(1.5); return true }
                if !row.exists, more.exists, more.isHittable { more.tap() }
                pause(0.3)
            }
        }
        return false
    }

    // MARK: - Home

    func testHome() {
        let app = launch()
        pause(2)
        shot("home-1-top")
        app.swipeUp(velocity: .slow)
        shot("home-2-middle")
        app.swipeUp(velocity: .slow)
        shot("home-3-lower")
        app.swipeUp(velocity: .slow)
        app.swipeUp(velocity: .slow)
        shot("home-4-bottom")
        app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast)
        if tapIfThere(app.buttons["home.insights"]) {
            shot("insights-1")
            app.swipeUp(velocity: .slow)
            shot("insights-2")
            app.swipeUp(velocity: .slow)
            shot("insights-3")
            back(app)
        }
    }

    func testQuickActions() {
        let app = launch()
        if tapIfThere(app.buttons["navigation.quickActions"].firstMatch) {
            pause(1.5)
            shot("quick-actions-1")
            if tapIfThere(app.buttons["quickActions.more"].firstMatch, timeout: 3) {
                pause(1.5)
                shot("quick-actions-2-more")
            }
        }
    }

    func testFoodLogger() {
        let app = launch()
        guard tapIfThere(app.buttons["home.logFood"]) else { return }
        pause(1.5)
        shot("logger-1-open")
        app.swipeUp(velocity: .slow)
        shot("logger-2-scrolled")
        let field = app.searchFields.firstMatch.exists ? app.searchFields.firstMatch : app.textFields.firstMatch
        if field.waitForExistence(timeout: 5) {
            field.tap()
            field.typeText("egg")
            pause(2)
            shot("logger-3-search")
            let food = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'logFood.food.'")).firstMatch
            if tapIfThere(food, timeout: 5) {
                pause(1.5)
                shot("logger-4-portion")
                app.swipeUp(velocity: .slow)
                shot("logger-5-portion-scrolled")
            }
        }
    }

    func testVoiceSheet() {
        let app = launch(["-NourloVoiceTestPhrase", "log 2 eggs and a banana"])
        guard tapIfThere(app.buttons["home.voice"]) else { return }
        pause(4)
        shot("voice-1-review")
        app.swipeUp(velocity: .slow)
        shot("voice-2-scrolled")
    }

    func testMyStock() {
        let app = launch()
        guard openQuickAction("stock", in: app) else { return }
        shot("stock-1")
        app.swipeUp(velocity: .slow)
        shot("stock-2")
    }

    // MARK: - Meals

    func testMeals() {
        let app = launch()
        app.tab("Meals").tap()
        pause(3)
        shot("meals-1-top")
        app.swipeUp(velocity: .slow)
        shot("meals-2-scrolled")
        app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast)
        if tapIfThere(app.buttons["meals.day.2"], timeout: 3) { pause(1); shot("meals-3-day3") }
        let meal = app.buttons.matching(identifier: "mealPlan.meal").firstMatch
        if tapIfThere(meal, timeout: 10) {
            pause(1.5)
            shot("meals-4-expanded")
            let review = app.buttons["mealPlan.reviewRecipeLog"]
            if tapIfThere(review, timeout: 5, scroll: app) {
                pause(2)
                shot("meals-5-recipe-sheet")
                app.swipeUp(velocity: .slow)
                shot("meals-6-recipe-sheet-scrolled")
                let tabs = app.segmentedControls["mealReview.tabs"]
                if tabs.exists, tabs.buttons.count > 1 {
                    tabs.buttons.element(boundBy: 1).tap()
                    pause(1)
                    shot("meals-7-review-tab")
                }
            }
        }
    }

    // MARK: - Shop

    func testShop() {
        let app = launch()
        app.tab("Shop").tap()
        pause(2)
        scrollShots("shop-main", in: app, pages: 4)
        app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast)
        if tapIfThere(app.buttons["shop.catalog"], scroll: app) {
            pause(2)
            shot("shop-catalogue-1")
            app.swipeUp(velocity: .slow)
            shot("shop-catalogue-2")
            if tapIfThere(app.buttons["shop.viewCart"], timeout: 3) {
                pause(1.5)
                shot("shop-cart-from-toast")
                back(app)
            }
            back(app)
        }
        if openQuickAction("cart", in: app) {
            shot("cart-1")
            app.swipeUp(velocity: .slow)
            shot("cart-2")
            dismissSheet(app)
        }
        if openQuickAction("groceries", in: app) {
            shot("checklist-1")
            app.swipeUp(velocity: .slow)
            shot("checklist-2")
        }
    }

    // MARK: - Train

    func testTrain() {
        let app = launch(["-trainExercisesByMuscle_v1", "YES"])
        app.tab("Train").tap()
        pause(2)
        scrollShots("train", in: app, pages: 6)
        app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        if tapIfThere(app.buttons["program.ppl-3"], scroll: app) {
            pause(1.5)
            shot("train-programme-detail-1")
            app.swipeUp(velocity: .slow)
            shot("train-programme-detail-2")
            back(app)
        }
        if tapIfThere(app.buttons["train.programmes.all"], timeout: 3, scroll: app) {
            pause(1.5)
            shot("train-programmes-all")
            back(app)
        }
        let chest = app.buttons["stackPanel.row.muscle.chest"]
        if tapIfThere(chest, timeout: 3, scroll: app) {
            pause(1.5)
            shot("train-exercises-chest")
            let bench = app.buttons["stackPanel.row.chest.bench-press"]
            if tapIfThere(bench, timeout: 5) {
                pause(2)
                shot("train-exercise-guide")
                dismissSheet(app)
            }
        }
        if tapIfThere(app.buttons["train.progress"], timeout: 3, scroll: app) {
            pause(1.5)
            shot("train-progress")
            back(app)
        }
        app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        if tapIfThere(app.buttons["train.generate"], timeout: 3, scroll: app) {
            pause(3)
            shot("train-workout-detail-1")
            app.swipeUp(velocity: .slow)
            shot("train-workout-detail-2")
            back(app)
        }
        if tapIfThere(app.buttons["train.createWorkout"], timeout: 3, scroll: app) {
            pause(1.5)
            shot("train-builder")
        }
    }

    // MARK: - Profile

    func testProfile() {
        let app = launch(["-onlineAIOffered_v1", "YES"])
        guard tapIfThere(app.buttons["home.profile"]) else { return }
        pause(1.5)
        shot("profile-1-main")
        app.swipeUp(velocity: .slow)
        shot("profile-2-main-scrolled")
        app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast)
        let pages = ["profile.card", "profile.category.goals", "profile.category.food", "profile.category.currency",
                     "profile.category.features", "profile.category.appearance", "profile.reminders",
                     "profile.category.ai", "profile.category.data", "profile.category.help"]
        for id in pages {
            let row = app.buttons[id]
            guard tapIfThere(row, timeout: 5, scroll: app) else { continue }
            pause(1.5)
            let name = id.replacingOccurrences(of: "profile.category.", with: "").replacingOccurrences(of: "profile.", with: "")
            shot("profile-page-\(name)-1")
            app.swipeUp(velocity: .slow)
            shot("profile-page-\(name)-2")
            if id == "profile.category.goals", tapIfThere(app.buttons["profile.targets"], timeout: 3, scroll: app) {
                pause(1.5)
                shot("profile-goals-targets")
                back(app)
            }
            if id == "profile.category.goals", tapIfThere(app.buttons["profile.bodyStats"], timeout: 3, scroll: app) {
                pause(1.5)
                shot("profile-goals-bodystats")
                back(app)
            }
            if id == "profile.category.help", tapIfThere(app.buttons["profile.acknowledgements"], timeout: 3, scroll: app) {
                pause(1.5)
                shot("profile-help-acknowledgements")
                back(app)
            }
            back(app)
            app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast)
        }
    }

    // MARK: - Onboarding

    func testOnboarding() {
        let welcome = launch(onboarded: false)
        pause(2)
        shot("onboarding-00-welcome")
        welcome.terminate()
        let steps = ["name", "features", "height", "weight", "activity", "goal", "pace", "diet", "favorites", "week", "alerts"]
        for (index, step) in steps.enumerated() {
            let app = XCUIApplication()
            app.launchArguments = ["-NourloUITesting", "YES", "-enabledFeatures_v1", "tracking,meals,groceries,workouts",
                                   "-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "NO", "-aiSharingConsent_v1", "NO",
                                   "-NourloOnboardingJump", step] + styleArguments
            app.launch()
            pause(step == "favorites" ? 6 : 3)
            shot(String(format: "onboarding-%02d-%@", index + 1, step))
            app.terminate()
        }
    }

    // MARK: - Empty states

    func testEmptyStates() {
        let app = launch(["-NourloEmptyKitchen"])
        pause(2)
        shot("empty-home-1")
        app.swipeUp(velocity: .slow)
        shot("empty-home-2")
        app.tab("Meals").tap()
        pause(2)
        shot("empty-meals")
        app.tab("Shop").tap()
        pause(2)
        shot("empty-shop-1")
        app.swipeUp(velocity: .slow)
        shot("empty-shop-2")
        if openQuickAction("cart", in: app) { shot("empty-cart"); dismissSheet(app) }
        if openQuickAction("groceries", in: app) { shot("empty-checklist"); dismissSheet(app) }
        if openQuickAction("stock", in: app) { shot("empty-stock") }
    }
}
