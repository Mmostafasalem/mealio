import XCTest

/// Voice commands end to end, with a phrase handed in (`-NourloVoiceTestPhrase`)
/// instead of the microphone: a question answered on the card, an item taken out
/// of the cart, the review cards (food, a word not found, several commands) and
/// Profile › Voice. Screenshots go to /tmp/r4-voice as well as the test report.
@MainActor
final class VoiceCommandsUITests: XCTestCase {

    private static let folder = "/tmp/r4-voice"

    private func shot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: screenshot); a.name = name; a.lifetime = .keepAlways; add(a)
        try? FileManager.default.createDirectory(atPath: Self.folder, withIntermediateDirectories: true)
        try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: "\(Self.folder)/\(name).png"))
    }

    private func wait(_ element: XCUIElement, _ name: String, timeout: TimeInterval = 40) -> Bool {
        if element.waitForExistence(timeout: timeout) { return true }
        shot("debug-missing-" + name)
        return false
    }

    private func launch(_ extra: [String], emptyKitchen: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO",
                               "-NourloUITesting", "YES", "-enabledFeatures_v1", "tracking,meals,groceries,workouts",
                               "-voiceLanguage_v1", "en"] + (emptyKitchen ? ["-NourloEmptyKitchen"] : []) + extra
        app.launch()
        return app
    }

    private func openVoice(_ app: XCUIApplication) {
        let plus = app.buttons["navigation.quickActions"].firstMatch
        XCTAssertTrue(wait(plus, "quick-actions"))
        let row = app.buttons["quickActions.voice"].firstMatch
        for _ in 0..<3 {
            if !row.exists { plus.tap() }
            if row.waitForExistence(timeout: 8), row.isHittable {
                row.tap()
                for _ in 0..<3 where !row.waitForNonExistence(timeout: 6) { if row.isHittable { row.tap() } }
                return
            }
        }
        XCTFail("the voice quick action isn't there")
    }

    /// Pulls the sheet up to full height, so the whole card is in the screenshot.
    private func expand(_ app: XCUIApplication) {
        let bar = app.navigationBars["Voice"].firstMatch
        guard bar.waitForExistence(timeout: 10) else { return }
        for _ in 0..<4 where bar.frame.minY > app.frame.height * 0.3 {
            // From the grabber just above the title, all the way up.
            bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: -0.3))
                .press(forDuration: 0.3, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)))
            Thread.sleep(forTimeInterval: 1.5)
        }
    }

    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// The card with a big number, straight away: a question is answered, nothing is saved.
    func testAQuestionIsAnsweredOnTheCard() {
        continueAfterFailure = false
        let app = launch(["-NourloVoiceTestPhrase", "how many calories do I have left"])
        openVoice(app)
        let value = app.staticTexts["voice.answer.value"]
        XCTAssertTrue(wait(value, "answer", timeout: 90))
        XCTAssertFalse(value.label.isEmpty)
        XCTAssertFalse(app.buttons["voice.confirm"].exists, "a question needs no confirming")
        shot("5-answer-card-calories-left")
    }

    /// Milk added by voice, then taken out again by voice in a second launch.
    func testRemoveFromCartTakesTheItemOut() {
        continueAfterFailure = false
        var app = launch(["-NourloVoiceTestPhrase", "add milk to my cart"])
        openVoice(app)
        let confirm = app.buttons["voice.confirm"]
        XCTAssertTrue(wait(confirm, "add-confirm"))
        confirm.tap()
        let result = app.staticTexts["voice.result"]
        if !result.waitForExistence(timeout: 15), confirm.exists { confirm.tap() }
        XCTAssertTrue(wait(result, "add-result"))
        XCTAssertTrue(result.label.contains("to your shopping list"), result.label)
        app.terminate()

        // The cart is kept this time.
        app = launch(["-NourloVoiceTestPhrase", "remove milk from my cart"], emptyKitchen: false)
        openVoice(app)
        XCTAssertTrue(wait(app.buttons["voice.confirm"], "remove-confirm"))
        shot("6-remove-from-cart-card")
        app.buttons["voice.confirm"].tap()
        let removed = app.staticTexts["voice.result"]
        if !removed.waitForExistence(timeout: 15), app.buttons["voice.confirm"].exists { app.buttons["voice.confirm"].tap() }
        XCTAssertTrue(wait(removed, "remove-result"))
        XCTAssertTrue(removed.label.hasPrefix("Removed"), removed.label)
        XCTAssertTrue(removed.label.contains("from your shopping list"), removed.label)
    }

    // MARK: Screenshots of every card

    func testListeningScreenShowsExamplesAndHelp() {
        let app = launch(["-NourloVoiceTestListening", "YES"])
        openVoice(app)
        let help = app.buttons["voice.help"]
        XCTAssertTrue(wait(help, "help"))
        XCTAssertTrue(app.staticTexts["Try saying"].exists)
        shot("1-voice-sheet-examples")
        help.tap()
        XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 10))
        shot("1b-what-can-i-say")
    }

    func testFoodCardShowsCountGramsKcalAndStock() {
        let app = launch(["-NourloVoiceTestPhrase", "I had 2 veggie burgers for lunch",
                          "-NourloSeedStock", "Veggie burger, on bun=440"])
        openVoice(app)
        let summary = app.staticTexts["voice.food.summary"]
        XCTAssertTrue(wait(summary, "summary"))
        XCTAssertEqual(summary.label, "2 × veggie burger · 220 g · 493 kcal")
        XCTAssertTrue(any(app, "stockLine.from").exists, "the card says which stock item it comes from")
        expand(app)
        shot("2-food-card-count-grams-kcal-stock")
    }

    /// Each food is one plain line; a tap opens its details (UX review N17).
    func testAFoodOpensItsDetailsWithATap() {
        continueAfterFailure = false
        let app = launch(["-NourloVoiceTestPhrase", "I had 2 veggie burgers for lunch"])
        openVoice(app)
        let summary = app.staticTexts["voice.food.summary"]
        XCTAssertTrue(wait(summary, "summary"))
        XCTAssertEqual(summary.label, "2 × veggie burger · 220 g · 493 kcal")
        // Closed: no steppers, boxes or Remove, so the meal reads at a glance.
        XCTAssertFalse(app.buttons["voice.food.amount"].exists)
        XCTAssertFalse(app.buttons["voice.food.remove"].exists)
        // Touching the card stops the countdown: the button no longer counts down.
        app.buttons["voice.food.row"].firstMatch.tap()
        XCTAssertTrue(wait(app.buttons["voice.food.amount"], "amount", timeout: 10))
        XCTAssertFalse(app.buttons["voice.confirm"].label.contains("("), app.buttons["voice.confirm"].label)
        XCTAssertTrue(app.buttons["voice.food.count"].exists)
        XCTAssertTrue(app.buttons["One more"].exists)
        let kcal = app.buttons["voice.food.kcal"]
        XCTAssertTrue(kcal.exists)
        XCTAssertTrue((kcal.value as? String ?? "").contains("estimated"))
        XCTAssertTrue(app.staticTexts["Estimated from the food and amount. Tap to type your own."].exists,
                      "says the calories can be typed")
        expand(app)
        shot("2b-food-details-open")
        // Remove takes the food off the card; nothing is left to log.
        app.buttons["voice.food.remove"].tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: summary)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 10), .completed)
        XCTAssertFalse(app.buttons["voice.confirm"].isEnabled)
    }

    func testAWordNotFoundShowsChipsWithSuggestions() {
        let app = launch(["-NourloVoiceTestPhrase", "I had two eggs and a bowl of brocolli soop"])
        openVoice(app)
        let chip = app.buttons["voice.missing.chip"].firstMatch
        XCTAssertTrue(wait(chip, "chip"))
        XCTAssertTrue(any(app, "voice.missing").exists)
        XCTAssertTrue(app.buttons["voice.missing.suggestion"].firstMatch.exists, "suggestions for the word not found")
        expand(app)
        for _ in 0..<3 where !chip.isHittable { app.scrollViews.firstMatch.swipeUp() }
        // The old "Couldn't find:" line is gone from the food card.
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Couldn't find")).firstMatch.exists)
        shot("3-word-not-found-chips")
    }

    func testSeveralCommandsShowOneCard() {
        let app = launch(["-NourloVoiceTestPhrase", "log a banana and add milk to my cart"])
        openVoice(app)
        XCTAssertTrue(wait(app.buttons["voice.confirm"], "confirm"))
        XCTAssertTrue(app.buttons["voice.confirm"].label.contains("Do all 2"), app.buttons["voice.confirm"].label)
        expand(app)
        shot("4-several-commands-card")
    }

    func testVoiceSettingsShowReadAloudAndCredits() {
        let app = launch([])
        let profileButton = app.buttons["home.profile"].firstMatch
        XCTAssertTrue(wait(profileButton, "home-profile"))
        for _ in 0..<3 where !app.navigationBars["Profile"].waitForExistence(timeout: 4) {
            if profileButton.exists, profileButton.isHittable { profileButton.tap() }
        }
        // Voice settings are on Profile › Language, under the language picker.
        let voice = app.buttons["profile.category.language"].firstMatch
        for _ in 0..<10 where !(voice.exists && voice.isHittable) { app.swipeUp() }
        voice.tap()
        XCTAssertTrue(app.navigationBars["Language"].waitForExistence(timeout: 10))
        shot("7a-profile-voice-top")
        let toggle = app.switches["voice.speakAnswers"].firstMatch
        for _ in 0..<8 where !(toggle.exists && toggle.isHittable) { app.swipeUp() }
        XCTAssertTrue(toggle.exists, "read answers aloud")
        shot("7b-profile-voice-read-aloud")
        let credit = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "NVIDIA (CC BY 4.0)")).firstMatch
        for _ in 0..<8 where !(credit.exists && credit.isHittable) { app.swipeUp() }
        XCTAssertTrue(credit.exists, "the speech model credit")
        XCTAssertTrue(credit.label.contains("FluidAudio (Apache 2.0)"), credit.label)
        shot("7c-profile-voice-credits")
        let names = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Open Food Facts (ODbL) and Wikidata (CC0)")).firstMatch
        for _ in 0..<8 where !(names.exists && names.isHittable) { app.swipeUp() }
        XCTAssertTrue(names.exists, "the food name credit")
        shot("7d-profile-voice-food-name-credits")
    }
}
