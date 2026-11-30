import XCTest

/// Screenshots of the app's shell for the polish pass: welcome, every onboarding step, quick
/// actions, the voice sheet and the guided tour. Pictures go to `NOURLO_SHOTS_DIR`;
/// `NOURLO_SHOTS_STYLE` = `light`, `dark` (the app's own dark setting), `large` (largest
/// accessibility text), `de` or `ar`. `large`, `de` and `ar` take welcome, four onboarding steps
/// and the voice sheet only. Skipped unless `NOURLO_SHOTS_DIR` is set.
@MainActor
final class PolishShellShotTests: XCTestCase {
    override func setUpWithError() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["NOURLO_SHOTS_DIR"] == nil, "screenshots only")
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
    }

    private var style: String { ProcessInfo.processInfo.environment["NOURLO_SHOTS_STYLE"] ?? "light" }
    private var full: Bool { style == "light" || style == "dark" }

    private var styleArguments: [String] {
        switch style {
        case "dark": return ["-appearanceOverride_v1", "dark", "-voiceLanguage_v1", "en"]
        case "large": return ["-appearanceOverride_v1", "light", "-voiceLanguage_v1", "en",
                              "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        case "de", "ar": return ["-appearanceOverride_v1", "light", "-voiceLanguage_v1", style]
        default: return ["-appearanceOverride_v1", "light", "-voiceLanguage_v1", "en"]
        }
    }

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-NourloUITesting", "YES", "-aiSharingConsent_v1", "NO", "-bowlGuideVisible_v2", "NO",
                               "-enabledFeatures_v1", "tracking,meals,groceries,workouts"] + styleArguments + extra
        app.launch()
        return app
    }

    private func pause(_ seconds: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    private func shot(_ name: String) {
        let dir = ProcessInfo.processInfo.environment["NOURLO_SHOTS_DIR"] ?? NSTemporaryDirectory()
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(style)-\(name).png"))
    }

    // MARK: Onboarding

    private func onboarding(_ jump: String?, _ extra: [String] = []) -> XCUIApplication {
        var args = ["-hasCompletedOnboarding", "NO", "-hasSeenWelcome", jump == "welcome" ? "NO" : "YES"] + extra
        if let jump, jump != "welcome" { args += ["-NourloOnboardingJump", jump] }
        return launch(args)
    }

    func testOnboarding() {
        var steps: [(String, String?, [String])] = [("00-welcome", "welcome", []), ("01-name", nil, [])]
        if full {
            steps += [("02-features", "features", []), ("03-height", "height", []), ("04-weight", "weight", []),
                      ("05-activity", "activity", []), ("06-goal", "goal", []), ("08-diet", "diet", []),
                      ("09-likes", "likes", []), ("10-favorites", "favorites", ["-NourloOnboardingLikes", "default"]),
                      ("11-favorites-edit", "favorites", ["-NourloOnboardingLikes", "default", "-NourloOnboardingEditFoods", "YES"]),
                      ("12-week", "week", []), ("13-account", "account", ["-onlineAIOffered_v1", "YES"]),
                      ("14-alerts", "alerts", [])]
        } else {
            steps += [("03-height", "height", []), ("06-goal", "goal", []), ("09-likes", "likes", [])]
        }
        for (name, jump, extra) in steps {
            let app = onboarding(jump, extra)
            pause(name == "00-welcome" ? 3 : 4)
            shot(name)
            if name == "01-name" && full {
                // The keyboard up, as people see it while typing.
                let age = app.textFields["onboarding.age"]
                if age.waitForExistence(timeout: 5) { age.tap(); pause(1.5); shot("01-name-keyboard") }
            }
            if name == "11-favorites-edit" && full {
                // A section opens without choosing anything; Select all, then the same button undoes it.
                let tile = app.buttons["favorites.section.vegetables"]
                for _ in 0..<6 where !(tile.exists && tile.isHittable) { app.swipeUp(velocity: .slow) }
                if tile.exists {
                    tile.tap(); pause(1.5); shot("11b-section-open")
                    let all = app.buttons["favorites.selectAll.vegetables"]
                    if all.waitForExistence(timeout: 5) {
                        all.tap(); pause(1.2); shot("11c-select-all")
                        all.tap(); pause(1.2); shot("11d-undo")
                    }
                }
            }
            if name == "06-goal" && full {
                let lose = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Lose weight'")).firstMatch
                if lose.waitForExistence(timeout: 5) {
                    lose.tap(); pause(0.8)
                    app.buttons["onboarding.goal.continue"].tap(); pause(2)
                    shot("07-pace")
                }
            }
            app.terminate()
        }
    }

    // MARK: Quick actions and voice

    private func openQuickActions(_ app: XCUIApplication) -> Bool {
        let nourlo = app.buttons["navigation.quickActions"].firstMatch
        guard nourlo.waitForExistence(timeout: 40) else { return false }
        pause(1.5)
        nourlo.tap()
        return app.buttons["quickActions.done"].waitForExistence(timeout: 5)
    }

    private func openVoice(_ app: XCUIApplication) {
        let row = app.buttons["quickActions.voice"].firstMatch
        for _ in 0..<3 {
            if !row.exists { _ = openQuickActions(app) }
            if row.waitForExistence(timeout: 8), row.isHittable {
                pause(0.6)
                row.tap()
                for _ in 0..<3 where !row.waitForNonExistence(timeout: 6) { if row.isHittable { row.tap() } }
                return
            }
        }
        XCTFail("no voice quick action")
    }

    func testQuickActionsAndVoice() {
        let base = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-onlineAIOffered_v1", "YES"]
        if full {
            let app = launch(base)
            guard openQuickActions(app) else { return XCTFail("quick actions did not open") }
            pause(1.2); shot("20-quickactions")
            let more = app.buttons["quickActions.more"]
            if more.exists { more.tap(); pause(1.2); shot("21-quickactions-more") }
            app.terminate()
        }
        // The listening sheet with examples, and its help page.
        var app = launch(base + ["-NourloVoiceTestListening", "YES"])
        _ = openQuickActions(app)
        openVoice(app)
        pause(2); shot("22-voice-listening")
        if full {
            let help = app.buttons["voice.help"]
            if help.waitForExistence(timeout: 5) { help.tap(); pause(1.5); shot("23-voice-help") }
        }
        app.terminate()
        // A review card for food.
        let phrase = style == "de" ? "ich hatte 2 Eier zum Frühstück" : style == "ar" ? "أكلت بيضتين على الفطور" : "I had 2 eggs for breakfast"
        app = launch(base + ["-NourloEmptyKitchen", "-NourloVoiceTestPhrase", phrase])
        _ = openQuickActions(app)
        openVoice(app)
        pause(4); shot("24-voice-card")
        app.terminate()
        if full {
            app = launch(base + ["-NourloEmptyKitchen", "-NourloVoiceTestPhrase", "I had two eggs and a bowl of brocolli soop"])
            _ = openQuickActions(app)
            openVoice(app)
            pause(4); shot("25-voice-missing")
            app.terminate()
            app = launch(base + ["-NourloEmptyKitchen", "-NourloVoiceTestPhrase", "how many calories do I have left"])
            _ = openQuickActions(app)
            openVoice(app)
            pause(4); shot("26-voice-answer")
            app.terminate()
        }
    }

    // MARK: Tour

    func testTour() throws {
        try XCTSkipUnless(full, "light and dark only")
        let app = launch(["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-NourloShowTour", "YES",
                          "-guidedTourSeen_v1", "NO"])
        let title = app.staticTexts["tour.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 30))
        var step = 1
        while title.waitForExistence(timeout: 5), step < 30 {
            pause(1.8)
            let label = title.label
            shot(String(format: "3%02d-tour", step))
            app.buttons["tour.next"].tap()
            let moved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false OR label != %@", label), object: title)
            _ = XCTWaiter.wait(for: [moved], timeout: 6)
            step += 1
        }
    }
}
