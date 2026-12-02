import XCTest

/// Screenshots of every Shop screen and state, for the polish pass: the Shop page (top and
/// scrolled), the budget sheet, the catalogue (with the price filter, the cart toast and the
/// price editor), the cart, the checklist, and the empty cart, checklist and Shop.
/// Pictures go to `NOURLO_SHOTS_DIR`; `NOURLO_SHOTS_STYLE` = `light`, `dark`, `large`
/// (accessibility XL text), `de` or `ar` (names get that prefix).
@MainActor
final class PolishShopShotTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
    }

    private var style: String { ProcessInfo.processInfo.environment["NOURLO_SHOTS_STYLE"] ?? "light" }

    private var styleArguments: [String] {
        switch style {
        // The app's own appearance setting: the system style argument no longer reaches it.
        case "dark": return ["-appearanceOverride_v1", "dark"]
        case "large": return ["-appearanceOverride_v1", "light", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        case "de", "ar": return ["-appearanceOverride_v1", "light", "-voiceLanguage_v1", style]
        default: return ["-appearanceOverride_v1", "light"]
        }
    }

    private func launch(empty: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-NourloUITesting", "YES", "-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES",
                               "-enabledFeatures_v1", "tracking,meals,groceries,workouts", "-aiSharingConsent_v1", "NO",
                               "-weeklyBudget", "40"]
            + (empty ? ["-NourloEmptyKitchen"] : []) + styleArguments
        app.launch()
        return app
    }

    private func pause(_ seconds: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    private func shot(_ name: String, _ app: XCUIApplication) {
        pause(1)
        let dir = ProcessInfo.processInfo.environment["NOURLO_SHOTS_DIR"] ?? NSTemporaryDirectory()
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(style)-\(name).png"))
    }

    private func element(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func openShop(_ app: XCUIApplication) -> Bool {
        let shop = app.tabBars.buttons.element(boundBy: 2)
        guard shop.waitForExistence(timeout: 60) else { return false }
        shop.tap()
        return element("shop.editBudget", app).waitForExistence(timeout: 20)
    }

    private func back(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        pause(1)
    }

    private func openChecklist(_ app: XCUIApplication) -> Bool {
        let row = app.buttons["quickActions.groceries"].firstMatch
        let more = app.buttons["quickActions.more"].firstMatch
        app.buttons["navigation.quickActions"].firstMatch.tap()
        let deadline = Date().addingTimeInterval(6)
        while Date() < deadline {
            if row.exists && row.isHittable {
                pause(0.6)
                row.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5)).tap()
                break
            }
            if !row.exists, more.exists, more.isHittable { more.tap() }
            pause(0.3)
        }
        return app.buttons["groceries.done"].waitForExistence(timeout: 8)
    }

    func testShopFilled() {
        let app = launch(empty: false)
        guard openShop(app) else { return XCTFail("Shop did not open") }
        pause(2)
        shot("shop-1", app)
        app.swipeUp(velocity: .slow)
        shot("shop-2", app)
        app.swipeUp(velocity: .slow)
        shot("shop-3", app)
        app.swipeUp(velocity: .slow)
        shot("shop-4", app)
        app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast)

        let edit = element("shop.editBudget", app)
        if edit.waitForExistence(timeout: 5) {
            edit.tap()
            if element("shop.budgetInput", app).waitForExistence(timeout: 5) { shot("budget-sheet", app) }
            app.buttons["Cancel"].firstMatch.tap()
            pause(1)
        }

        let catalogue = element("shop.catalog", app)
        for _ in 0..<6 where !(catalogue.exists && catalogue.isHittable) { app.swipeUp() }
        if catalogue.exists {
            catalogue.tap()
            if element("shop.priceFilter", app).waitForExistence(timeout: 10) {
                pause(1.5)
                shot("catalogue-1", app)
                element("shop.priceFilter", app).tap()
                shot("catalogue-pricefilter", app)
                element("shop.priceFilter", app).tap()
                let add = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add'")).firstMatch
                if add.waitForExistence(timeout: 5) { add.tap(); pause(1) }
                shot("catalogue-toast", app)
                let price = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Edit price'")).firstMatch
                if price.exists {
                    price.tap()
                    if element("shop.priceInput", app).waitForExistence(timeout: 5) { shot("price-sheet", app) }
                    app.buttons["Cancel"].firstMatch.tap()
                    pause(1)
                }
                app.swipeUp(velocity: .slow)
                shot("catalogue-2", app)
                back(app)
            }
        }

        app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast)
        // At home: Shop's second half (the cart is the To buy half now).
        let atHome = app.buttons["At home"].firstMatch
        if atHome.waitForExistence(timeout: 5) {
            atHome.tap()
            pause(1.5)
            shot("athome-1", app)
            app.buttons["To buy"].firstMatch.tap()
        }

        if openChecklist(app) {
            shot("checklist-1", app)
            app.swipeUp(velocity: .slow)
            shot("checklist-2", app)
            app.buttons["groceries.done"].tap()
        }
    }

    /// The list's states: "2 ×" open, the Bought group, the put-At-home offer, the menu, an Undo
    /// toast, the currency page and a catalogue search.
    func testShopListStates() {
        let app = XCUIApplication()
        app.launchArguments = ["-NourloUITesting", "YES", "-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES",
                               "-enabledFeatures_v1", "tracking,meals,groceries,workouts", "-aiSharingConsent_v1", "NO",
                               "-weeklyBudget", "40", "-NourloEmptyKitchen", "-NourloSeedLegacyList", "YES",
                               "-askPutAtHome_v1", "YES"] + styleArguments
        app.launch()
        guard openShop(app) else { return XCTFail("Shop did not open") }
        pause(2)
        shot("list-1", app)
        let amount = element("shoppingList.quantity.chicken-breast", app)
        if amount.waitForExistence(timeout: 5) {
            amount.tap()
            shot("list-stepper", app)
            amount.tap()
        }
        let milk = element("shoppingList.bought.milk-25", app)
        if milk.waitForExistence(timeout: 5) {
            milk.tap()
            pause(0.5)
            shot("list-offer", app)
            let notNow = app.buttons["shoppingList.notNow"].firstMatch
            if notNow.waitForExistence(timeout: 3) { notNow.tap() }
        }
        app.swipeUp(velocity: .slow)
        shot("list-2", app)
        app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast)
        let menu = app.buttons["shoppingList.menu"].firstMatch
        if menu.waitForExistence(timeout: 5) {
            menu.tap()
            shot("list-menu", app)
            let clearBought = app.buttons["shoppingList.clearBought"].firstMatch
            if clearBought.waitForExistence(timeout: 3) {
                clearBought.tap()
                shot("list-undo", app)
            } else {
                app.tap()
            }
        }
        let currency = element("shop.currency", app)
        for _ in 0..<8 where !(currency.exists && currency.isHittable) { app.swipeUp(velocity: .slow) }
        shot("list-bottom", app)
        if currency.exists {
            currency.tap()
            pause(1)
            shot("currency", app)
            back(app)
        }
        let catalogue = element("shop.catalog", app)
        for _ in 0..<6 where !(catalogue.exists && catalogue.isHittable) { app.swipeDown(velocity: .slow) }
        if catalogue.exists {
            catalogue.tap()
            let search = app.searchFields.firstMatch
            if search.waitForExistence(timeout: 8) {
                search.tap()
                search.typeText("chick")
                pause(1)
                shot("catalogue-search", app)
                search.typeText("zzqq")
                pause(1)
                shot("catalogue-noresult", app)
            }
        }
    }

    /// The spring switch's off track (Profile › Reminders, off by default), to check it shows in dark mode.
    func testSwitchTrack() {
        let app = launch(empty: true)
        guard openShop(app) else { return XCTFail("Shop did not open") }
        app.buttons["navigation.quickActions"].firstMatch.tap()
        let profile = app.buttons["quickActions.profile"].firstMatch
        guard profile.waitForExistence(timeout: 6) else { return XCTFail("No Profile pill") }
        pause(0.6)
        profile.tap()
        let row = element("profile.reminders", app)
        guard row.waitForExistence(timeout: 10) else { return XCTFail("No Reminders row") }
        for _ in 0..<12 where !row.isHittable { app.swipeUp() }
        row.tap()
        pause(1.5)
        shot("switch-off", app)
    }

    func testShopEmpty() {
        let app = launch(empty: true)
        guard openShop(app) else { return XCTFail("Shop did not open") }
        pause(2)
        shot("empty-shop-1", app)
        app.swipeUp(velocity: .slow)
        shot("empty-shop-2", app)
        app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast)
        let atHome = app.buttons["At home"].firstMatch
        if atHome.waitForExistence(timeout: 5) {
            atHome.tap()
            pause(1.5)
            shot("empty-athome", app)
            app.buttons["To buy"].firstMatch.tap()
        }
        if openChecklist(app) { shot("empty-checklist", app) }
    }
}
