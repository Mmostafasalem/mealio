import XCTest

/// Screenshots of Home for each mix of features (UX review N07, N15, N21). Pictures go to
/// `NOURLO_SHOTS_DIR` (pass `TEST_RUNNER_NOURLO_SHOTS_DIR=…`); `NOURLO_SHOTS_STYLE` is
/// `light` (default) or `dark`.
@MainActor
final class HomeStructureShotTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
    }

    private var style: String { ProcessInfo.processInfo.environment["NOURLO_SHOTS_STYLE"] ?? "light" }

    private func launch(features: String, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-NourloUITesting", "YES", "-enabledFeatures_v1", features,
                               "-aiSharingConsent_v1", "NO", "-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES",
                               "-nourloWelcomeSeen_v1", "YES",
                               // The app's own appearance switch (Profile's pull cord) wins over the system's.
                               "-appearanceOverride_v1", style == "dark" ? "dark" : "light"] + extra
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 60))
        _ = app.buttons["home.profile"].waitForExistence(timeout: 30)
        pause(2)
        return app
    }

    private func pause(_ seconds: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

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

    private func walk(_ name: String, features: String, extra: [String] = []) {
        let app = launch(features: features, extra: extra)
        shot(name + "-1")
        app.swipeUp(velocity: .slow)
        shot(name + "-2")
        app.terminate()
    }

    func testHomeAllFeatures() { walk("home-all", features: "tracking,meals,groceries,workouts") }

    func testHomeAllFeaturesWithQuests() {
        walk("home-all-quests", features: "tracking,meals,groceries,workouts", extra: ["-dailyQuests_v1", "YES"])
    }

    func testHomeTrackingOff() { walk("home-no-tracking", features: "meals,groceries,workouts") }

    func testHomeTrackingAndMealsOff() { walk("home-no-tracking-no-meals", features: "groceries,workouts") }

    func testHomeWorkoutsOnly() { walk("home-workouts-only", features: "workouts") }
}
