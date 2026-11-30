import XCTest

/// Screens in another language (Train, an exercise's How to, Shop), saved to NOURLO_SHOTS_DIR.
/// The app's language is the voice language, passed at launch.
final class LanguageShotTests: XCTestCase {
    private func shot(_ app: XCUIApplication, _ name: String) {
        let dir = ProcessInfo.processInfo.environment["NOURLO_SHOTS_DIR"] ?? NSTemporaryDirectory()
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
    }

    func testTrainAndShopInGermanAndArabic() {
        for language in ["de", "ar"] {
            let app = XCUIApplication()
            app.launchArguments = ["-NourloUITesting", "YES", "-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES",
                                   "-enabledFeatures_v1", "tracking,meals,groceries,workouts", "-voiceLanguage_v1", language]
            app.launch()
            let tabs = app.tabBars.buttons
            XCTAssertTrue(tabs.element(boundBy: 3).waitForExistence(timeout: 20))
            tabs.element(boundBy: 3).tap()
            sleep(2)
            shot(app, "\(language)-train")
            let chest = app.buttons["stackPanel.row.muscle.chest"]
            for _ in 0..<6 where !chest.isHittable { app.swipeUp() }
            if chest.waitForExistence(timeout: 5) {
                chest.tap()
                sleep(2)
                shot(app, "\(language)-chest")
                let bench = app.buttons["stackPanel.row.chest.bench-press"]
                if bench.waitForExistence(timeout: 5) {
                    bench.tap()
                    sleep(2)
                    shot(app, "\(language)-howto")
                }
            }
            app.terminate()
            app.launch()
            XCTAssertTrue(tabs.element(boundBy: 2).waitForExistence(timeout: 20))
            tabs.element(boundBy: 2).tap()
            sleep(3)
            shot(app, "\(language)-shop")
            app.terminate()
        }
    }
}
