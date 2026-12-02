import XCTest

/// Screenshots of Home and the food logger for the polish pass. Pictures go to
/// `NOURLO_SHOTS_DIR` (pass `TEST_RUNNER_NOURLO_SHOTS_DIR=…`); `NOURLO_SHOTS_STYLE` is
/// `light` (default), `dark`, `large` (the largest accessibility size), `de` or `ar`.
@MainActor
final class PolishHomeShotTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
    }

    private var style: String { ProcessInfo.processInfo.environment["NOURLO_SHOTS_STYLE"] ?? "light" }

    private var styleArguments: [String] {
        switch style {
        case "dark": return ["-AppleInterfaceStyle", "Dark", "-appearanceOverride_v1", "dark"]
        case "large": return ["-AppleInterfaceStyle", "Light", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        case "de", "ar": return ["-AppleInterfaceStyle", "Light", "-voiceLanguage_v1", style]
        default: return ["-AppleInterfaceStyle", "Light"]
        }
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-NourloUITesting", "YES", "-enabledFeatures_v1", "tracking,meals,groceries,workouts",
                               "-aiSharingConsent_v1", "NO", "-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES"]
            + styleArguments
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 60))
        _ = id("home.logFood", in: app).waitForExistence(timeout: 30)
        pause(1.5)
        return app
    }

    private func pause(_ seconds: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    private func id(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func shot(_ name: String) {
        pause(0.8)
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = style + "-" + name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["NOURLO_SHOTS_DIR"] {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(style + "-" + name + ".png"))
        }
    }

    private func tapWhenReady(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        guard element.waitForExistence(timeout: 8) else { return false }
        for _ in 0..<8 where !element.isHittable { app.swipeUp(velocity: .slow) }
        guard element.isHittable else { return false }
        element.tap()
        return true
    }

    private func closeSheet(_ app: XCUIApplication) {
        let done = app.navigationBars.buttons["Done"].firstMatch
        if done.exists && done.isHittable { done.tap() } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        }
        pause(1.2)
    }

    /// The voice sheet from Home's microphone: listening (examples), then a food review card.
    func testVoiceWalk() {
        for (index, extra) in [["-NourloVoiceTestListening", "YES"],
                               ["-NourloVoiceTestPhrase", "I had 2 veggie burgers and a coffee for lunch"]].enumerated() {
            let app = XCUIApplication()
            app.launchArguments = ["-NourloUITesting", "YES", "-enabledFeatures_v1", "tracking,meals,groceries,workouts",
                                   "-aiSharingConsent_v1", "NO", "-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES",
                                   "-NourloEmptyKitchen"] + styleArguments + extra
            app.launch()
            XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 60))
            let mic = id("home.voice", in: app)
            guard tapWhenReady(mic, in: app) else { XCTFail("No microphone"); continue }
            pause(3)
            shot("voice-\(index)-a")
            let bar = app.navigationBars.firstMatch
            if bar.exists {
                bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: -0.3))
                    .press(forDuration: 0.3, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)))
                pause(1.5)
            }
            shot("voice-\(index)-b")
            let row = app.buttons.matching(identifier: "voice.food.row").firstMatch
            if index == 1, row.exists, row.isHittable { row.tap(); pause(1); shot("voice-\(index)-c-open") }
            app.terminate()
        }
    }

    /// Home empty, then with food logged; the logger, a portion, a dish entry; insights.
    func testHomeWalk() {
        let app = launch()
        shot("home-empty-1")
        app.swipeUp(velocity: .slow)
        shot("home-empty-2")
        app.swipeUp(velocity: .slow); app.swipeUp(velocity: .slow)
        shot("home-empty-3")
        app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast)

        // Logger, top and scrolled.
        guard tapWhenReady(id("home.logFood", in: app), in: app) else { return XCTFail("No Log food") }
        _ = id("logFood.search", in: app).waitForExistence(timeout: 10)
        shot("logger-1")
        app.swipeUp(velocity: .slow)
        shot("logger-2")
        let field = app.textFields["logFood.search"]
        if field.waitForExistence(timeout: 5) {
            for _ in 0..<4 where !app.keyboards.firstMatch.exists { field.tap(); _ = app.keyboards.firstMatch.waitForExistence(timeout: 4) }
            field.typeText("chicken breast")
            pause(1.5)
            shot("logger-3-search")
            // Quick-add two foods so Home's log has rows.
            let adds = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add ' OR label BEGINSWITH 'Hinzuf' OR label CONTAINS 'إضافة'"))
            if adds.count > 1 { adds.element(boundBy: 1).tap(); pause(0.4); shot("logger-4-toast") }
            let food = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'logFood.food.'")).firstMatch
            if food.exists {
                if app.keyboards.firstMatch.exists { app.swipeDown(velocity: .slow) }
                food.tap()
                if id("logFood.addServing", in: app).waitForExistence(timeout: 8) {
                    shot("portion-1")
                    app.swipeUp(velocity: .slow)
                    shot("portion-2")
                    app.swipeUp(velocity: .slow)
                    shot("portion-3")
                    let add = id("logFood.addServing", in: app)
                    if add.isHittable { add.tap(); pause(2.5) }
                }
            }
        }
        if id("logFood.search", in: app).exists {
            // Dish entry from the toolbar's plus.
            let plus = id("logFood.createDishToolbar", in: app)
            if plus.exists && plus.isHittable {
                plus.tap()
                if id("customFood.mode", in: app).waitForExistence(timeout: 6) {
                    shot("dish-1-recipe")
                    app.segmentedControls.buttons.element(boundBy: 1).tap()
                    shot("dish-2-menu")
                    app.navigationBars.buttons.firstMatch.tap()
                    pause(1)
                }
            }
            closeSheet(app)
        }

        // Home with food.
        app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast)
        shot("home-food-1")
        app.swipeUp(velocity: .slow)
        shot("home-food-2")
        app.swipeUp(velocity: .slow)
        shot("home-food-3")
        app.swipeUp(velocity: .slow); app.swipeUp(velocity: .slow)
        shot("home-food-4")
        app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast)

        // Insights.
        if tapWhenReady(id("home.insights", in: app), in: app), id("insights.screen", in: app).waitForExistence(timeout: 8) {
            shot("insights-1")
            app.swipeUp(velocity: .slow)
            shot("insights-2")
            app.swipeUp(velocity: .slow); app.swipeUp(velocity: .slow)
            shot("insights-3")
        }
    }
}
