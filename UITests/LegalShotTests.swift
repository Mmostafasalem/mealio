import XCTest

/// Privacy, Support and Acknowledgements as they read, saved to NOURLO_SHOTS_DIR.
final class LegalShotTests: XCTestCase {
    func testLegalDocuments() {
        let app = XCUIApplication()
        app.launchArguments = ["-NourloUITesting", "YES", "-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES",
                               "-enabledFeatures_v1", "tracking,meals,groceries,workouts"]
        app.launch()
        let dir = ProcessInfo.processInfo.environment["NOURLO_SHOTS_DIR"] ?? NSTemporaryDirectory()
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        func shot(_ name: String) {
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
        }
        XCTAssertTrue(app.buttons["home.profile"].waitForExistence(timeout: 20))
        app.buttons["home.profile"].tap()
        let help = app.buttons["profile.category.help"]
        for _ in 0..<5 where !help.isHittable { app.swipeUp() }
        help.tap()
        let privacy = app.buttons["profile.privacy"]
        XCTAssertTrue(privacy.waitForExistence(timeout: 5))
        privacy.tap()
        sleep(2)
        shot("privacy-1")
        app.swipeUp(); sleep(1); shot("privacy-2")
        app.swipeUp(); sleep(1); shot("privacy-3")
    }
}
