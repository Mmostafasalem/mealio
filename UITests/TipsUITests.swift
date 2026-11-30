import XCTest

/// UX review N06 and N14: Nourlo's one hello on Home instead of the tour, one-time tips
/// where a feature is first used (one per screen), "Help with this page" in the quick
/// actions, and tab names under the icons. Pictures also go to `NOURLO_SHOTS_DIR` when
/// set (`NOURLO_SHOTS_STYLE` = `light` or `dark`).
@MainActor
final class TipsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    private var style: String { ProcessInfo.processInfo.environment["NOURLO_SHOTS_STYLE"] ?? "light" }

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-NourloUITesting", "YES", "-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES",
                               "-aiSharingConsent_v1", "NO", "-enabledFeatures_v1", "tracking,meals,groceries,workouts",
                               "-appearanceOverride_v1", style == "dark" ? "dark" : "light"] + extra
        app.launch()
        return app
    }

    private func pause(_ seconds: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    private func shot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["NOURLO_SHOTS_DIR"] {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(style)-\(name).png"))
        }
    }

    private func text(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    func testHelloOnceThenHomeTipNeverTwoAtOnce() {
        var app = launch(["-NourloShowWelcome", "YES", "-NourloShowTips", "YES",
                          "-nourloWelcomeSeen_v1", "NO", "-guidedTourSeen_v1", "NO"])
        let hello = app.staticTexts["home.welcome"]
        XCTAssertTrue(hello.waitForExistence(timeout: 15), "Nourlo says hello on Home")
        XCTAssertFalse(app.staticTexts["tour.title"].exists, "no tour after onboarding")
        pause(1.5)
        XCTAssertFalse(text(app, "Log food in two taps").exists, "Home's tip waits for the hello")
        shot("tips-01-home-hello")
        app.buttons["home.welcome.dismiss"].tap()
        XCTAssertTrue(hello.waitForNonExistence(timeout: 5), "× closes the hello")
        XCTAssertTrue(text(app, "Log food in two taps").waitForExistence(timeout: 8), "then Home's own tip")
        pause(0.8)
        shot("tips-02-home-logfood-tip")
        app.terminate()

        // Closed once, closed for good.
        app = launch(["-NourloShowWelcome", "YES"])
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 15))
        XCTAssertFalse(hello.waitForExistence(timeout: 3), "the hello shows once")
    }

    func testTappingNourloClosesTheHello() {
        let app = launch(["-NourloShowWelcome", "YES", "-nourloWelcomeSeen_v1", "NO", "-guidedTourSeen_v1", "NO"])
        let hello = app.staticTexts["home.welcome"]
        XCTAssertTrue(hello.waitForExistence(timeout: 15))
        app.descendants(matching: .any)["navigation.quickActions"].firstMatch.tap()
        XCTAssertTrue(app.buttons["quickActions.logFood"].waitForExistence(timeout: 5))
        XCTAssertTrue(hello.waitForNonExistence(timeout: 5), "tapping Nourlo is what the hello asked for")
        // "Help with this page" replaces "Take the tour" (behind More with every feature on).
        let more = app.buttons["quickActions.more"]
        if !app.buttons["quickActions.pageHelp"].exists, more.exists { more.tap() }
        XCTAssertTrue(app.buttons["quickActions.pageHelp"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["quickActions.tour"].exists)
        pause(1)
        shot("tips-03-quickactions-help")
    }

    func testFeatureTipsOnMealsShopAndTrain() {
        let app = launch(["-NourloShowTips", "YES"])
        let bar = app.tabBars.firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 15))
        pause(1)
        shot("tips-04-tabbar-names")

        bar.buttons["Meals"].tap()
        XCTAssertTrue(text(app, "Review and log a meal").waitForExistence(timeout: 10), "Meals' tip above today's meals")
        pause(0.8)
        shot("tips-05-meals-tip")

        bar.buttons["Shop"].tap()
        // Shown only while the budget is still the default (`WeeklyBudgetTip`); other tests
        // on the same simulator may have set one.
        if text(app, "Set a weekly budget").waitForExistence(timeout: 6) {
            pause(0.8)
            shot("tips-06-shop-tip")
        }

        bar.buttons["Train"].tap()
        let trainTip = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Pick a type, a length and a level")).firstMatch
        if !trainTip.waitForExistence(timeout: 4) {
            app.swipeUp()
        }
        XCTAssertTrue(trainTip.waitForExistence(timeout: 8), "Train's tip above the builder")
        pause(0.8)
        shot("tips-07-train-tip")
    }

    func testHelpWithThisPageOnShop() {
        let app = launch([])
        XCTAssertTrue(app.tabBars.buttons["Shop"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Shop"].tap()
        pause(1)
        app.descendants(matching: .any)["navigation.quickActions"].firstMatch.tap()
        let more = app.buttons["quickActions.more"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.tap()
        let help = app.buttons["quickActions.pageHelp"]
        XCTAssertTrue(help.waitForExistence(timeout: 5))
        help.tap()
        let title = app.staticTexts["tour.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        XCTAssertEqual(title.label, "Weekly budget", "Shop's own steps")
        XCTAssertTrue(app.tabBars.buttons["Shop"].isSelected)
        pause(1.5)
        shot("tips-08-page-help-shop")
        app.buttons["tour.skip"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
    }
}
