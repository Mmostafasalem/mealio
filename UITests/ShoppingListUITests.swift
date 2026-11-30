import XCTest

/// The one Shopping list (UX review N08, N10, N11, N12, N13): a cart and a checklist saved by an
/// older build are merged, Shop opens on "To buy" / "At home", "2 ×" opens a neutral − / +,
/// ticking food bought offers to put it At home (Undo reverses both), Clear list is in the menu
/// and clears at once with Undo, and the catalogue has one "View list" control.
/// Pictures go to `NOURLO_SHOTS_DIR` (`NOURLO_SHOTS_STYLE` = light or dark).
@MainActor
final class ShoppingListUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    private var style: String { ProcessInfo.processInfo.environment["NOURLO_SHOTS_STYLE"] ?? "light" }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-NourloUITesting", "YES", "-hasSeenWelcome", "YES", "-hasCompletedOnboarding", "YES",
                               "-enabledFeatures_v1", "tracking,meals,groceries,workouts", "-aiSharingConsent_v1", "NO",
                               "-weeklyBudget", "40", "-NourloEmptyKitchen", "-NourloSeedLegacyList", "YES",
                               "-askPutAtHome_v1", "YES",
                               "-NourloSeedStock", "Milk, reduced fat (2%)=1000|Egg, whole, raw, fresh=6",
                               "-AppleInterfaceStyle", style == "dark" ? "Dark" : "Light"]
        app.launch()
        return app
    }

    private func pause(_ s: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }

    private func shot(_ name: String) {
        pause(0.8)
        let dir = ProcessInfo.processInfo.environment["NOURLO_SHOTS_DIR"] ?? NSTemporaryDirectory()
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(style)-\(name).png"))
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }

    private func el(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func scrollTo(_ element: XCUIElement, _ app: XCUIApplication) {
        for _ in 0..<6 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
    }

    private func openShop(_ app: XCUIApplication) {
        let shop = app.tabBars.buttons["Shop"].firstMatch
        XCTAssertTrue(shop.waitForExistence(timeout: 60))
        shop.tap()
        XCTAssertTrue(el("shop.toBuy", app).waitForExistence(timeout: 20))
        pause(1.5)
    }

    func testMergedListToBuyAndAtHome() {
        let app = launch()
        openShop(app)
        // The merge: cart lines and checklist rows in one list, no duplicates, bought kept.
        XCTAssertTrue(el("shoppingList.row.chicken-breast", app).exists)
        XCTAssertTrue(el("shoppingList.aisle.bought", app).exists, "Banana was ticked in the old checklist")
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "shoppingList.row.milk-25").count, 1)
        shot("tobuy-1")
        app.swipeUp(velocity: .slow)
        shot("tobuy-2")
        app.swipeUp(velocity: .slow)
        shot("tobuy-3")

        // "2 ×" opens the neutral − / + (N11).
        app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast)
        let amount = el("shoppingList.quantity.chicken-breast", app)
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        let plus = app.buttons["shoppingList.step.plus"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 3))
        XCTAssertGreaterThanOrEqual(plus.frame.height, 44 - 0.001)
        plus.tap()
        XCTAssertEqual(amount.value as? String, "3")
        shot("quantity-open")
        amount.tap()

        // At home.
        app.buttons["At home"].firstMatch.tap()
        XCTAssertTrue(el("stock.add", app).waitForExistence(timeout: 5))
        XCTAssertTrue(el("stock.cook", app).exists, "Cook with what I have is reachable from At home")
        shot("athome")
        app.buttons["To buy"].firstMatch.tap()
        XCTAssertTrue(el("shop.toBuy", app).waitForExistence(timeout: 5))
    }

    func testBoughtGoesAtHomeWithUndo() {
        let app = launch()
        openShop(app)
        let milk = el("shoppingList.bought.milk-25", app)
        XCTAssertTrue(milk.waitForExistence(timeout: 5))
        milk.tap()
        let put = app.buttons["shoppingList.putAtHome"].firstMatch
        XCTAssertTrue(put.waitForExistence(timeout: 5))
        shot("bought-offer")
        put.tap()
        let undo = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Undo")).firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        shot("bought-athome-undo")
        // At home has it now.
        app.buttons["At home"].firstMatch.tap()
        XCTAssertTrue(el("stock.add", app).waitForExistence(timeout: 5))
        shot("bought-athome-list")
        app.buttons["To buy"].firstMatch.tap()
        XCTAssertTrue(el("shop.toBuy", app).waitForExistence(timeout: 5))
    }

    func testClearListWithUndo() {
        let app = launch()
        openShop(app)
        let menu = app.buttons["shoppingList.menu"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        let clear = app.buttons["Clear list"].firstMatch
        XCTAssertTrue(clear.waitForExistence(timeout: 5))
        shot("menu")
        pause(1)
        clear.tap()
        pause(0.5)
        XCTAssertTrue(el("shoppingList.empty", app).waitForExistence(timeout: 5), "Cleared at once, no confirmation")
        let undo = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Undo")).firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        shot("clear-undo")
        undo.tap()
        XCTAssertTrue(el("shoppingList.row.chicken-breast", app).waitForExistence(timeout: 5), "Undo brings every item back")
        XCTAssertTrue(el("shoppingList.aisle.bought", app).exists, "…with its bought state")
    }

    func testCatalogueHasOneViewListControl() {
        let app = launch()
        openShop(app)
        let add = app.buttons["shop.catalog"].firstMatch
        scrollTo(add, app)
        add.tap()
        XCTAssertTrue(el("shop.priceFilter", app).waitForExistence(timeout: 10))
        pause(1.5)
        let view = el("shop.viewCart", app)
        XCTAssertTrue(view.waitForExistence(timeout: 5))
        XCTAssertTrue(view.label.contains("View list"), view.label)
        shot("catalogue")
        view.tap()
        XCTAssertTrue(el("shop.toBuy", app).waitForExistence(timeout: 5), "View list goes back to the list")
    }
}
