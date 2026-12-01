import XCTest

/// Screenshots of every Profile page for the polish pass: the list, each category page and the
/// edit screens under them. Pictures go to `NOURLO_SHOTS_DIR`; `NOURLO_SHOTS_STYLE` = `light`,
/// `dark` (the app's own dark setting), `large` (largest accessibility text), `de` or `ar`
/// (names get that prefix). `large`, `de` and `ar` take the list and the three busiest pages only.
@MainActor
final class PolishProfileShotTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
    }

    private var style: String { ProcessInfo.processInfo.environment["NOURLO_SHOTS_STYLE"] ?? "light" }
    private var full: Bool { style == "light" || style == "dark" }

    private var styleArguments: [String] {
        switch style {
        case "dark": return ["-appearanceOverride_v1", "dark"]
        case "large": return ["-appearanceOverride_v1", "light", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        case "de", "ar": return ["-appearanceOverride_v1", "light", "-voiceLanguage_v1", style]
        default: return ["-appearanceOverride_v1", "light"]
        }
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-NourloUITesting", "YES", "-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES",
                               "-enabledFeatures_v1", "tracking,meals,groceries,workouts", "-aiSharingConsent_v1", "NO",
                               "-onlineAIOffered_v1", "YES", "-bowlGuideVisible_v2", "NO"] + styleArguments
        app.launch()
        return app
    }

    private func pause(_ seconds: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    private func shot(_ name: String) {
        pause(1)
        let dir = ProcessInfo.processInfo.environment["NOURLO_SHOTS_DIR"] ?? NSTemporaryDirectory()
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(style)-\(name).png"))
    }

    private func element(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func openProfile(_ app: XCUIApplication) -> Bool {
        let avatar = app.buttons["home.profile"].firstMatch
        guard avatar.waitForExistence(timeout: 60) else { return false }
        pause(2)
        for _ in 0..<3 {
            if avatar.exists, avatar.isHittable { avatar.tap() }
            if element("profile.card", app).waitForExistence(timeout: 10) { return true }
        }
        return false
    }

    /// The visible back button: top left, or top right in Arabic.
    private func back(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: style == "ar" ? 0.91 : 0.09, dy: 0.096)).tap()
        pause(1.2)
    }

    private func scrollTop(_ app: XCUIApplication) {
        for _ in 0..<(style == "large" ? 6 : 2) { app.swipeDown(velocity: .fast) }
    }

    /// Opens `id`, takes `pages` screenshots scrolling down between them, runs `inside`, goes back.
    private func page(_ id: String, _ name: String, pages: Int = 1, _ app: XCUIApplication,
                      inside: ((XCUIApplication) -> Void)? = nil) {
        let row = element(id, app)
        for _ in 0..<12 where !(row.exists && row.isHittable) { app.swipeUp() }
        guard row.exists else { return XCTFail("\(id) missing") }
        row.tap()
        pause(1.5)
        // On a busy Mac the first tap can be lost; without this, back() would close Profile.
        for _ in 0..<2 where row.exists && row.isHittable { row.tap(); pause(2) }
        shot(name + "-1")
        for n in 1..<max(pages, 1) {
            app.swipeUp(velocity: .slow)
            shot("\(name)-\(n + 1)")
        }
        if let inside {
            scrollTop(app)
            inside(app)
        }
        back(app)
    }

    /// The Profile list, Language (with voice), Reminders and Data & iCloud only.
    func testSettingsPages() {
        let app = launch()
        // Home's animated tree times out queries on a busy Mac: tap the avatar by position.
        pause(8)
        // Tap first, query after: asking anything while Home is up can time out.
        for _ in 0..<3 {
            app.coordinate(withNormalizedOffset: CGVector(dx: style == "ar" ? 0.095 : 0.905, dy: 0.11)).tap()
            pause(4)
            if app.navigationBars["Profile"].waitForExistence(timeout: 20) { break }
        }
        guard app.navigationBars["Profile"].exists else { return XCTFail("Profile did not open") }
        pause(1)
        shot("s0-profile")
        app.swipeUp(velocity: .slow)
        shot("s0-profile-2")
        scrollTop(app)
        page("profile.category.language", "s1-language", pages: 4, app)
        scrollTop(app)
        // Builds before 1 Dec 2026 had a separate Voice row.
        if element("profile.voice", app).exists { page("profile.voice", "s1b-voice", pages: 4, app) }
        scrollTop(app)
        page("profile.reminders", "s2-reminders", pages: 2, app)
        scrollTop(app)
        page("profile.category.data", "s3-data", pages: 2, app) { app in
            let details = self.element("profile.syncDetails", app)
            guard details.exists else { return }
            self.page("profile.syncDetails", "s4-whats-synced", app)
        }
        scrollTop(app)
        page("profile.category.ai", "s5-ai", app)
    }

    func testProfilePages() {
        let app = launch()
        guard openProfile(app) else { return XCTFail("Profile did not open") }
        pause(1)
        shot("00-profile")
        if style == "large" {
            app.swipeUp(velocity: .slow); shot("00-profile-2")
            app.swipeUp(velocity: .slow); shot("00-profile-3")
            scrollTop(app)
        }

        // Goals & targets, with Change daily targets (one of the busiest pages).
        page("profile.category.goals", "01-goals", pages: full ? 1 : 2, app) { app in
            self.page("profile.targets", "02-targets", pages: self.full ? 2 : 4, app)
            guard self.full else { return }
            self.page("profile.goal", "03-goal", app)
            self.page("profile.bodyStats", "04-bodystats", pages: 2, app)
        }
        scrollTop(app)

        if full {
            page("profile.category.food", "05-food", app) { app in
                self.page("profile.diet", "06-diet", pages: 2, app)
                self.page("profile.favourites", "07-favourites", pages: 2, app)
                self.page("profile.likes", "08-likes", app)
                self.page("profile.mealSplit", "09-mealsplit", pages: 2, app)
            }
            page("profile.category.currency", "10-currency", pages: 2, app)
            page("profile.category.features", "11-features", app)
            page("profile.category.appearance", "12-appearance", pages: 2, app)
        }

        // Language, with the voice settings under the picker (busiest).
        page("profile.category.language", "14-language-voice", pages: full ? 4 : 7, app)
        scrollTop(app)

        if full {
            page("profile.reminders", "15-reminders", pages: 2, app)
            page("profile.category.ai", "16-ai", pages: 2, app)
        }

        // Data & iCloud (busiest), with Apple Health.
        page("profile.category.data", "17-data", pages: full ? 3 : 5, app) { app in
            guard self.full else { return }
            self.page("profile.appleHealth", "18-health", pages: 2, app)
        }
        scrollTop(app)

        if full {
            page("profile.category.help", "19-help", pages: 2, app) { app in
                self.page("profile.privacy", "20-privacy", app)
            }
            scrollTop(app)
            page("profile.card", "21-editprofile", pages: 2, app)
        }
    }
}
