import XCTest

/// More App Store material: five extra screenshots and three slow walks to record as app
/// previews (`xcrun simctl io recordVideo` around each walk). Opt-in: runs only with
/// `TEST_RUNNER_NOURLO_STORE_SHOTS=1`; screenshots are attachments named `store-7-…`.
@MainActor
final class StoreExtraTests: XCTestCase {
    private func hold(_ seconds: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func drift(_ app: XCUIApplication, from: CGFloat, to: CGFloat) {
        let a = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
        let b = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to))
        a.press(forDuration: 0.05, thenDragTo: b, withVelocity: 260, thenHoldForDuration: 0.1)
    }

    private func element(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// Scrolls until the element can be tapped clear of the tab bar, then taps it.
    @discardableResult
    private func reach(_ e: XCUIElement, _ app: XCUIApplication) -> Bool {
        _ = e.waitForExistence(timeout: 8)
        let bottom = app.frame.maxY * 0.85
        for _ in 0..<12 where !(e.exists && e.isHittable && e.frame.midY < bottom) { drift(app, from: 0.75, to: 0.4) }
        guard e.exists, e.isHittable else { return false }
        e.tap()
        return true
    }

    /// The same for an identifier that several views carry (a stack panel keeps its other pages):
    /// scrolls until one of them is on screen above the tab bar, then taps that one.
    @discardableResult
    private func reach(id: String, _ app: XCUIApplication) -> Bool {
        let all = app.descendants(matching: .any).matching(identifier: id)
        let bottom = app.frame.maxY * 0.85
        func visible() -> XCUIElement? {
            all.allElementsBoundByIndex.first { $0.exists && $0.isHittable && $0.frame.minY > 80 && $0.frame.midY < bottom }
        }
        for _ in 0..<12 where visible() == nil { drift(app, from: 0.75, to: 0.45) }
        guard let e = visible() else { return false }
        e.tap()
        return true
    }

    private func launch(stock: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO",
                               "-NourloUITesting", "YES", "-enabledFeatures_v1", "tracking,meals,groceries,workouts",
                               "-guidedTourSeen_v1", "YES", "-NourloVoiceTestPhrase", "log two eggs and a banana for breakfast"]
            + (stock ? ["-NourloSeedStock", "Chicken, broilers or fryers, breast, meat only, raw=600|Rice, white, long-grain, regular, raw, enriched=1000|Onions, raw=400|Garlic, raw=100|Tomatoes, red, ripe, raw, year round average=500|Egg, whole, raw, fresh=600|Pasta, dry, enriched=500|Bananas, raw=600"] : ["-NourloEmptyKitchen"])
        app.launch()
        XCTAssertTrue(app.tab("Home").waitForExistence(timeout: 20))
        hold(2)
        return app
    }

    /// Writes the time the walk starts or ends, so the recording can be cut to the walk alone.
    private func mark(_ what: String) {
        guard let dir = ProcessInfo.processInfo.environment["NOURLO_MARKS_DIR"] else { return }
        let line = "\(what) \(Date().timeIntervalSince1970)\n"
        let url = URL(fileURLWithPath: dir).appendingPathComponent("marks.txt")
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
        else { try? line.write(to: url, atomically: true, encoding: .utf8) }
    }

    private func requireOptIn() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["NOURLO_STORE_SHOTS"] == "1", "Only for App Store material")
        XCUIDevice.shared.orientation = .portrait
    }

    // MARK: Five more screenshots

    func testExtraScreenshots() throws {
        try requireOptIn()
        var app = launch()

        // 7: the food logger with real portions ("1 piece, large pizza · 86 g").
        app.buttons["home.logFood"].firstMatch.tap()
        let search = app.textFields["logFood.search"]
        if search.waitForExistence(timeout: 10) {
            search.tap()
            search.typeText("pizza cheese restaurant thin")
            hold(2.5)
            // Cheese pizza from a restaurant, thin crust: slices by pizza size.
            let pizza = element("logFood.food.usda:2708615", app)
            if pizza.waitForExistence(timeout: 8) {
                pizza.tap()
                hold(2)
                shot("store-7-portions")
            }
        }
        app.terminate()

        // 8: Calorie insights.
        app = launch()
        if reach(app.buttons["home.insights"], app) {
            hold(2)
            shot("store-8-insights")
        }
        app.terminate()

        // 9: Programmes, every group.
        app = launch()
        app.tab("Train").tap()
        hold(1.5)
        if reach(app.buttons["train.programmes.all"], app) {
            hold(2)
            shot("store-9-programmes")
        }
        app.terminate()

        // 10: an exercise with its RepDB pictures.
        app = launch()
        app.tab("Train").tap()
        hold(1.5)
        if reach(id: "stackPanel.row.muscle.chest", app) {
            hold(1.5)
            if reach(id: "stackPanel.row.chest.bench-press", app),
               reach(id: "stackPanel.row.bench-press.howto", app),
               app.buttons["exerciseGuide.done"].waitForExistence(timeout: 8) {
                hold(3)
                shot("store-10-exercise")
            }
        }
        app.terminate()

        // 11: Cook with what I have, from a filled kitchen.
        app = launch(stock: true)
        app.tab("Meals").tap()
        hold(1.5)
        let atHome = app.navigationBars.buttons["At home"]
        if atHome.waitForExistence(timeout: 8) {
            atHome.tap()
            if app.buttons["stock.cook"].waitForExistence(timeout: 8) {
                app.buttons["stock.cook"].tap()
                hold(3)
                shot("store-11-cook")
            }
        }
    }

    // MARK: Three app preview walks (15–30 s each, recorded from outside)

    /// Log by voice, then Home fills in.
    func testPreview1Voice() throws {
        try requireOptIn()
        let app = launch()
        mark("start")
        hold(2.5)
        // The first tap after a fresh install can land before the card is ready; tap again.
        for _ in 0..<3 where !app.buttons["voice.confirm"].waitForExistence(timeout: 6) {
            app.buttons["home.voice"].firstMatch.tap()
        }
        XCTAssertTrue(app.buttons["voice.confirm"].waitForExistence(timeout: 10))
        hold(3)
        app.buttons["voice.confirm"].firstMatch.tap()
        _ = app.staticTexts["voice.result"].waitForExistence(timeout: 8)
        hold(2)
        app.buttons["Done"].firstMatch.tap()
        hold(3)
        drift(app, from: 0.75, to: 0.4)
        hold(2.5)
        drift(app, from: 0.4, to: 0.75)
        hold(2)
        if reach(app.buttons["home.insights"], app) { hold(4) }
        mark("end")
    }

    /// The meal plan, adding what's missing, then the shopping list.
    func testPreview2Meals() throws {
        try requireOptIn()
        let app = launch()
        mark("start")
        app.tab("Meals").tap()
        hold(3)
        drift(app, from: 0.75, to: 0.45)
        hold(2)
        drift(app, from: 0.45, to: 0.75)
        hold(1.5)
        if app.buttons["meals.addMissing"].waitForExistence(timeout: 5) {
            app.buttons["meals.addMissing"].tap()
            hold(3)
        }
        app.tab("Shop").tap()
        hold(3)
        drift(app, from: 0.75, to: 0.4)
        hold(3)
        drift(app, from: 0.75, to: 0.4)
        hold(3)
        mark("end")
    }

    /// Train: an exercise with its pictures, then every programme.
    func testPreview3Train() throws {
        try requireOptIn()
        let app = launch()
        mark("start")
        app.tab("Train").tap()
        hold(3)
        if reach(id: "stackPanel.row.muscle.chest", app) {
            hold(1.5)
            if reach(id: "stackPanel.row.chest.bench-press", app) {
                hold(1.5)
                reach(id: "stackPanel.row.bench-press.howto", app)
                hold(6)
                if app.buttons["exerciseGuide.done"].exists { app.buttons["exerciseGuide.done"].tap() }
                hold(1.5)
            }
        }
        // Back to the top of Train, then the programmes.
        for _ in 0..<4 { drift(app, from: 0.35, to: 0.8) }
        if reach(app.buttons["train.programmes.all"], app) {
            hold(2.5)
            drift(app, from: 0.75, to: 0.35)
            hold(2.5)
            drift(app, from: 0.75, to: 0.35)
            hold(2.5)
        }
        mark("end")
    }
}
