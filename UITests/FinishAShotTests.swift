import XCTest

/// Screenshots of About you, Nourlo's menu and the voice review card, light and dark
/// (UX review N09, N17, N19). Opt-in: TEST_RUNNER_FINISHA_SHOTS=<folder>.
@MainActor
final class FinishAShotTests: XCTestCase {

    private var folder: String?

    override func setUpWithError() throws {
        folder = ProcessInfo.processInfo.environment["FINISHA_SHOTS"]
        try XCTSkipIf(folder == nil, "screenshots only")
        continueAfterFailure = true
    }

    private func shot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: screenshot); a.name = name; a.lifetime = .keepAlways; add(a)
        guard let folder else { return }
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
    }

    private func settle(_ seconds: TimeInterval = 1.2) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    private func launch(_ style: String, _ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-NourloUITesting", "YES", "-aiSharingConsent_v1", "NO", "-appearanceOverride_v1", style,
                               "-enabledFeatures_v1", "tracking,meals,groceries,workouts", "-voiceLanguage_v1", "en"] + extra
        app.launch()
        return app
    }

    func testAboutYou() {
        for style in ["light", "dark"] {
            let app = launch(style, ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "NO", "-NourloOnboardingJump", "name"])
            let age = app.textFields["onboarding.age"]
            XCTAssertTrue(age.waitForExistence(timeout: 20))
            settle(1.5)
            shot("about-you-\(style)")
            age.tap()
            settle(1.2)
            shot("about-you-typing-\(style)")
            app.terminate()
        }
    }

    func testNourloMenu() {
        for style in ["light", "dark"] {
            let app = launch(style, ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-onlineAIOffered_v1", "YES"])
            let nourlo = app.buttons["navigation.quickActions"].firstMatch
            XCTAssertTrue(nourlo.waitForExistence(timeout: 20))
            settle(1.5)
            nourlo.tap()
            XCTAssertTrue(app.buttons["quickActions.done"].waitForExistence(timeout: 5))
            settle(1.2)
            shot("menu-\(style)")
            let more = app.buttons["quickActions.more"]
            if more.exists {
                more.tap()
                settle(1.2)
                shot("menu-more-\(style)")
            }
            app.terminate()
        }
    }

    func testVoiceCard() {
        for style in ["light", "dark"] {
            let app = launch(style, ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-NourloEmptyKitchen",
                                     "-NourloVoiceTestPhrase", "I had 2 veggie burgers and 2 tablespoons of mayonnaise for lunch"])
            let mic = app.buttons["home.voice"].firstMatch
            XCTAssertTrue(mic.waitForExistence(timeout: 30))
            let confirm = app.buttons["voice.confirm"]
            // A tap in the first moments after launch can be lost: tap again until the sheet opens.
            for _ in 0..<4 where !confirm.exists {
                if mic.isHittable { mic.tap() }
                _ = confirm.waitForExistence(timeout: 20)
            }
            XCTAssertTrue(confirm.waitForExistence(timeout: 30))
            // Full height, so the whole card shows.
            let bar = app.navigationBars["Voice"].firstMatch
            for _ in 0..<3 where bar.exists && bar.frame.minY > app.frame.height * 0.3 {
                bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: -0.3))
                    .press(forDuration: 0.3, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)))
                settle(1.2)
            }
            settle(0.5)
            shot("voice-card-\(style)")
            let row = app.buttons["voice.food.row"].firstMatch
            if row.exists {
                row.tap()
                settle(1.0)
                shot("voice-card-open-\(style)")
            }
            app.terminate()
        }
    }
}
