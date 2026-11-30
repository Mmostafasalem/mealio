import XCTest

/// Pictures of the app-wide looks the owner chose on 28 Nov 2026: the drawn selection
/// outline, the flap board select and the fruit loader. Written to NOURLO_SHOTS_DIR.
final class LooksShotTests: XCTestCase {

    override func setUp() { continueAfterFailure = true }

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

    private func press(_ id: String, in app: XCUIApplication) {
        let target = element(id, in: app)
        XCTAssertTrue(target.waitForExistence(timeout: 20), id)
        target.tap()
    }

    func testOnboardingChoicesHaveTheDrawnOutline() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "NO", "-hasCompletedOnboarding", "NO", "-NourloUITesting", "YES",
                               "-aiSharingConsent_v1", "NO"]
        app.launch()
        press("onboarding.start", in: app)
        // About you starts with an empty age; minus or plus fills one in (UX review N19).
        press("One year older", in: app)
        press("onboarding.name.continue", in: app)
        XCTAssertTrue(element("onboarding.feature.meals", in: app).waitForExistence(timeout: 10))
        // Off, then on again: the outline draws itself round it.
        press("onboarding.feature.meals", in: app)
        sleep(1)
        capture("looks-features-one-off")
        press("onboarding.feature.meals", in: app)
        usleep(450_000)
        capture("looks-features-drawing")
        sleep(1)
        capture("looks-features-all-on")
    }

    func testFlapSelectAndThemeOutline() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-NourloUITesting", "YES",
                               "-aiSharingConsent_v1", "NO", "-enabledFeatures_v1", "tracking,meals,groceries,workouts"]
        app.launch()
        press("home.profile", in: app)
        press("profile.category.food", in: app)
        let week = element("profile.weekStart", in: app)
        XCTAssertTrue(week.waitForExistence(timeout: 10))
        capture("looks-flap-closed")
        week.tap()
        usleep(250_000)
        capture("looks-flap-opening")
        sleep(1)
        capture("looks-flap-open")
        app.navigationBars.buttons.firstMatch.tap()
        press("profile.category.appearance", in: app)
        sleep(2)
        capture("looks-theme-outline")
    }

    func testTrainChipsAndCards() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-NourloUITesting", "YES",
                               "-aiSharingConsent_v1", "NO", "-enabledFeatures_v1", "tracking,meals,groceries,workouts"]
        app.launch()
        app.tabBars.buttons["Train"].firstMatch.tap()
        sleep(3)
        capture("looks-train")
        app.tabBars.buttons["Meals"].firstMatch.tap()
        sleep(3)
        capture("looks-meals-daystrip")
    }
}
