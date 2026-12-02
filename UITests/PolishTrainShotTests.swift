import XCTest

/// Every Train screen and state, saved to `NOURLO_SHOTS_DIR` for the polish review.
/// `NOURLO_SHOTS_STYLE` = light, dark or large; `NOURLO_SHOTS_LANG` = an app language (de, ar …).
/// Pictures are named `<style>[-<lang>]-<screen>.png`. The walk is forgiving: a screen it
/// can't reach is skipped (and reported), so one miss doesn't lose the rest.
@MainActor
final class PolishTrainShotTests: XCTestCase {
    private var env: [String: String] { ProcessInfo.processInfo.environment }
    private var style: String { env["NOURLO_SHOTS_STYLE"] ?? "light" }
    private var language: String? { env["NOURLO_SHOTS_LANG"].flatMap { $0.isEmpty ? nil : $0 } }
    private var prefix: String { style + (language.map { "-" + $0 } ?? "") }

    override func setUpWithError() throws {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        var args = ["-NourloUITesting", "YES", "-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES",
                    "-enabledFeatures_v1", "tracking,meals,groceries,workouts", "-aiSharingConsent_v1", "NO",
                    "-workoutModeDraft_v1", "", "-completedWorkouts_v1", "", "-currentProgram_v1", "",
                    "-trainingLog_v1", "", "-savedWorkouts_v1", "", "-trainExercisesByMuscle_v1", "YES"]
        switch style {
        case "dark": args += ["-AppleInterfaceStyle", "Dark", "-appearanceOverride_v1", "dark"]
        case "large": args += ["-AppleInterfaceStyle", "Light", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        default: args += ["-AppleInterfaceStyle", "Light"]
        }
        if let language { args += ["-voiceLanguage_v1", language] }
        app.launchArguments = args
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 60))
        return app
    }

    private func pause(_ s: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }

    private func shot(_ name: String) {
        pause(0.8)
        let image = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: image); a.name = prefix + "-" + name; a.lifetime = .keepAlways; add(a)
        if let dir = env["NOURLO_SHOTS_DIR"] {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? image.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(prefix + "-" + name + ".png"))
        }
    }

    private func el(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// Scrolls until the element is tappable clear of the tab bar, then taps it.
    @discardableResult
    private func tap(_ e: XCUIElement, _ app: XCUIApplication, scroll: Bool = true) -> Bool {
        _ = e.waitForExistence(timeout: 6)
        let bottom = app.frame.maxY * 0.86
        func ready() -> Bool { e.exists && e.isHittable && e.frame.midY < bottom && e.frame.midY > 90 }
        if scroll {
            for _ in 0..<14 where !ready() { app.swipeUp(velocity: .slow) }
            for _ in 0..<16 where !ready() { app.swipeDown(velocity: .slow) }
        }
        guard e.exists, e.isHittable else { XCTFail("Could not reach \(e)"); return false }
        e.tap()
        return true
    }

    private func toTop(_ app: XCUIApplication) { for _ in 0..<8 { app.swipeDown(velocity: .fast) } }

    private func back(_ app: XCUIApplication) {
        let b = app.navigationBars.buttons["BackButton"].firstMatch
        if b.exists && b.isHittable { b.tap() } else if app.navigationBars.buttons.firstMatch.exists { app.navigationBars.buttons.firstMatch.tap() }
        pause(1)
    }

    private func trainTab(_ app: XCUIApplication) {
        app.tabBars.buttons.element(boundBy: 3).tap()
        pause(2)
    }

    func testTrainWalk() {
        let app = launch()
        trainTab(app)
        shot("01-train-top")
        for page in 2...7 { app.swipeUp(velocity: .slow); shot(String(format: "%02d-train-scroll", page)) }
        toTop(app)

        // Programmes
        if tap(el("program.ppl-3", app), app) {
            pause(1.5); shot("10-programme-detail")
            app.swipeUp(velocity: .slow); shot("11-programme-detail-days")
            if tap(el("program.start", app), app, scroll: false) {
                pause(1.5); shot("12-programme-following")
                app.swipeUp(velocity: .slow); shot("13-programme-following-end")
            }
            back(app)
        }
        toTop(app)
        shot("14-train-with-programme")
        if tap(el("train.programmes.all", app), app) { pause(1.5); shot("15-programmes-all"); back(app) }

        // Exercise browser
        toTop(app)
        if tap(el("stackPanel.row.muscle.chest", app), app) {
            pause(1.5); shot("20-browser-chest")
            if tap(el("stackPanel.row.chest.bench-press", app), app) {
                pause(1.5); shot("21-browser-exercise")
            }
        }
        // How to
        let howTo = el("stackPanel.row.bench-press.howto", app)
        if howTo.waitForExistence(timeout: 3), tap(howTo, app) {
            pause(2); shot("22-how-to-top")
            app.swipeUp(velocity: .slow); shot("23-how-to-steps")
            app.swipeUp(velocity: .slow); shot("24-how-to-end")
            if el("exerciseGuide.done", app).exists { el("exerciseGuide.done", app).tap() }
            pause(1)
        }
        toTop(app)
        let search = el("stackPanel.row.search", app)
        if search.waitForExistence(timeout: 2) == false {
            // Back to the top page of the browser.
            for _ in 0..<3 { let b = el("stackPanel.back", app); if b.exists, b.isHittable { b.tap(); pause(0.6) } }
        }
        if tap(el("stackPanel.row.search", app), app) {
            pause(1.5); shot("25-library")
            let field = app.searchFields.firstMatch
            if field.waitForExistence(timeout: 3) {
                field.tap(); field.typeText("zzzz"); pause(1); shot("26-library-empty")
                app.buttons["Cancel"].firstMatch.tap()
            }
            back(app)
        }

        // Builder
        toTop(app)
        if tap(el("train.createWorkout", app), app) {
            pause(1.5); shot("30-builder-empty")
            if tap(el("builder.addExercise", app), app, scroll: false) {
                pause(1.5); shot("31-picker")
                let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'picker.exercise.'")).element(boundBy: 0)
                let row2 = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'picker.exercise.'")).element(boundBy: 1)
                if row.waitForExistence(timeout: 3) { row.tap(); if row2.exists { row2.tap() } }
                shot("32-picker-chosen")
                if tap(el("picker.newExercise", app), app, scroll: false) {
                    pause(1.5)
                    let name = el("newExercise.name", app)
                    if name.waitForExistence(timeout: 3) { name.tap(); name.typeText("Bench press") }
                    shot("33-new-exercise-clash")
                    app.buttons["Cancel"].firstMatch.tap(); pause(1)
                }
                if el("picker.add", app).exists { el("picker.add", app).tap(); pause(1.5) }
            }
            shot("34-builder-filled")
            let first = app.cells.element(boundBy: 2)
            if first.exists { first.tap(); pause(1.5); shot("35-builder-item-editor"); app.buttons["Done"].firstMatch.tap(); pause(1) }
            app.buttons["Cancel"].firstMatch.tap(); pause(1)
        }

        // Generated workout → workout mode → summary
        toTop(app)
        if tap(el("train.kind.gym", app), app) {}
        if tap(el("train.generate", app), app) {
            pause(2); shot("40-workout-detail")
            app.swipeUp(velocity: .slow); shot("41-workout-detail-scrolled")
            app.swipeUp(velocity: .slow); shot("42-workout-detail-end")
            toTop(app)
            if tap(el("workout.start", app), app, scroll: false) {
                let replace = app.buttons["Start this one instead"]
                if replace.waitForExistence(timeout: 2) { replace.tap() }
                let complete = el("workoutMode.completeSet", app)
                if complete.waitForExistence(timeout: 10) {
                    pause(1); shot("50-workout-mode")
                    let field = app.alerts.textFields.firstMatch
                    for _ in 0..<3 where !field.exists {
                        el("workoutMode.weight.1", app).tap()
                        if field.waitForExistence(timeout: 4) { break }
                    }
                    if field.exists { shot("51-edit-weight"); field.typeText("40"); app.alerts.buttons.element(boundBy: 1).tap() }
                    complete.tap()
                    if el("workoutMode.skipRest", app).waitForExistence(timeout: 5) { shot("52-rest") ; el("workoutMode.skipRest", app).tap() }
                    complete.tap(); pause(0.5)
                    if el("workoutMode.skipRest", app).waitForExistence(timeout: 5) { el("workoutMode.skipRest", app).tap() }
                    shot("53-workout-mode-two-done")
                    el("workoutMode.close", app).tap()
                    pause(1); shot("54-leave-dialog")
                    let save = app.buttons["Finish and save"]
                    if save.waitForExistence(timeout: 5) { save.tap() } else { app.sheets.buttons.element(boundBy: 0).tap() }
                    if el("workoutSummary.done", app).waitForExistence(timeout: 10) {
                        pause(2); shot("55-summary")
                        app.swipeUp(velocity: .slow); shot("56-summary-scrolled")
                        el("workoutSummary.done", app).tap(); pause(1.5)
                    }
                }
            }
            shot("57-workout-detail-done")
            back(app)
        }

        // Progress and history
        toTop(app)
        if tap(el("train.progress", app), app) {
            pause(1.5); shot("60-progress")
            app.swipeUp(velocity: .slow); shot("61-progress-scrolled")
            let ex = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'progress.exercise.'")).firstMatch
            if ex.waitForExistence(timeout: 3), tap(ex, app) { pause(1.5); shot("62-exercise-progress"); back(app) }
            let w = app.cells.matching(NSPredicate(format: "label CONTAINS[c] 'sets'")).firstMatch
            if w.waitForExistence(timeout: 2), tap(w, app) { pause(1.5); shot("63-logged-workout"); back(app) }
            back(app)
        }
        let history = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'History'")).firstMatch
        if history.waitForExistence(timeout: 2), tap(history, app) { pause(1.5); shot("64-history"); back(app) }
    }

    /// Progress with nothing logged.
    func testTrainEmptyProgress() {
        let app = launch()
        trainTab(app)
        if tap(el("train.progress", app), app) { pause(1.5); shot("65-progress-empty") }
    }
}
