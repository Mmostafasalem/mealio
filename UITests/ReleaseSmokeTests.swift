import XCTest

@MainActor
final class ReleaseSmokeTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        // An interrupted landscape run leaves the simulator rotated; start upright.
        XCUIDevice.shared.orientation = .portrait
    }

    /// The system tab bar's buttons carry their names, not identifiers: "tab.home"
    /// → "Home", …. Quick actions ("navigation.quickActions") is Nourlo at the top
    /// of each tab, an ordinary button with that identifier.
    private static let tabNames = ["tab.home": "Home", "tab.meals": "Meals", "tab.shop": "Shop",
                                   "tab.train": "Train"]

    private func control(_ id: String, in app: XCUIApplication) -> XCUIElement {
        if let name = Self.tabNames[id] { return app.tab(name) }
        return app.buttons[id].firstMatch
    }

    private func tap(_ id: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let control = self.control(id, in: app)
        func isVisibleForTap() -> Bool {
            guard control.exists && control.isHittable else { return false }
            // The custom tab bar already reserves its bottom inset. Applying a
            // second artificial bottom margin rejects valid SE tap targets.
            // The Home avatar and bowl are header controls right under the status bar,
            // so the bottom-reach margin does not apply to it either.
            var safeFrame = (id.hasPrefix("tab.") || id == "navigation.quickActions" || id == "home.profile" || id == "mascot.guide") ? app.frame : app.frame.insetBy(dx: 0, dy: 40)
            if id.hasPrefix("favorite.item."), app.scrollViews["favorites.list"].exists {
                safeFrame = safeFrame.intersection(app.scrollViews["favorites.list"].frame.insetBy(dx: 0, dy: 4))
            } else if id.hasPrefix("favorite.item."), app.collectionViews.firstMatch.exists {
                safeFrame = safeFrame.intersection(app.collectionViews.firstMatch.frame.insetBy(dx: 0, dy: 12))
            }
            return safeFrame.contains(CGPoint(x: control.frame.midX, y: control.frame.midY))
                && safeFrame.intersection(control.frame).height >= min(44, control.frame.height)
        }
        _ = control.waitForExistence(timeout: 2)
        if id == "navigation.quickActions" {
            XCTAssertGreaterThanOrEqual(control.frame.width, 44 - 0.001, file: file, line: line)
            XCTAssertGreaterThanOrEqual(control.frame.height, 44 - 0.001, file: file, line: line)
        }
        for _ in 0..<30 {
            if isVisibleForTap() { break }
            // Fixed CTAs can cover the app's default swipe origin at large
            // text sizes. Scroll the actual list rather than the footer.
            if app.scrollViews["favorites.list"].exists {
                // The favourites chips scroll vertically; the first scroll view
                // on that screen is the sideways category strip. A short, slow
                // drag (either way) keeps a chip from flying past the viewport.
                let list = app.scrollViews["favorites.list"]
                let reverse = control.exists && control.frame.midY < list.frame.minY
                let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: reverse ? 0.35 : 0.65))
                let end = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: reverse ? 0.65 : 0.35))
                start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
            } else if app.collectionViews.firstMatch.exists {
                let list = app.collectionViews.firstMatch
                let reverse = control.exists && control.frame.midY < list.frame.minY
                // Near the right edge: the middle of a list can hold its own drag
                // controls (Profile's appearance cord), which would swallow the scroll.
                let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: reverse ? 0.4 : 0.7))
                let end = list.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: reverse ? 0.7 : 0.4))
                // A short drag with a hold avoids flinging past unmaterialized
                // large-text rows in SwiftUI's lazy list.
                start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
            } else if app.scrollViews.firstMatch.exists {
                app.scrollViews.firstMatch.swipeUp()
            } else {
                app.swipeUp()
            }
        }
        XCTAssertTrue(control.exists, id, file: file, line: line)
        XCTAssertTrue(control.isHittable, "Unreachable control: \(id)", file: file, line: line)
        XCTAssertTrue(isVisibleForTap(), "Control outside safe tap area: \(id)", file: file, line: line)
        XCTAssertTrue(control.isEnabled, "Disabled control: \(id)", file: file, line: line)
        // SwiftUI springs may expose a hittable destination before its frame
        // settles. Wait on geometry, rather than tapping a moving coordinate.
        let deadline = Date().addingTimeInterval(5)
        var frame = control.frame
        var stableSince = Date()
        while Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            let next = control.frame
            if next != frame || !control.isHittable { stableSince = Date(); frame = next }
            if Date().timeIntervalSince(stableSince) >= 0.8 { break }
        }
        control.tap()
    }

    /// Profile opens from the avatar at the top of Home.
    /// Opens Profile from Home's avatar and confirms it opened. Right after
    /// onboarding or a tab switch the tap can land mid-transition and be lost,
    /// so the avatar is tapped again (up to three times) until Profile shows.
    private func openProfile(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        tap("tab.home", in: app, file: file, line: line)
        let profile = app.navigationBars["Profile"]
        for _ in 0..<3 {
            tap("home.profile", in: app, file: file, line: line)
            if profile.waitForExistence(timeout: 3) { return }
            // Already off Home: the push is still running, so don't tap again.
            if !app.buttons["home.profile"].exists, profile.waitForExistence(timeout: 5) { return }
        }
        XCTFail("Profile didn't open", file: file, line: line)
    }

    /// Waits until an element is gone (a sheet finished dismissing).
    private func waitUntilGone(_ element: XCUIElement, timeout: TimeInterval = 5,
                               file: StaticString = #filePath, line: UInt = #line) {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: timeout), .completed,
                       "\(element) is still on screen", file: file, line: line)
    }

    /// Opens the quick actions from Nourlo and picks a pill (behind "More" if it's
    /// one of the later ones). A tap on Nourlo can be swallowed while a sheet is still
    /// animating away, so this re-taps Nourlo if the pills didn't open.
    private func chooseQuickAction(_ action: String, in app: XCUIApplication,
                                   file: StaticString = #filePath, line: UInt = #line) {
        let plus = control("navigation.quickActions", in: app)
        let row = app.buttons["quickActions." + action].firstMatch
        let more = app.buttons["quickActions.more"].firstMatch
        let close = app.buttons["quickActions.done"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 5), file: file, line: line)
        for _ in 0..<3 {
            if !row.exists && !close.exists { tap("navigation.quickActions", in: app, file: file, line: line) }
            let deadline = Date().addingTimeInterval(3)
            while Date() < deadline {
                if row.exists && row.isHittable {
                    row.tap()
                    return
                }
                if !row.exists, more.exists, more.isHittable { more.tap() }
                RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            }
        }
        XCTFail("Quick action \(action) never appeared", file: file, line: line)
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func advance(_ source: String, to destination: String, in app: XCUIApplication) {
        // About you starts with an empty age and Next waits for one (UX review N19).
        if source == "onboarding.name.continue" { enterAge(in: app) }
        // A scroll can consume the first physical tap on iOS. Retry only an
        // unchanged navigation screen, never a selection or destructive action.
        for _ in 0..<2 {
            tap(source, in: app)
            if app.buttons[destination].waitForExistence(timeout: 5) { return }
            if !app.buttons[source].exists { break }
        }
        // "Chat with Nourlo?" shows only while the server offers online AI: go on without an account.
        let skip = app.buttons["onboarding.account.skip"]
        if !app.buttons[destination].exists, skip.exists {
            skip.tap()
            _ = app.buttons[destination].waitForExistence(timeout: 5)
        }
        XCTAssertTrue(app.buttons[destination].exists, "Navigation did not reach \(destination)")
    }

    /// Types an age into About you's empty age box and closes the keyboard.
    private func enterAge(_ years: String = "34", in app: XCUIApplication) {
        let age = app.textFields["onboarding.age"]
        guard age.waitForExistence(timeout: 5) else { return }
        if let value = age.value as? String, !value.isEmpty { return }
        age.tap()
        age.typeText(years)
        let done = app.buttons["onboarding.keyboardDone"]
        if done.waitForExistence(timeout: 2) { done.tap() }
    }

    /// Every launch goes through here so TipKit tips never cover controls under test.
    private func launchForTesting(_ app: XCUIApplication) {
        if !app.launchArguments.contains("-NourloUITesting") {
            app.launchArguments += ["-NourloUITesting", "YES"]
        }
        // Every feature at launch, whatever an earlier test chose in onboarding
        // (the choice it saved stays on the simulator).
        if !app.launchArguments.contains("-enabledFeatures_v1") {
            app.launchArguments += ["-enabledFeatures_v1", "tracking,meals,groceries,workouts"]
        }
        app.launch()
    }

    /// Onboarding with only Workouts chosen: no diet or favourite-food screens,
    /// and the tab bar holds Home, Train and quick actions only.
    func testOnboardingWithOnlyWorkoutsShowsHomeAndTrain() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "NO", "-hasCompletedOnboarding", "NO", "-aiSharingConsent_v1", "NO"]
        launchForTesting(app)
        advance("onboarding.start", to: "onboarding.name.continue", in: app)
        advance("onboarding.name.continue", to: "onboarding.features.continue", in: app)
        XCTAssertTrue(app.staticTexts["What do you want Nourlo for?"].exists)
        // Second of all the screens (how many depends on the features and whether online AI is offered).
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '2 / '")).firstMatch.exists)
        capture("onboarding-features-all")
        for feature in ["tracking", "meals", "groceries"] {
            let row = app.buttons["onboarding.feature." + feature]
            // A busy simulator can drop a tap; tap again only while the row is still on.
            for _ in 0..<2 where row.isSelected {
                tap("onboarding.feature." + feature, in: app)
                let off = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == false"), object: row)
                _ = XCTWaiter.wait(for: [off], timeout: 5)
            }
            XCTAssertFalse(row.isSelected, feature)
        }
        XCTAssertTrue(app.buttons["onboarding.feature.workouts"].isSelected)
        XCTAssertTrue(app.staticTexts["2 / 7"].waitForExistence(timeout: 3) || app.staticTexts["2 / 8"].exists)
        capture("onboarding-features-workouts")
        advance("onboarding.features.continue", to: "onboarding.height.continue", in: app)
        advance("onboarding.height.continue", to: "onboarding.weight.continue", in: app)
        advance("onboarding.weight.continue", to: "onboarding.activity.continue", in: app)
        advance("onboarding.activity.continue", to: "onboarding.goal.continue", in: app)
        // No diet, favourite-food or week screens for workouts: the goal leads to reminders and Health.
        advance("onboarding.goal.continue", to: "onboarding.alerts.finish", in: app)
        XCTAssertTrue(app.staticTexts["7 / 7"].exists || app.staticTexts["8 / 8"].exists, "7 screens, 8 with the AI account step")
        // Only the workout reminder is offered.
        XCTAssertTrue(app.buttons["onboarding.alerts.workout"].exists)
        XCTAssertFalse(app.buttons["onboarding.alerts.breakfast"].exists)
        capture("onboarding-alerts-workouts")
        // Like `advance`: a tap right after a push can be lost, so retry while the screen is unchanged.
        for _ in 0..<3 {
            tap("onboarding.alerts.finish", in: app)
            if control("tab.home", in: app).waitForExistence(timeout: 10) { break }
            if !app.buttons["onboarding.alerts.finish"].exists { break }
        }

        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(control("tab.home", in: app).waitForExistence(timeout: 15))
        XCTAssertTrue(control("tab.train", in: app).exists)
        XCTAssertTrue(control("navigation.quickActions", in: app).exists)
        XCTAssertFalse(tabBar.buttons["Meals"].exists)
        XCTAssertFalse(tabBar.buttons["Shop"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["home.workoutSummary"].firstMatch.waitForExistence(timeout: 5))
        capture("home-workouts-only")
        tap("tab.train", in: app)
        capture("train-workouts-only")
        // Profile › Features shows the same choice; Workouts is the last one on, so it can't be turned off.
        openProfile(in: app)
        tap("profile.category.features", in: app)
        let workouts = app.descendants(matching: .any)["profile.feature.workouts"].firstMatch
        for _ in 0..<8 where !(workouts.exists && workouts.isHittable) { app.swipeUp() }
        XCTAssertTrue(workouts.isHittable)
        XCTAssertFalse(workouts.isEnabled)
        capture("profile-features-workouts-only")
    }

    /// `diets`: the diet chips to pick (`DietaryPreference` raw values). `favourites` runs on "Pick your foods".
    private func onboard(_ app: XCUIApplication, largeText: Bool = false, diets: [String] = [],
                         favourites: (() -> Void)? = nil) {
        app.launchArguments = ["-hasSeenWelcome", "NO", "-hasCompletedOnboarding", "NO", "-aiSharingConsent_v1", "NO"]
        if largeText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        launchForTesting(app)
        advance("onboarding.start", to: "onboarding.name.continue", in: app)
        // Name, age and gender share the first page; age is a number with minus and plus.
        XCTAssertTrue(app.textFields["onboarding.age"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["One year older"].exists)
        // No age is assumed: the box is empty and Next waits for one (UX review N19).
        XCTAssertEqual((app.textFields["onboarding.age"].value as? String) ?? "", "")
        XCTAssertFalse(app.buttons["onboarding.name.continue"].isEnabled, "Next waits for an age")
        // One line says what gender does, Other included.
        XCTAssertTrue(app.staticTexts["onboarding.genderNote"].exists)
        enterAge(in: app)
        XCTAssertTrue(app.buttons["onboarding.name.continue"].isEnabled)
        // What Nourlo is for: every feature starts on, so the full app (and every other test) stays the same.
        advance("onboarding.name.continue", to: "onboarding.features.continue", in: app)
        for feature in ["tracking", "meals", "groceries", "workouts"] {
            XCTAssertTrue(app.buttons["onboarding.feature." + feature].isSelected, feature)
        }
        advance("onboarding.features.continue", to: "onboarding.height.continue", in: app)
        advance("onboarding.height.continue", to: "onboarding.weight.continue", in: app)
        advance("onboarding.weight.continue", to: "onboarding.activity.continue", in: app)
        advance("onboarding.activity.continue", to: "onboarding.goal.continue", in: app)
        advance("onboarding.goal.continue", to: "onboarding.diet.continue", in: app)
        for diet in diets {
            let chip = app.buttons["onboarding.diet." + diet].firstMatch
            XCTAssertTrue(chip.waitForExistence(timeout: 5), diet)
            chip.tap()
            let on = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: chip)
            XCTAssertEqual(XCTWaiter.wait(for: [on], timeout: 5), .completed, diet)
        }
        // "What do you like to eat?" comes next, with sensible chips already on.
        advance("onboarding.diet.continue", to: "onboarding.likes.continue", in: app)
        XCTAssertTrue(app.buttons["likes.chip.fruit"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["likes.chip.fruit"].isSelected, "everyday chips start on")
        // The foods screen builds its ready list as it opens; give a slow machine time.
        tap("onboarding.likes.continue", in: app)
        if !app.buttons["onboarding.favorites.finish"].waitForExistence(timeout: 20),
           app.buttons["onboarding.likes.continue"].exists {
            tap("onboarding.likes.continue", in: app)
        }
        XCTAssertTrue(app.buttons["onboarding.favorites.finish"].waitForExistence(timeout: 20), "Navigation did not reach the foods screen")
        // "Pick your foods" opens with a ready list from the diet and goal, already
        // past the minimum, so Next works straight away.
        let finish = app.buttons["onboarding.favorites.finish"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true AND label BEGINSWITH 'Continue with'"), object: finish)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 5), .completed, "the ready list meets the minimum")
        XCTAssertTrue(app.descendants(matching: .any)["favorites.yourList"].firstMatch.waitForExistence(timeout: 5))
        favourites?()
        advance("onboarding.favorites.finish", to: "onboarding.week.continue", in: app)
        advance("onboarding.week.continue", to: "onboarding.alerts.finish", in: app)
        tap("onboarding.alerts.finish", in: app)
        XCTAssertTrue(control("tab.home", in: app).waitForExistence(timeout: 15))
    }

    /// Opens onboarding straight on "Pick your foods" with these diets (comma-separated
    /// raw values), runs `check`, then goes on to the next screen. (The full walk through
    /// onboarding, with the ready list, is `onboard`.)
    private func openFoodsScreen(_ app: XCUIApplication, diets: String, check: () -> Void) {
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "NO", "-aiSharingConsent_v1", "NO",
                               "-NourloOnboardingJump", "favorites", "-NourloOnboardingDiets", diets,
                               "-NourloOnboardingLikes", "default", "-NourloOnboardingEditFoods", "YES"]
        launchForTesting(app)
        let finish = app.buttons["onboarding.favorites.finish"]
        XCTAssertTrue(finish.waitForExistence(timeout: 30), "the foods screen")
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true AND label BEGINSWITH 'Continue with'"), object: finish)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 30), .completed, "the ready list meets the minimum")
        XCTAssertTrue(app.descendants(matching: .any)["favorites.yourList"].firstMatch.waitForExistence(timeout: 10))
        RunLoop.current.run(until: Date().addingTimeInterval(1))
        check()
        // The list is saved only at the end of onboarding; "Continue with N foods" moves on to the week.
        for _ in 0..<2 where !app.buttons["onboarding.week.continue"].exists {
            tap("onboarding.favorites.finish", in: app)
            if app.buttons["onboarding.week.continue"].waitForExistence(timeout: 30) { break }
        }
        XCTAssertTrue(app.buttons["onboarding.week.continue"].exists, "Next goes on to the week")
    }

    /// Also writes the screenshot to /tmp/r2-onb (review proof for the tester feedback).
    private func proof(_ name: String) {
        capture(name)
        let dir = URL(fileURLWithPath: "/tmp/r2-onb")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent(name + ".png"))
    }

    /// "Select more foods" in an open section goes back to the list and every section
    /// (tapped again if a busy simulator dropped the tap).
    private func backToSections(_ app: XCUIApplication) {
        let yourList = app.descendants(matching: .any)["favorites.yourList"].firstMatch
        for _ in 0..<2 where app.buttons["favorites.selectMore"].exists {
            tap("favorites.selectMore", in: app)
            if yourList.waitForExistence(timeout: 15) { break }
        }
        XCTAssertTrue(yourList.exists, "back to the list and the sections")
    }

    /// Tester feedback H1 and H2, vegan: the foods screen opens with a ready list made
    /// from the diet (no Dairy, Meat, Fish or Eggs section; Plant milk instead), foods can
    /// be taken off, starred and added, and an open section has Select all per kind and
    /// "Select more foods".
    func testPickYourFoodsStartsFromAVeganDiet() {
        let app = XCUIApplication()
        openFoodsScreen(app, diets: "vegan") {
            self.proof("vegan-1-ready-list")
            XCTAssertTrue(app.buttons["favorite.item.oat-milk"].isSelected, "plant milk is on the list")
            XCTAssertFalse(app.buttons["favorite.item.greek-yogurt"].exists)
            // Star one, take one off: it stays shown, unpicked, to put back.
            let star = app.buttons["favorite.star.oats"]
            for _ in 0..<2 where star.label != "Remove star from Oats" {
                self.tap("favorite.star.oats", in: app)
                _ = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'Remove star from Oats'"), object: star)], timeout: 15)
            }
            XCTAssertEqual(star.label, "Remove star from Oats", "Oats is starred")
            let banana = app.buttons["favorite.item.banana"]
            // A busy simulator can drop a tap; tap again only while it is still picked.
            for _ in 0..<2 where banana.isSelected {
                self.tap("favorite.item.banana", in: app)
                _ = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == false"), object: banana)], timeout: 15)
            }
            XCTAssertFalse(banana.isSelected, "taken off the list")
            XCTAssertTrue(banana.exists, "and still shown, to put back")
            self.proof("vegan-2-starred-and-removed")
            for gone in ["dairy", "meat", "seafood"] {
                XCTAssertFalse(app.buttons["favorites.section." + gone].exists, gone + " is not offered")
            }
            // What the diet hid is said, with a way to see it anyway.
            // The line sits with the list, which draws lazily: scroll until it is drawn.
            let hiddenLine = app.descendants(matching: .any)["favorites.hiddenLine"].firstMatch
            for _ in 0..<8 where !hiddenLine.exists { app.swipeUp() }
            for _ in 0..<10 where !hiddenLine.exists { app.swipeDown() }
            XCTAssertTrue(hiddenLine.exists, "the hidden line")
            self.tap("favorites.section.plantMilk", in: app)
            XCTAssertTrue(app.buttons["favorites.selectMore"].waitForExistence(timeout: 15))
            self.proof("vegan-3-sections-grid-plant-milk-open")
            self.backToSections(app)
            self.tap("favorites.section.vegetables", in: app)
            let leafy = app.buttons["favorites.selectAll.Leafy greens"]
            XCTAssertTrue(leafy.waitForExistence(timeout: 15))
            self.proof("vegan-4-vegetables-select-all")
            self.tap("favorites.selectAll.Leafy greens", in: app)
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'Clear Leafy greens'"),
                                                                          object: leafy)], timeout: 15), .completed)
            self.backToSections(app)
            XCTAssertTrue(app.descendants(matching: .any)["favorites.yourList"].firstMatch.waitForExistence(timeout: 15))
            let list = app.scrollViews["favorites.list"]
            list.swipeUp(velocity: .slow)
            self.proof("vegan-5-sections-grid")
        }
    }

    /// Tester feedback H1, no diet: the ready list covers every part of the plan and
    /// every section is offered.
    func testPickYourFoodsStartsFromAnOmnivoreDiet() {
        let app = XCUIApplication()
        openFoodsScreen(app, diets: "") {
            self.proof("omnivore-1-ready-list")
            for id in ["oats", "chicken-breast", "eggs-10", "greek-yogurt", "broccoli", "banana", "brown-rice"] {
                XCTAssertTrue(app.buttons["favorite.item." + id].isSelected, id)
            }
            let list = app.scrollViews["favorites.list"]
            list.swipeUp(velocity: .slow)
            self.proof("omnivore-2-sections-grid")
            self.tap("favorites.section.meat", in: app)
            XCTAssertTrue(app.buttons["favorites.selectAll.Chicken"].waitForExistence(timeout: 5))
            self.proof("omnivore-3-meat-select-all")
            self.backToSections(app)
        }
    }

    func testAppStoreScreenshotCandidates() {
        let app = XCUIApplication()
        onboard(app)
        for name in ["home", "meals", "shop", "train"] {
            tap("tab." + name, in: app)
            capture("store-candidate-" + name)
        }
    }

    /// Explicitly selected live integration test; uses only the default synthetic
    /// local profile in a dedicated disposable simulator. Onboarding has its
    /// own UI journeys; this test starts at the account settings.
    func testLiveGuestSignInChatAndAccountDeletion() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["NOURLO_LIVE_GUEST_UI"] == "1",
                          "Set TEST_RUNNER_NOURLO_LIVE_GUEST_UI=1 on an isolated simulator.")
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] == "Nourlo Guest AI Verification",
                          "This test may delete only its dedicated disposable simulator's app data.")
        let app = XCUIApplication()
        // No "-aiSharingConsent_v1" argument here: a launch argument would override the
        // switch the test turns on (the dedicated simulator is erased before each run).
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES",
                               "-bowlGuideVisible_v2", "YES"]
        launchForTesting(app)
        openProfile(in: app)
        capture("live-guest-profile-navigation")
        tap("profile.category.ai", in: app)
        let guest = app.buttons["profile.guestSignIn"]
        for _ in 0..<16 {
            if guest.exists && guest.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(guest.waitForExistence(timeout: 90))
        tap("profile.guestSignIn", in: app)
        XCTAssertTrue(app.staticTexts["Guest access on this device"].waitForExistence(timeout: 120))
        capture("live-guest-account-allowance")
        let consent = app.switches["profile.aiConsent"]
        for _ in 0..<8 {
            if consent.exists && consent.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(consent.isHittable)
        // The switch's value reads "0"/"1" on older systems and may differ on newer ones; tap until it is on.
        func isOn() -> Bool { ["1", "on", "true"].contains((consent.value as? String ?? "").lowercased()) }
        for _ in 0..<3 where !isOn() {
            // The custom switch reacts on its knob at the right edge of the row.
            consent.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            RunLoop.current.run(until: Date().addingTimeInterval(1))
        }
        XCTAssertTrue(isOn(), "AI sharing switched on (value: \(consent.value ?? "nil"))")
        tap("tab.home", in: app)
        chooseQuickAction("chat", in: app)
        // The composer grows to several lines, so it may be a text view.
        let field = app.descendants(matching: .any)["Ask about meals or groceries…"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Synthetic connection test: briefly confirm you can help plan a meal.")
        tap("chat.send", in: app)
        // The reply bubble appears empty while it streams; wait for real words in it.
        let reply = app.descendants(matching: .any)["chat.assistantReply"].firstMatch
        XCTAssertTrue(reply.waitForExistence(timeout: 120), "The live authenticated AI must return a response.")
        let hasWords = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label MATCHES %@", ".*[A-Za-z]{3,}.*[A-Za-z]{3,}.*"), object: reply)
        XCTAssertEqual(XCTWaiter.wait(for: [hasWords], timeout: 120), .completed, "The reply has text: \(reply.label)")
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        XCTAssertFalse(app.otherElements["chat.notice"].exists)
        capture("live-guest-online-chat")
        app.buttons["Done"].tap()
        openProfile(in: app)
        tap("profile.category.data", in: app)
        let delete = app.buttons["Delete All Data"]
        for _ in 0..<10 {
            if delete.exists && delete.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(delete.isHittable)
        delete.tap()
        app.alerts.buttons["Delete data"].tap()
        XCTAssertTrue(app.buttons["onboarding.start"].waitForExistence(timeout: 120),
                      "Test account deletion must complete before onboarding restarts.")
        capture("live-guest-account-deleted")
    }

    func testNourloOpensQuickActionsAndLoggingShortcut() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO", "-ownerAISharingConsent_v1", "NO"]
        launchForTesting(app)
        XCTAssertTrue(app.buttons["navigation.quickActions"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["mascot.guide"].exists, "Nourlo at the top is the quick-actions button")
        capture("nourlo-home")
        // A tap in the first moments after a cold launch can be lost while Home
        // finishes its first layout. Retry once.
        tap("navigation.quickActions", in: app)
        if !app.buttons["quickActions.voice"].waitForExistence(timeout: 4) { tap("navigation.quickActions", in: app) }
        // One Nourlo menu (UX review N09): Log by voice, Help with this page, then More.
        XCTAssertTrue(app.buttons["quickActions.voice"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["quickActions.pageHelp"].exists)
        XCTAssertTrue(app.buttons["quickActions.done"].exists, "a close badge on Nourlo")
        XCTAssertFalse(app.buttons["quickActions.logFood"].exists, "shortcuts wait behind More")
        XCTAssertTrue(app.buttons["quickActions.profile"].exists, "Profile opens from Nourlo as well as the avatar")
        XCTAssertFalse(app.buttons["quickActions.meals"].exists, "Meals is a tab")
        capture("nourlo-pills")
        chooseQuickAction("logFood", in: app)
        XCTAssertTrue(app.textFields["Search foods"].waitForExistence(timeout: 8))
        capture("nourlo-log-shortcut")
    }

    /// Profile opens from Nourlo's menu on any tab (owner, 1 Dec 2026), not only from Home's avatar.
    func testNourloMenuOpensProfileFromAnotherTab() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO"]
        launchForTesting(app)
        XCTAssertTrue(app.tabBars.buttons["Train"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Train"].tap()
        chooseQuickAction("profile", in: app)
        XCTAssertTrue(app.navigationBars["Profile"].waitForExistence(timeout: 8), "Profile opens from Nourlo")
    }

    /// Steps through the open tour with Next until `last` is shown (or it ends),
    /// noting which tabs it showed.
    private func stepThroughTour(in app: XCUIApplication, until last: String?) -> (titles: [String], tabs: Set<String>) {
        let title = app.staticTexts["tour.title"]
        var titles: [String] = []
        var selected: Set<String> = []
        for _ in 0..<45 {
            guard title.waitForExistence(timeout: 5) else { break }
            for name in ["Home", "Meals", "Shop", "Train"] where app.tabBars.buttons[name].isSelected { selected.insert(name) }
            if title.label == "Your profile" { XCTAssertTrue(app.navigationBars["Profile"].exists, "the tour opens Profile") }
            titles.append(title.label)
            if let last, title.label == last { break }
            let label = title.label
            // Nourlo's bubble springs to each part; tap Next once it has settled.
            RunLoop.current.run(until: Date().addingTimeInterval(1.2))
            app.buttons["tour.next"].tap()
            let moved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false OR label != %@", label), object: title)
            XCTAssertEqual(XCTWaiter.wait(for: [moved], timeout: 8), .completed)
        }
        return (titles, selected)
    }

    /// UX review N06: no tour by itself; "Help with this page" explains the page on
    /// screen only, and Profile › Help & legal › Take the tour still shows every page.
    func testPageHelpStaysOnItsPageAndProfileTakesTheWholeTour() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO",
                               "-enabledFeatures_v1", "tracking,meals,groceries,workouts"]
        launchForTesting(app)
        let title = app.staticTexts["tour.title"]
        XCTAssertFalse(title.waitForExistence(timeout: 3), "no tour after launch")

        // Help with Meals: only Meals' steps, without leaving Meals.
        app.tabBars.buttons["Meals"].tap()
        chooseQuickAction("pageHelp", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        XCTAssertEqual(title.label, "Your week of meals", "starts on this page, not with the whole tour's hello")
        capture("page-help-meals")
        let meals = stepThroughTour(in: app, until: nil)
        XCTAssertEqual(meals.tabs, ["Meals"], "page help stays on its page")
        XCTAssertFalse(meals.titles.contains("Hi, I'm Nourlo!"))
        XCTAssertLessThanOrEqual(meals.titles.count, 6)
        XCTAssertTrue(title.waitForNonExistence(timeout: 5), "Done ends the page help")

        // The whole tour lives in Profile › Help & legal.
        openProfile(in: app)
        tap("profile.category.help", in: app)
        tap("profile.replayTour", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        XCTAssertEqual(title.label, "Hi, I'm Nourlo!")
        capture("tour-hello")
        let whole = stepThroughTour(in: app, until: "That's everything!")
        XCTAssertEqual(title.label, "That's everything!")
        XCTAssertEqual(whole.tabs, ["Home", "Meals", "Shop", "Train"], "the tour switches tabs itself")
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        app.buttons["tour.next"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5), "Done ends the tour")
        openProfile(in: app)
        XCTAssertTrue(app.navigationBars["Profile"].waitForExistence(timeout: 5))
        capture("profile-from-avatar")
    }

    func testQuickActionsLargeText() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        launchForTesting(app)
        // At the largest text size a cold simulator can still be finishing its
        // first layout when Nourlo appears; a tap then is lost. Retry once.
        tap("navigation.quickActions", in: app)
        if !app.buttons["quickActions.done"].waitForExistence(timeout: 4) { tap("navigation.quickActions", in: app) }
        XCTAssertTrue(app.buttons["quickActions.done"].waitForExistence(timeout: 5))
        capture("quick-actions-large-text")
        chooseQuickAction("logFood", in: app)
        XCTAssertTrue(app.textFields["Search foods"].waitForExistence(timeout: 8))
    }

    func testOnboardingAndAllTabs() {
        let app = XCUIApplication()
        onboard(app)
        for name in ["home", "meals", "shop", "train"] {
            tap("tab." + name, in: app)
            capture("system-" + name)
        }
    }

    func testMetricInfoHasAccessibleTouchTarget() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO"]
        launchForTesting(app)
        let info = app.buttons["More info"].firstMatch
        XCTAssertTrue(info.waitForExistence(timeout: 15))
        // Layout conversion may represent 44pt as 43.99999999999994.
        // Permit numerical roundoff, not a physically smaller touch target.
        let geometryTolerance: CGFloat = 0.001
        XCTAssertGreaterThanOrEqual(info.frame.width, 44 - geometryTolerance)
        XCTAssertGreaterThanOrEqual(info.frame.height, 44 - geometryTolerance)
    }

    /// "N selected" on Favourite foods lists only the chosen foods; tapping again shows all.
    func testFavouriteFoodsSelectedCountShowsOnlyThoseFoods() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO",
                               "-favoriteFoodIDs", "(chicken-breast)"]
        launchForTesting(app)
        tap("home.profile", in: app)
        // Favourite foods lives under Profile › Food & diet.
        let food = app.buttons["profile.category.food"].firstMatch
        XCTAssertTrue(food.waitForExistence(timeout: 10))
        food.tap()
        let row = app.buttons["profile.favourites"].firstMatch
        for _ in 0..<8 where !row.isHittable { app.swipeUp() }
        row.tap()
        let toggle = app.buttons["favorites.selectedOnly"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Chicken Thighs"].waitForExistence(timeout: 5), "the full list first")
        toggle.tap()
        XCTAssertTrue(app.staticTexts["Chicken Breast"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Chicken Thighs"].exists, "only the picked foods")
        capture("favourites-selected-only")
        app.buttons["favorites.selectedOnly"].tap()
        XCTAssertTrue(app.staticTexts["Chicken Thighs"].waitForExistence(timeout: 5), "all again")
        // A subgroup's "Select all" picks every chicken; then it offers "Clear".
        let chicken = app.buttons["favorites.selectAll.Chicken"]
        XCTAssertTrue(chicken.waitForExistence(timeout: 5))
        capture("favourites-grouped")
        chicken.tap()
        let cleared = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'Clear Chicken'"), object: chicken)
        XCTAssertEqual(XCTWaiter.wait(for: [cleared], timeout: 5), .completed, "every chicken food picked")
        // The bigger catalogue has 18 chicken foods (breast, thighs … halal and kosher ones).
        let count = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == '18 selected'"), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [count], timeout: 5), .completed, "eighteen selected")
        chicken.tap()
        let selectAgain = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'Select Chicken'"), object: chicken)
        XCTAssertEqual(XCTWaiter.wait(for: [selectAgain], timeout: 5), .completed)
    }

    /// With online AI offered, onboarding asks "Chat with Nourlo?" before reminders; "Not now" goes on.
    func testOnboardingOffersAnAIAccountStep() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "NO", "-hasCompletedOnboarding", "NO", "-aiSharingConsent_v1", "NO",
                               "-onlineAIOffered_v1", "YES"]
        launchForTesting(app)
        advance("onboarding.start", to: "onboarding.name.continue", in: app)
        advance("onboarding.name.continue", to: "onboarding.features.continue", in: app)
        // Workouts only, the shortest path to the account step.
        for id in ["tracking", "meals", "groceries"] {
            let row = app.buttons["onboarding.feature.\(id)"]
            if row.waitForExistence(timeout: 5) { row.tap() }
        }
        advance("onboarding.features.continue", to: "onboarding.height.continue", in: app)
        advance("onboarding.height.continue", to: "onboarding.weight.continue", in: app)
        advance("onboarding.weight.continue", to: "onboarding.activity.continue", in: app)
        advance("onboarding.activity.continue", to: "onboarding.goal.continue", in: app)
        tap("onboarding.goal.continue", in: app)
        XCTAssertTrue(app.staticTexts["Chat with Nourlo?"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["onboarding.account.skip"].exists)
        capture("onboarding-account-step")
        tap("onboarding.account.skip", in: app)
        XCTAssertTrue(app.buttons["onboarding.alerts.finish"].waitForExistence(timeout: 5))
    }

    func testSystemTabBarShowsIconsAndNames() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPad shows the tabs in a floating bar at the top, not a tab bar")
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO"]
        launchForTesting(app)
        let bar = app.tabBars.firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 15), "the native tab bar")
        for name in ["Home", "Meals", "Shop", "Train"] {
            XCTAssertTrue(bar.buttons[name].exists, "\(name) is named for VoiceOver")
        }
        // UX review N14: each tab's name shows under its icon (the system bar draws the
        // title; the accessibility tree has only the buttons, so the picture shows it).
        capture("tab-bar-names")
        // Quick actions is Nourlo at the top of the screen, not a tab or a button by the bar.
        XCTAssertEqual(bar.buttons.count, 4, "just Home, Meals, Shop and Train")
        let nourlo = control("navigation.quickActions", in: app)
        XCTAssertTrue(nourlo.waitForExistence(timeout: 5))
        XCTAssertLessThan(nourlo.frame.maxY, app.frame.height * 0.25, "at the top")
        XCTAssertGreaterThan(nourlo.frame.midX, app.frame.width * 0.5, "on the right")
        // Nourlo opens the quick actions without leaving the current tab.
        tap("navigation.quickActions", in: app)
        XCTAssertTrue(app.buttons["quickActions.pageHelp"].waitForExistence(timeout: 5))
        XCTAssertTrue(bar.buttons["Home"].isSelected)
        tap("quickActions.done", in: app)
        waitUntilGone(app.buttons["quickActions.done"])
        // Profile, which has no tab of its own, opens from the avatar on Home.
        tap("home.profile", in: app)
        XCTAssertTrue(app.navigationBars["Profile"].waitForExistence(timeout: 8))
        // Shop provides an unobstructed header independent of transient Home banners.
        tap("tab.shop", in: app)
        XCTAssertTrue(bar.buttons["Shop"].isSelected)
        XCTAssertFalse(app.staticTexts["Best value in Lithuania"].exists)
        XCTAssertFalse(app.staticTexts["Everyday low prices"].exists)
        capture("system-tab-bar")
    }

    func testOnboardingAndTabsInLandscape() throws {
        let app = XCUIApplication()
        onboard(app)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        // Some headless simulators ignore rotation for every app (Apple's Settings
        // included). Check the screen itself turned; if it didn't, there's nothing
        // to test here, which is reported as a skip rather than an app failure.
        let deadline = Date().addingTimeInterval(4)
        var screen = XCUIScreen.main.screenshot().image.size
        while screen.width <= screen.height && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
            screen = XCUIScreen.main.screenshot().image.size
        }
        if screen.width <= screen.height {
            throw XCTSkip("This simulator didn't rotate to landscape; check rotation on a device.")
        }
        tap("tab.home", in: app)
        XCTAssertGreaterThan(app.frame.width, app.frame.height)
        for name in ["home", "meals", "shop", "train"] {
            tap("tab." + name, in: app)
            capture("landscape-" + name)
        }
    }

    func testOptionalAppleAccountDoesNotBlockLocalTabs() {
        let app = XCUIApplication()
        // The AI section shows only when online AI is offered; this checks its layout.
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO", "-onlineAIOffered_v1", "YES"]
        launchForTesting(app)
        openProfile(in: app)
        tap("profile.category.ai", in: app)
        let signIn = app.buttons["profile.appleSignIn"]
        for _ in 0..<8 {
            if signIn.exists && signIn.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(signIn.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(signIn.frame.height, 44)
        tap("tab.home", in: app)
        XCTAssertTrue(control("tab.home", in: app).isSelected)
    }

    func testQuickActionsMenuOpensCartAndChecklist() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO"]
        launchForTesting(app)
        // The cart and the checklist are one Shopping list now (UX review N08): one pill opens it.
        XCTAssertFalse(app.buttons["quickActions.cart"].exists)
        chooseQuickAction("groceries", in: app)
        XCTAssertTrue(app.buttons["groceries.done"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Shopping list"].exists)
        capture("quick-actions-shopping-list")
        tap("groceries.done", in: app)
        XCTAssertTrue(control("tab.home", in: app).waitForExistence(timeout: 5))
    }

    func testQuickLoggerCustomServingDismissesAfterAdding() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO"]
        launchForTesting(app)
        chooseQuickAction("logFood", in: app)
        let foodSearch = app.textFields["logFood.search"]
        XCTAssertTrue(foodSearch.waitForExistence(timeout: 5))
        foodSearch.tap(); foodSearch.typeText("bananas raw")
        let apple = app.buttons["logFood.food.usda:173944"]
        XCTAssertTrue(apple.waitForExistence(timeout: 5))
        apple.tap()
        XCTAssertTrue(app.staticTexts["USDA SR Legacy · April 2018"].waitForExistence(timeout: 5))
        capture("nutrition-source-detail")
        tap("logFood.addServing", in: app)
        // The Add button plays a short "Added" success moment before the sheet closes.
        XCTAssertTrue(app.buttons["logFood.addServing"].waitForNonExistence(timeout: 15))
        XCTAssertTrue(control("navigation.quickActions", in: app).exists)
    }

    func testRestaurantMenuDishCanBeSavedAndLoggedPerServing() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO"]
        launchForTesting(app)
        chooseQuickAction("logFood", in: app)
        // A tap while the sheet is still sliding in can miss; retry until the dish editor shows.
        let menuMode = app.segmentedControls["customFood.mode"].buttons["Restaurant menu"]
        for _ in 0..<3 where !menuMode.exists {
            tap("logFood.createDishToolbar", in: app)
            if menuMode.waitForExistence(timeout: 8) { break }
        }
        XCTAssertTrue(menuMode.waitForExistence(timeout: 10))
        for _ in 0..<4 {
            menuMode.tap()
            if app.textFields["customFood.restaurant"].waitForExistence(timeout: 3) { break }
        }
        XCTAssertTrue(app.textFields["customFood.restaurant"].exists, "Restaurant menu mode")
        for (id, value) in [("name", "QA Menu Plate"), ("restaurant", "QA Restaurant"), ("energy", "650"), ("protein", "35"), ("carbs", "80"), ("fat", "21")] {
            let field = app.textFields["customFood." + id]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            // A tap during the previous field's keyboard dismissal can miss; retry until focused.
            let focused = NSPredicate(format: "hasKeyboardFocus == true")
            for _ in 0..<3 {
                field.tap()
                if XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: focused, object: field)], timeout: 2) == .completed { break }
            }
            field.typeText(value)
            let done = app.buttons["customFood.keyboardDone"]
            XCTAssertTrue(done.waitForExistence(timeout: 5))
            done.tap()
        }
        tap("customFood.save", in: app)
        XCTAssertTrue(app.staticTexts["Menu nutrition · entered by you"].waitForExistence(timeout: 5))
        // The kcal figure is a button now (tap it to type your own value); match it whatever it is.
        XCTAssertTrue((app.buttons["logFood.kcal"].value as? String ?? "").hasPrefix("650 kcal"), "kcal")
        capture("restaurant-menu-serving")
        tap("logFood.addServing", in: app)
        XCTAssertTrue(control("navigation.quickActions", in: app).waitForExistence(timeout: 5))
    }

    /// A spoken phrase (handed in as text, so no microphone) becomes a review
    /// card, and confirming it logs the food.
    func testVoiceCommandLogsFoodAfterConfirming() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO",
                               "-voiceLanguage_v1", "en", "-NourloVoiceTestPhrase", "log two eggs for breakfast"]
        launchForTesting(app)
        // The microphone between My Stock and History opens the same sheet as "+" › Speak a command.
        tap("home.voice", in: app)
        XCTAssertTrue(app.buttons["voice.confirm"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["voice.slot"].exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "voice.missing").firstMatch.exists)
        capture("voice-review")
        tap("voice.confirm", in: app)
        let result = app.staticTexts["voice.result"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertTrue(result.label.hasPrefix("Logged"), result.label)
        XCTAssertTrue(result.label.contains("breakfast"), result.label)
        XCTAssertTrue(app.buttons["voice.undo"].exists)
        capture("voice-done")
    }

    /// TestFlight: "Pridėk sausus pusryčius su pienu prie pusryčių" (add cereal with milk
    /// to breakfast) showed "Couldn't find". It is two foods for breakfast.
    func testVoiceCommandInLithuanianFindsCerealAndMilk() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO",
                               "-voiceLanguage_v1", "lt", "-NourloVoiceTestPhrase", "Pridėk sausus pusryčius su pienu prie pusryčių"]
        launchForTesting(app)
        tap("home.voice", in: app)
        XCTAssertTrue(app.buttons["voice.confirm"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "voice.missing").firstMatch.exists, "nothing is missing")
        capture("voice-review-lithuanian")
    }

    /// Profile › Language (with the voice settings) offers all nine languages, each in its own name.
    func testVoiceSettingsOffersEveryLanguage() {
        let app = XCUIApplication()
        // Starts in English; choosing a language here switches the whole app to it.
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO"]
        launchForTesting(app)
        openProfile(in: app)
        // Language and Voice are one Profile page; the picker is at its top.
        tap("profile.category.language", in: app)
        XCTAssertTrue(app.navigationBars["Language"].waitForExistence(timeout: 5))
        let picker = app.buttons["voice.language"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.tap()
        for name in ["English", "Deutsch", "Español", "Français", "Русский", "Lietuvių", "العربية", "中文", "日本語"] {
            XCTAssertTrue(app.buttons[name].firstMatch.waitForExistence(timeout: 3), "\(name) is offered")
        }
        capture("voice-languages")
        app.buttons["日本語"].firstMatch.tap()
        // The app is redrawn in Japanese, from Home.
        XCTAssertTrue(app.buttons["home.profile"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["今日"].waitForExistence(timeout: 5) || app.otherElements["今日"].exists
                      || app.descendants(matching: .any)["今日"].exists, "Home is in Japanese")
        capture("home-japanese")
        // Back to English for the tests that follow.
        tap("home.profile", in: app)
        tap("profile.category.language", in: app)
        app.buttons["voice.language"].firstMatch.tap()
        app.buttons["English"].firstMatch.tap()
        XCTAssertTrue(app.buttons["home.profile"].waitForExistence(timeout: 10))
    }

    func testStockSearchAddConsumeAndHistory() {
        let app = XCUIApplication()
        // Starts from an empty kitchen: food other tests leave in stock would stay on the shelf.
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO", "-bowlGuideVisible_v2", "NO",
                               "-NourloEmptyKitchen"]
        launchForTesting(app)
        // My Stock is in Meals' header (Home keeps one grocery line, UX review N21).
        app.tabBars.buttons["Meals"].tap()
        let stock = app.navigationBars.buttons["At home"]
        XCTAssertTrue(stock.waitForExistence(timeout: 8))
        stock.tap()
        tap("stock.add", in: app)
        let search = app.textFields["logFood.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Bananas, raw")
        tap("logFood.food.usda:173944", in: app)
        tap("logFood.addServing", in: app)
        let item = app.buttons["stock.item.usda:173944"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        item.tap()
        tap("stock.consume", in: app)
        XCTAssertTrue(app.staticTexts["Nothing At home yet"].waitForExistence(timeout: 5))
        capture("Stock consumed")
    }

    func testRecipeBuilderUsesSourceIngredientsAndCookedYield() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO"]
        launchForTesting(app)
        chooseQuickAction("logFood", in: app)
        tap("logFood.createDishToolbar", in: app)
        let name = app.textFields["customFood.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap(); name.typeText("QA Recipe")
        tap("customFood.addIngredient", in: app)
        let search = app.textFields["customFood.ingredientSearch"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap(); search.typeText("bananas raw")
        tap("customFood.ingredient.usda:173944", in: app)
        let yield = app.textFields["customFood.yield"]
        XCTAssertTrue(yield.waitForExistence(timeout: 5))
        // The ingredient picker is still sliding away for a moment; wait until the field can be tapped.
        let reachable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: yield)
        XCTAssertEqual(XCTWaiter.wait(for: [reachable], timeout: 8), .completed, "customFood.yield")
        yield.tap(); yield.typeText("200")
        tap("customFood.save", in: app)
        XCTAssertTrue(app.staticTexts["Your recipe · calculated estimate"].waitForExistence(timeout: 5))
        // The kcal figure is a button now (tap it to type your own value); match it whatever it is.
        XCTAssertTrue((app.buttons["logFood.kcal"].value as? String ?? "").hasPrefix("45 kcal"), "kcal")
        capture("recipe-source-and-yield")
        tap("logFood.addServing", in: app)
        XCTAssertTrue(control("navigation.quickActions", in: app).waitForExistence(timeout: 5))
    }

    func testStoreUsesNativeSwipeBackAndLargeQuantityTargets() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES", "-aiSharingConsent_v1", "NO"]
        launchForTesting(app)
        tap("tab.shop", in: app)
        tap("shop.catalog", in: app)
        let add = app.buttons["Add to list"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(add.frame.width, 44 - 0.001)
        XCTAssertGreaterThanOrEqual(add.frame.height, 44 - 0.001)
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        edge.press(forDuration: 0.05, thenDragTo: end)
        XCTAssertTrue(app.navigationBars["Shop"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["shop.catalog"].exists)
        capture("native-back-shop")
    }

    func testPrivacyAndSupportAreReachable() {
        let app = XCUIApplication()
        onboard(app)
        openProfile(in: app)
        tap("profile.category.help", in: app)
        tap("profile.privacy", in: app)
        XCTAssertTrue(app.staticTexts["Nourlo — Privacy Policy"].waitForExistence(timeout: 5))
        capture("privacy-policy")
        app.navigationBars.buttons.firstMatch.tap()
        tap("profile.support", in: app)
        XCTAssertTrue(app.staticTexts["Nourlo — Support"].waitForExistence(timeout: 5))
        capture("help-support")
    }

    func testOnboardingAndTabsAtLargestText() {
        let app = XCUIApplication()
        onboard(app, largeText: true)
        for name in ["home", "meals", "shop", "train"] {
            tap("tab." + name, in: app)
            capture("largest-text-" + name)
        }
    }
}

extension XCUIApplication {
    /// A tab by its name: in the bottom tab bar on iPhone, in the floating bar at the top on iPad
    /// (iPadOS 18 and later put the tabs there, outside any tab bar element).
    /// Waits (up to 20 s) for the tab to appear, so a tap right after launch doesn't miss
    /// the bar while the launch screen is still up.
    func tab(_ name: String) -> XCUIElement {
        let element: XCUIElement
        if UIDevice.current.userInterfaceIdiom == .pad {
            element = buttons.matching(NSPredicate(format: "label == %@", name)).firstMatch
        } else {
            element = tabBars.buttons[name].firstMatch
        }
        _ = element.waitForExistence(timeout: 20)
        return element
    }
}
