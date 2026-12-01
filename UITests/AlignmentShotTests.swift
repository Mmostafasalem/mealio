import XCTest

/// Walks every screen a person can reach and saves a screenshot of each, for checking
/// alignment by eye. Pictures go to `NOURLO_SHOTS_DIR` (pass it as
/// `TEST_RUNNER_NOURLO_SHOTS_DIR=…`); `NOURLO_SHOTS_STYLE` = `dark` or `large` runs the
/// same walk in dark mode or at a large Dynamic Type size (names get that prefix).
///
/// Every picture is taken only once a marker that exists on the intended screen alone
/// (its title or one of its controls) is on screen. When it isn't, the test fails and
/// no picture is saved, so a screenshot of the wrong screen can't pass for the right one.
@MainActor
final class AlignmentShotTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
    }

    /// Something only the intended screen shows.
    enum Mark {
        case id(String)       // an accessibility identifier
        case title(String)    // a navigation bar with this title
        case text(String)     // a static text or button with exactly this label, for content only one page has
        case textLike(String) // a static text whose label matches this regular expression
    }

    private var style: String { ProcessInfo.processInfo.environment["NOURLO_SHOTS_STYLE"] ?? "light" }

    private var styleArguments: [String] {
        switch style {
        case "dark": return ["-AppleInterfaceStyle", "Dark"]
        case "large": return ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        default: return ["-AppleInterfaceStyle", "Light"]
        }
    }

    private static let baseArguments = ["-NourloUITesting", "YES", "-enabledFeatures_v1", "tracking,meals,groceries,workouts",
                                        "-aiSharingConsent_v1", "NO", "-bowlGuideVisible_v2", "YES"]

    private func launch(_ extra: [String] = [], onboarded: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = Self.baseArguments
            + ["-hasSeenWelcome", onboarded ? "YES" : "NO", "-hasCompletedOnboarding", onboarded ? "YES" : "NO"]
            + styleArguments + extra
        app.launch()
        if onboarded {
            XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 60), "App did not reach the tab bar")
            XCTAssertTrue(wait(for: [.id("home.logFood")], in: app, timeout: 30), "Home did not load")
        }
        return app
    }

    private func pause(_ seconds: TimeInterval = 1) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    // MARK: Markers

    private func elements(_ mark: Mark, in app: XCUIApplication) -> [XCUIElement] {
        switch mark {
        case .id(let id):
            return [app.descendants(matching: .any).matching(identifier: id).firstMatch]
        case .title(let text):
            // Only a navigation bar's title: the same words as a button or pill elsewhere
            // ("Shopping list" in quick actions) must not pass for the page.
            return [app.navigationBars[text].firstMatch]
        case .text(let text):
            return [app.staticTexts.matching(NSPredicate(format: "label == %@", text)).firstMatch,
                    app.buttons.matching(NSPredicate(format: "label == %@", text)).firstMatch]
        case .textLike(let pattern):
            return [app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", pattern)).firstMatch]
        }
    }

    /// True when the element exists and some of it is inside the screen.
    private func onScreen(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        guard element.exists else { return false }
        let frame = element.frame
        return !frame.isEmpty && app.frame.intersects(frame)
    }

    private func showing(_ marks: [Mark], in app: XCUIApplication) -> Bool {
        marks.contains { mark in elements(mark, in: app).contains { onScreen($0, in: app) } }
    }

    private func wait(for marks: [Mark], in app: XCUIApplication, timeout: TimeInterval = 12) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if showing(marks, in: app) { return true }
            pause(0.3)
        } while Date() < deadline
        return false
    }

    private func describe(_ marks: [Mark]) -> String {
        marks.map { mark -> String in
            switch mark {
            case .id(let s): return "id " + s
            case .title(let s): return "title \"\(s)\""
            case .text(let s): return "text \"\(s)\""
            case .textLike(let s): return "text /\(s)/"
            }
        }.joined(separator: " or ")
    }

    /// Saves a picture named `name`, but only once `marks` say the intended screen is up.
    private func shot(_ name: String, expect marks: [Mark], in app: XCUIApplication,
                      file: StaticString = #filePath, line: UInt = #line) {
        let full = style == "light" ? name : style + "-" + name
        guard wait(for: marks, in: app) else {
            let wrong = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            wrong.name = "WRONG-SCREEN-" + full
            wrong.lifetime = .keepAlways
            add(wrong)
            XCTFail("\(full): expected \(describe(marks)) on screen", file: file, line: line)
            return
        }
        pause(0.8)
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = full
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["NOURLO_SHOTS_DIR"] {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(full + ".png"))
        }
    }

    // MARK: Navigation

    /// Scrolls until `element` can be tapped; tries downwards first, then back up.
    private func bringIntoView(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        let bottom = app.frame.maxY * 0.91
        func ready() -> Bool { element.exists && element.isHittable && element.frame.midY < bottom && element.frame.midY > 60 }
        if ready() { return true }
        for _ in 0..<10 where !ready() { app.swipeUp(velocity: .slow) }
        if ready() { return true }
        for _ in 0..<12 where !ready() { app.swipeDown(velocity: .slow) }
        return ready()
    }

    /// Taps `target` until `marks` show, up to three times; fails the test if they never do.
    @discardableResult
    private func go(_ target: XCUIElement, until marks: [Mark], in app: XCUIApplication, scroll: Bool = true,
                    file: StaticString = #filePath, line: UInt = #line) -> Bool {
        for _ in 0..<3 {
            if showing(marks, in: app) { return true }
            _ = target.waitForExistence(timeout: 8)
            guard target.exists else { continue }
            // Tab bar buttons and header controls are always on screen: tap them where they are.
            if scroll { if !bringIntoView(target, in: app) { continue } } else if !target.isHittable { pause(1); continue }
            target.tap()
            if wait(for: marks, in: app, timeout: 10) { return true }
        }
        XCTFail("Could not reach \(describe(marks))", file: file, line: line)
        return false
    }

    private func id(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @discardableResult
    private func tab(_ name: String, until marks: [Mark], in app: XCUIApplication) -> Bool {
        go(app.tabBars.buttons[name].firstMatch, until: marks, in: app, scroll: false)
    }

    /// Back out of a pushed page until `marks` show again.
    private func back(to marks: [Mark], in app: XCUIApplication) {
        for _ in 0..<3 {
            if showing(marks, in: app) { return }
            let button = app.navigationBars.buttons["BackButton"].firstMatch.exists
                ? app.navigationBars.buttons["BackButton"].firstMatch : app.navigationBars.buttons.firstMatch
            if button.exists && button.isHittable { button.tap() } else {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
                    .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
            }
            if wait(for: marks, in: app, timeout: 4) { return }
        }
    }

    /// Closes a sheet: its Done button when it has one, else a drag down.
    private func closeSheet(_ app: XCUIApplication, done: String? = nil, until marks: [Mark]) {
        // The page under a sheet still shows its markers: also wait for the sheet's own
        // control (its Done) to be gone.
        func closed() -> Bool { showing(marks, in: app) && (done.map { !id($0, in: app).exists } ?? true) }
        for _ in 0..<3 {
            if closed() { return }
            if let done, id(done, in: app).exists, id(done, in: app).isHittable {
                id(done, in: app).tap()
            } else if app.buttons["Done"].firstMatch.exists, app.buttons["Done"].firstMatch.isHittable {
                app.buttons["Done"].firstMatch.tap()
            } else {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
                    .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
            }
            let deadline = Date().addingTimeInterval(4)
            while Date() < deadline { if closed() { return }; pause(0.3) }
        }
    }

    private func toTop(_ app: XCUIApplication) {
        for _ in 0..<4 { app.swipeDown(velocity: .fast) }
    }

    private func openQuickAction(_ action: String, until marks: [Mark], in app: XCUIApplication,
                                 file: StaticString = #filePath, line: UInt = #line) -> Bool {
        let row = app.buttons["quickActions." + action].firstMatch
        let more = app.buttons["quickActions.more"].firstMatch
        for _ in 0..<3 {
            if showing(marks, in: app) { return true }
            if !row.exists { app.buttons["navigation.quickActions"].firstMatch.tap() }
            let deadline = Date().addingTimeInterval(5)
            while Date() < deadline {
                // The pills cascade in: tap the words, left of the icon, once it has settled.
                if row.exists && row.isHittable {
                    pause(0.6)
                    row.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5)).tap()
                    break
                }
                if !row.exists, more.exists, more.isHittable { more.tap() }
                pause(0.3)
            }
            if wait(for: marks, in: app, timeout: 8) { return true }
        }
        XCTFail("Quick action \(action) did not open \(describe(marks))", file: file, line: line)
        return false
    }

    // Markers of the main places.
    private let home: [Mark] = [.id("home.logFood")]
    private let meals: [Mark] = [.title("Meal plan")]
    private let shop: [Mark] = [.title("Shop")]
    private let train: [Mark] = [.title("Train")]
    private let profile: [Mark] = [.title("Profile")]

    // MARK: - Home

    func testHome() {
        let app = launch()
        shot("home-1-top", expect: home, in: app)
        for (index, name) in ["home-2-middle", "home-3-lower", "home-4-bottom"].enumerated() {
            app.swipeUp(velocity: .slow)
            if index == 2 { app.swipeUp(velocity: .slow) }
            shot(name, expect: [.id("home.profile"), .id("home.logFood"), .id("home.insights")] + homeSections, in: app)
        }
        toTop(app)
        if go(id("home.insights", in: app), until: [.id("insights.screen")], in: app) {
            shot("insights-1", expect: [.id("insights.screen")], in: app)
            app.swipeUp(velocity: .slow)
            shot("insights-2", expect: [.id("insights.screen")], in: app)
            app.swipeUp(velocity: .slow)
            shot("insights-3", expect: [.id("insights.screen")], in: app)
        }
    }

    /// Home's sections, any one of which proves the page is Home when scrolled.
    private var homeSections: [Mark] {
        [.text("Today's quests"), .text("Today's log"), .text("Next meal"), .text("Groceries"),
         .text("Today's workout"), .text("Your training"), .text("Activity")]
    }

    func testQuickActions() {
        let app = launch()
        if go(app.buttons["navigation.quickActions"].firstMatch, until: [.id("quickActions.done")], in: app) {
            pause(1.5)
            shot("quick-actions-1", expect: [.id("quickActions.done")], in: app)
            if go(app.buttons["quickActions.more"].firstMatch, until: [.id("quickActions.stock"), .id("quickActions.cart")], in: app) {
                pause(1.5)
                shot("quick-actions-2-more", expect: [.id("quickActions.done")], in: app)
            }
        }
    }

    func testFoodLogger() {
        let app = launch()
        let logger: [Mark] = [.id("logFood.search")]
        guard go(id("home.logFood", in: app), until: logger, in: app) else { return }
        shot("logger-1-open", expect: logger, in: app)
        app.swipeUp(velocity: .slow)
        shot("logger-2-scrolled", expect: logger + [.id("logFood.plan"), .id("logFood.browseRecipes")], in: app)
        let field = app.textFields["logFood.search"]
        guard field.waitForExistence(timeout: 5) else { return XCTFail("No search field") }
        // A tap while the sheet is still settling can miss: tap until the keyboard is up.
        for _ in 0..<4 where !app.keyboards.firstMatch.exists {
            field.tap()
            _ = app.keyboards.firstMatch.waitForExistence(timeout: 5)
        }
        guard app.keyboards.firstMatch.exists else { return XCTFail("Search field never took the keyboard") }
        field.typeText("chicken breast")
        let food = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'logFood.food.'")).firstMatch
        shot("logger-3-search-long-names", expect: [.id("logFood.searchProducts")] + [.textLike("(?i).*chicken.*")], in: app)
        if go(food, until: [.id("logFood.addServing")], in: app) {
            shot("logger-4-portion", expect: [.id("logFood.addServing")], in: app)
            app.swipeUp(velocity: .slow)
            shot("logger-5-portion-scrolled", expect: [.id("logFood.addServing")], in: app)
        }
    }

    func testVoiceSheet() {
        let app = launch(["-NourloVoiceTestPhrase", "log 2 eggs and a banana"])
        let voice: [Mark] = [.id("voice.done")]
        guard go(id("home.voice", in: app), until: voice, in: app) else { return }
        _ = wait(for: [.id("voice.food"), .id("voice.result"), .id("voice.confirm")], in: app, timeout: 15)
        shot("voice-1-review", expect: voice, in: app)
        app.swipeUp(velocity: .slow)
        shot("voice-2-scrolled", expect: voice, in: app)
    }

    func testMyStock() {
        let app = launch()
        let stock: [Mark] = [.title("At home")]
        guard openQuickAction("stock", until: stock, in: app) else { return }
        shot("stock-1", expect: stock, in: app)
        app.swipeUp(velocity: .slow)
        shot("stock-2", expect: stock + [.text("Cook with what I have")], in: app)
        // No fast swipes down here: At home is a sheet, and they closed it before the tap
        // (the page never opened, so cookbook.list was never found).
        let cook: [Mark] = [.title("Cook with what I have"), .id("cookbook.list")]
        if go(app.buttons["Cook with what I have"].firstMatch, until: [.id("cookbook.list")], in: app) {
            shot("stock-cookbook", expect: cook, in: app)
        }
    }

    // MARK: - Meals

    func testMeals() {
        let app = launch()
        guard tab("Meals", until: meals, in: app) else { return }
        pause(2)
        shot("meals-1-top", expect: meals, in: app)
        app.swipeUp(velocity: .slow)
        shot("meals-2-scrolled", expect: meals + [.id("mealPlan.meal"), .id("meals.daySummary")], in: app)
        toTop(app)
        if go(app.buttons["meals.day.2"].firstMatch, until: meals, in: app) {
            shot("meals-3-day3", expect: meals, in: app)
        }
        let meal = app.buttons.matching(identifier: "mealPlan.meal").firstMatch
        if go(meal, until: [.id("mealPlan.reviewRecipeLog")], in: app) {
            shot("meals-4-expanded", expect: [.id("mealPlan.reviewRecipeLog")], in: app)
            let sheet: [Mark] = [.id("mealReview.tabs")]
            if go(app.buttons["mealPlan.reviewRecipeLog"], until: sheet, in: app) {
                pause(2)
                shot("meals-5-recipe-sheet", expect: sheet, in: app)
                app.swipeUp(velocity: .slow)
                shot("meals-6-recipe-sheet-scrolled", expect: sheet + [.id("recipe.log"), .id("recipe.credit"), .id("cookbook.credit")], in: app)
                let tabs = app.segmentedControls["mealReview.tabs"]
                for index in 1..<min(tabs.buttons.count, 3) {
                    tabs.buttons.element(boundBy: index).tap()
                    shot("meals-7-review-tab-\(index + 1)", expect: sheet, in: app)
                }
            }
        }
    }

    // MARK: - Shop

    func testShop() {
        let app = launch()
        guard tab("Shop", until: shop, in: app) else { return }
        pause(2)
        let shopPage: [Mark] = shop + [.id("shop.weeklyPlan"), .id("shop.catalog"), .id("shop.editBudget"), .id("prices.about")]
        shot("shop-main-1", expect: shop, in: app)
        for page in 2...4 {
            app.swipeUp(velocity: .slow)
            shot("shop-main-\(page)", expect: shopPage, in: app)
        }
        toTop(app)
        let catalogue: [Mark] = [.title("Catalogue")]
        if go(app.buttons["shop.catalog"], until: catalogue, in: app) {
            pause(2)
            shot("shop-catalogue-1", expect: catalogue, in: app)
            app.swipeUp(velocity: .slow)
            shot("shop-catalogue-2", expect: catalogue + [.id("shop.priceFilter")], in: app)
            back(to: shop, in: app)
        }
        // At home: Shop's second half (the To buy / At home switch).
        toTop(app)
        if go(app.buttons["At home"].firstMatch, until: [.id("stock.add")], in: app, scroll: false) {
            shot("shop-athome", expect: shop + [.id("stock.add")], in: app)
            _ = go(app.buttons["To buy"].firstMatch, until: [.id("shop.toBuy")], in: app, scroll: false)
        }
        let list: [Mark] = [.title("Shopping list")]
        if openQuickAction("groceries", until: list, in: app) {
            shot("shopping-list-1", expect: list, in: app)
            app.swipeUp(velocity: .slow)
            shot("shopping-list-2", expect: list + [.id("groceries.done"), .id("shoppingList.menu")], in: app)
        }
    }

    // MARK: - Train

    func testTrain() {
        let app = launch(["-trainExercisesByMuscle_v1", "YES"])
        guard tab("Train", until: train, in: app) else { return }
        pause(2)
        let trainPage: [Mark] = train + [.id("train.programmes.all"), .id("train.generate"), .id("train.createWorkout"),
                                         .id("train.exercises.grouping"), .id("train.progress"), .id("train.kind.gym")]
        shot("train-1", expect: train, in: app)
        for page in 2...6 {
            app.swipeUp(velocity: .slow)
            shot("train-\(page)", expect: trainPage, in: app)
        }
        toTop(app)
        let programme: [Mark] = [.id("program.start"), .id("program.stop"), .title("Programme")]
        if go(app.buttons["program.ppl-3"], until: programme, in: app) {
            shot("train-programme-detail-1", expect: programme, in: app)
            app.swipeUp(velocity: .slow)
            shot("train-programme-detail-2", expect: programme + [.id("program.day.0"), .id("program.day.1")], in: app)
            back(to: train, in: app)
        }
        toTop(app)
        if go(app.buttons["train.programmes.all"], until: [.title("Programmes")], in: app) {
            shot("train-programmes-all", expect: [.title("Programmes")], in: app)
            back(to: train, in: app)
        }
        let chest = app.buttons["stackPanel.row.muscle.chest"]
        let bench = app.buttons["stackPanel.row.chest.bench-press"]
        if go(chest, until: [.id("stackPanel.row.chest.bench-press")], in: app) {
            shot("train-exercises-chest", expect: [.id("stackPanel.row.chest.bench-press")], in: app)
            let howTo: [Mark] = [.id("exerciseGuide.done")]
            if go(bench, until: howTo, in: app) {
                pause(2)
                shot("train-how-to-1", expect: howTo, in: app)
                app.swipeUp(velocity: .slow)
                shot("train-how-to-2", expect: howTo, in: app)
                closeSheet(app, done: "exerciseGuide.done", until: [.id("stackPanel.row.chest.bench-press")])
            }
        }
        toTop(app)
        if go(app.buttons["train.progress"], until: [.title("Progress")], in: app) {
            shot("train-progress", expect: [.title("Progress")], in: app)
            back(to: train, in: app)
        }
        toTop(app)
        if go(app.buttons["train.createWorkout"], until: [.id("builder.title")], in: app) {
            shot("train-builder", expect: [.id("builder.title")], in: app)
            back(to: train, in: app)
        }
        toTop(app)
        let workout: [Mark] = [.id("workout.start")]
        if go(app.buttons["train.generate"], until: workout, in: app) {
            pause(2)
            shot("train-workout-detail-1", expect: workout, in: app)
            app.swipeUp(velocity: .slow)
            shot("train-workout-detail-2", expect: workout + [.title("Workout")], in: app)
            toTop(app)
            let mode: [Mark] = [.id("workoutMode.completeSet")]
            if go(app.buttons["workout.start"], until: mode + [.text("Start this one instead")], in: app) {
                let replace = app.buttons["Start this one instead"]
                if replace.exists { replace.tap() }
                shot("train-workout-mode", expect: mode, in: app)
            }
        }
    }

    // MARK: - Profile

    func testProfile() {
        let app = launch(["-onlineAIOffered_v1", "YES"])
        guard go(id("home.profile", in: app), until: profile, in: app) else { return }
        shot("profile-1-main", expect: profile, in: app)
        app.swipeUp(velocity: .slow)
        shot("profile-2-main-scrolled", expect: profile + [.id("profile.category.help"), .id("profile.category.data")], in: app)
        let pages: [(String, String)] = [
            ("profile.card", "Edit profile"), ("profile.category.goals", "Goals & targets"),
            ("profile.category.food", "Food & diet"), ("profile.category.currency", "Currency & prices"),
            ("profile.category.features", "Features"), ("profile.category.appearance", "Appearance"),
            ("profile.category.language", "Language"), ("profile.reminders", "Reminders"), ("profile.category.ai", "AI & account"),
            ("profile.category.data", "Data & iCloud"), ("profile.category.help", "Help & legal"),
        ]
        // Pages one level further in, by the page they're on.
        let inner: [String: [(String, String)]] = [
            "profile.category.goals": [("profile.goal", "Goal"), ("profile.targets", "Daily targets"),
                                       ("profile.bodyStats", "Body stats"), ("profile.mealSplit", "Daily calorie split")],
            "profile.category.food": [("profile.diet", "Dietary preferences"), ("profile.favourites", "Favourite foods")],
            "profile.category.data": [("profile.appleHealth", "Apple Health")],
            "profile.category.help": [("profile.acknowledgements", "Acknowledgements")],
        ]
        for (rowID, title) in pages {
            toTop(app)
            let page: [Mark] = [.title(title)]
            guard go(app.buttons[rowID].firstMatch, until: page, in: app) else { continue }
            let name = rowID.replacingOccurrences(of: "profile.category.", with: "").replacingOccurrences(of: "profile.", with: "")
            shot("profile-page-\(name)-1", expect: page, in: app)
            app.swipeUp(velocity: .slow)
            shot("profile-page-\(name)-2", expect: page, in: app)
            for (innerID, innerTitle) in inner[rowID] ?? [] {
                toTop(app)
                if go(app.buttons[innerID].firstMatch, until: [.title(innerTitle)], in: app) {
                    let innerName = innerID.replacingOccurrences(of: "profile.", with: "")
                    shot("profile-\(name)-\(innerName)", expect: [.title(innerTitle)], in: app)
                    back(to: page, in: app)
                }
            }
            back(to: profile, in: app)
        }
    }

    // MARK: - Onboarding

    func testOnboarding() {
        let welcome = launch(onboarded: false)
        shot("onboarding-00-welcome", expect: [.id("onboarding.start")], in: welcome)
        welcome.terminate()
        // Each step shows its own progress ("3 / 10"); the name step also has its field.
        let steps = ["name", "features", "height", "weight", "activity", "goal", "pace", "diet", "favorites", "week", "alerts"]
        var seen = Set<String>()
        for (index, step) in steps.enumerated() {
            let app = XCUIApplication()
            app.launchArguments = Self.baseArguments + ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "NO",
                                                        "-NourloOnboardingJump", step] + styleArguments
            app.launch()
            let progress: [Mark] = [.textLike("[0-9]+ / [0-9]+")]
            var marks = progress
            switch step {
            case "name": marks = [.id("onboarding.name.continue")]
            case "features": marks = [.id("onboarding.features.continue")]
            case "favorites": marks = [.id("onboarding.favorites.finish"), .id("favorites.list")]
            case "alerts": marks = [.id("onboarding.alerts.finish")]
            default: break
            }
            pause(step == "favorites" ? 4 : 1)
            shot(String(format: "onboarding-%02d-%@", index + 1, step), expect: marks, in: app)
            // Two jumps that land on the same progress label landed on the same screen.
            let label = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]+ / [0-9]+")).firstMatch
            if label.exists {
                XCTAssertFalse(seen.contains(label.label), "\(step) shows the same step as an earlier jump (\(label.label))")
                seen.insert(label.label)
            }
            app.terminate()
        }
    }

    // MARK: - Empty states

    func testEmptyStates() {
        let app = launch(["-NourloEmptyKitchen"])
        shot("empty-home-1", expect: home, in: app)
        app.swipeUp(velocity: .slow)
        shot("empty-home-2", expect: home + homeSections, in: app)
        if tab("Meals", until: meals, in: app) { shot("empty-meals", expect: meals, in: app) }
        if tab("Shop", until: shop, in: app) {
            shot("empty-shop-1", expect: shop, in: app)
            app.swipeUp(velocity: .slow)
            shot("empty-shop-2", expect: shop + [.id("shop.weeklyPlan"), .id("shop.catalog"), .id("shop.weeklyPlan.empty")], in: app)
        }
        toTop(app)
        if openQuickAction("groceries", until: [.title("Shopping list")], in: app) {
            shot("empty-shopping-list", expect: [.title("Shopping list"), .id("shoppingList.empty")], in: app)
            closeSheet(app, done: "groceries.done", until: shop)
        }
        if openQuickAction("stock", until: [.title("At home")], in: app) {
            shot("empty-stock", expect: [.title("At home")], in: app)
        }
    }

    // MARK: - Long values

    /// Large numbers, a long currency symbol and long names: 12,000+ kcal eaten,
    /// 600 g macro targets, prices in Canadian dollars (CA$) over a thousand.
    func testLongValues() {
        let app = launch(["-targetCalories_v1", "6000", "-targetProtein_v1", "600", "-targetCarbs_v1", "600",
                          "-targetFat_v1", "300", "-currencyCode_v1", "CAD", "-weeklyBudget", "840",
                          "-NourloVoiceTestPhrase", "log 1700 g butter"])
        // The phrase logs about 12,200 kcal of butter through the voice sheet.
        if go(id("home.voice", in: app), until: [.id("voice.done")], in: app) {
            go(id("voice.confirm", in: app), until: [.id("voice.undo")], in: app, scroll: false)
            shot("long-voice", expect: [.id("voice.done")], in: app)
            closeSheet(app, done: "voice.done", until: home)
        }
        shot("long-home-1", expect: home, in: app)
        app.swipeUp(velocity: .slow)
        shot("long-home-2", expect: home + homeSections, in: app)
        toTop(app)
        if go(id("home.insights", in: app), until: [.id("insights.screen")], in: app) {
            shot("long-insights", expect: [.id("insights.screen")], in: app)
            back(to: home, in: app)
        }
        if tab("Shop", until: shop, in: app) {
            shot("long-shop-1", expect: shop, in: app)
            app.swipeUp(velocity: .slow)
            shot("long-shop-2", expect: shop + [.id("shop.weeklyPlan"), .id("shop.catalog")], in: app)
            toTop(app)
            if go(app.buttons["shop.catalog"], until: [.title("Catalogue")], in: app) {
                shot("long-catalogue", expect: [.title("Catalogue")], in: app)
                back(to: shop, in: app)
            }
        }
        if tab("Meals", until: meals, in: app) { shot("long-meals", expect: meals, in: app) }
    }
}
