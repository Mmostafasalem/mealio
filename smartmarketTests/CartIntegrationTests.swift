import XCTest
@testable import smartmarket

@MainActor
final class CartIntegrationTests: XCTestCase {
    func testPriceCorrectionReplacesTheCatalogueEstimate() throws {
        let domain = Bundle.main.bundleIdentifier ?? "com.mostafa.mealio"
        let saved = UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
        defer {
            UserDefaults.standard.setPersistentDomain(saved, forName: domain)
            ShoppingCartService.shared.reloadFromStorage()
        }
        let cart = ShoppingCartService.shared
        cart.resetAll()
        let item = try XCTUnwrap(CatalogItem.all.first)
        let catalogue = ShopStore.catalog
        cart.add(item, store: catalogue)
        XCTAssertTrue(cart.isEstimated(item.id, store: catalogue.name))
        XCTAssertEqual(cart.cartItems.first?.price, item.estimatedPrice(for: catalogue))
        cart.setRealPrice(9.25, for: item.id, store: catalogue.name)
        cart.reloadFromStorage()
        XCTAssertEqual(cart.cartItems.first?.price, 9.25)
        XCTAssertEqual(cart.effectivePrice(for: item, store: catalogue), 9.25)
        XCTAssertFalse(cart.isEstimated(item.id, store: catalogue.name))
    }

    /// A cart saved while the app still listed retailers folds into one catalogue line.
    func testRetailerCartMigratesToSingleCatalogue() throws {
        let domain = Bundle.main.bundleIdentifier ?? "com.mostafa.mealio"
        let saved = UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
        defer {
            UserDefaults.standard.setPersistentDomain(saved, forName: domain)
            ShoppingCartService.shared.reloadFromStorage()
        }
        let cart = ShoppingCartService.shared
        cart.resetAll()
        let item = try XCTUnwrap(CatalogItem.all.first)
        let legacy = [
            CartItem(id: UUID(), catalogId: item.id, name: item.name, store: "Rimi", price: 5.0,
                     category: item.category.rawValue, quantity: 2),
            CartItem(id: UUID(), catalogId: item.id, name: item.name, store: "Lidl", price: 4.0,
                     category: item.category.rawValue, quantity: 1),
        ]
        UserDefaults.standard.set(try JSONEncoder().encode(legacy), forKey: "shoppingCart_v1")
        UserDefaults.standard.set(try JSONEncoder().encode(["cart_\(item.id)_Lidl": 3.75]), forKey: "priceOverrides_v1")
        cart.reloadFromStorage()
        XCTAssertEqual(cart.cartItems.count, 1)
        XCTAssertEqual(cart.cartItems.first?.store, ShopStore.catalog.name)
        XCTAssertEqual(cart.cartItems.first?.quantity, 3)
        XCTAssertEqual(cart.cartItems.first?.price, 3.75)
        XCTAssertFalse(cart.isEstimated(item.id, store: ShopStore.catalog.name))
        XCTAssertFalse(GroceryStorage.load().contains { $0.storeName == "Rimi" || $0.storeName == "Lidl" })
    }

    func testInvalidCorrectionsDoNotChangePricesOrPersistence() throws {
        let domain = Bundle.main.bundleIdentifier ?? "com.mostafa.mealio"
        let saved = UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
        defer {
            UserDefaults.standard.setPersistentDomain(saved, forName: domain)
            ShoppingCartService.shared.reloadFromStorage()
        }
        let cart = ShoppingCartService.shared
        cart.resetAll()
        let item = try XCTUnwrap(CatalogItem.all.first)
        let store = try XCTUnwrap(ShopStore.all.first)
        cart.add(item, store: store)
        for invalid in [0, -1, Double.nan, Double.infinity, -Double.infinity] {
            cart.setRealPrice(invalid, for: item.id, store: store.name)
            XCTAssertTrue(cart.isEstimated(item.id, store: store.name))
            XCTAssertEqual(cart.cartItems.first?.price, item.estimatedPrice(for: store))
        }
        cart.setRealPrice(9.25, for: item.id, store: store.name)
        let stored = UserDefaults.standard.data(forKey: "priceOverrides_v1")
        for invalid in [0, -1, Double.nan, Double.infinity, -Double.infinity] {
            cart.setRealPrice(invalid, for: item.id, store: store.name)
            XCTAssertEqual(cart.cartItems.first?.price, 9.25)
            XCTAssertFalse(cart.isEstimated(item.id, store: store.name))
            XCTAssertEqual(UserDefaults.standard.data(forKey: "priceOverrides_v1"), stored)
        }
        // Invalid scoped values imported from storage must not verify a store either.
        UserDefaults.standard.set(try JSONEncoder().encode(["cart_\(item.id)_\(store.name)": -1.0]), forKey: "priceOverrides_v1")
        cart.reloadFromStorage()
        XCTAssertTrue(cart.isEstimated(item.id, store: store.name))
        XCTAssertEqual(cart.effectivePrice(for: item, store: store), item.estimatedPrice(for: store))
    }

    private func withCleanList(_ body: (ShoppingCartService) throws -> Void) rethrows {
        let domain = Bundle.main.bundleIdentifier ?? "com.mostafa.mealio"
        let saved = UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
        defer {
            UserDefaults.standard.setPersistentDomain(saved, forName: domain)
            ShoppingCartService.shared.reloadFromStorage()
        }
        let cart = ShoppingCartService.shared
        cart.resetAll()
        try body(cart)
    }

    func testClearBoughtRemovesTheLineAndItDoesNotReturnOnNextEdit() throws {
        try withCleanList { cart in
            let item = try XCTUnwrap(CatalogItem.all.first)
            cart.add(item, store: .catalog)
            let model = ShoppingListModel(cart: cart)
            model.toggleBought(try XCTUnwrap(cart.cartItems.first), asksToPutAtHome: false)
            model.clearBought()
            XCTAssertTrue(cart.cartItems.isEmpty)
            XCTAssertTrue(GroceryStorage.load().isEmpty)
            let another = try XCTUnwrap(CatalogItem.all.dropFirst().first)
            cart.add(another, store: .catalog)
            XCTAssertFalse(GroceryStorage.load().contains { $0.foodId == item.id })
        }
    }

    func testRemovingALineCanBeUndoneWithQuantityAndBoughtState() throws {
        try withCleanList { cart in
            let item = try XCTUnwrap(CatalogItem.all.first)
            cart.add(item, store: .catalog); cart.add(item, store: .catalog)
            let model = ShoppingListModel(cart: cart)
            model.toggleBought(try XCTUnwrap(cart.cartItems.first), asksToPutAtHome: false)
            model.remove(try XCTUnwrap(cart.cartItems.first))
            XCTAssertTrue(cart.cartItems.isEmpty)
            model.undo()
            XCTAssertEqual(cart.quantity(of: item.id, store: ShopStore.catalog.name), 2)
            XCTAssertTrue(try XCTUnwrap(cart.cartItems.first).isBought)
            XCTAssertTrue(try XCTUnwrap(GroceryStorage.load().first).isBought)
        }
    }

    func testUndoKeepsNewEditsAndUsesCorrectedPrice() throws {
        try withCleanList { cart in
            let item = try XCTUnwrap(CatalogItem.all.first)
            cart.add(item, store: .catalog); cart.add(item, store: .catalog)
            let model = ShoppingListModel(cart: cart)
            model.remove(try XCTUnwrap(cart.cartItems.first))
            cart.add(item, store: .catalog)
            cart.setRealPrice(9.25, for: item.id, store: ShopStore.catalog.name)
            model.undo()
            XCTAssertEqual(cart.cartItems.count, 1, "Undo never adds the same food twice")
            XCTAssertEqual(cart.quantity(of: item.id, store: ShopStore.catalog.name), 2, "The larger amount")
            XCTAssertEqual(cart.cartItems.first?.price, 9.25)
        }
    }

    /// UX review N13: Clear list goes at once, and Undo restores every item, amount and tick.
    func testClearListUndoRestoresEveryItemAmountAndTick() throws {
        try withCleanList { cart in
            let a = try XCTUnwrap(CatalogItem.all.first)
            let b = try XCTUnwrap(CatalogItem.all.dropFirst().first)
            cart.add(a, store: .catalog); cart.add(a, store: .catalog); cart.add(b, store: .catalog, reason: "Balanced week")
            cart.addCustom(name: "Birthday candles", amountText: "1 pack", price: 2.5, key: "manual")
            cart.setBought(try XCTUnwrap(cart.cartItems.first { $0.catalogId == b.id }).id, true)
            let before = cart.cartItems
            let model = ShoppingListModel(cart: cart)
            model.clearList()
            XCTAssertTrue(cart.cartItems.isEmpty)
            XCTAssertEqual(model.undoMessage, "Shopping list cleared")
            model.undo()
            XCTAssertEqual(cart.cartItems, before)
            XCTAssertNil(model.undoMessage)
        }
    }

    /// Bought → At home: the food goes in the kitchen with its amount; Undo takes it out and un-ticks.
    func testBoughtFoodGoesAtHomeAndUndoReversesBoth() throws {
        try withCleanList { cart in
            let stock = StockStore.shared
            let before = stock.items
            defer { stock.reload() }
            let milk = try XCTUnwrap(CatalogItem.byID["milk-25"])
            cart.add(milk, store: .catalog); cart.add(milk, store: .catalog)
            XCTAssertEqual(stock.items.count, before.count, "Adding to the list doesn't fill the kitchen")
            let line = try XCTUnwrap(cart.cartItems.first)
            let model = ShoppingListModel(cart: cart)
            model.toggleBought(line, asksToPutAtHome: true)
            let offer = try XCTUnwrap(model.offer)
            XCTAssertFalse(offer.amount.isEmpty)
            model.putOfferAtHome()
            XCTAssertEqual(stock.items.count, before.count + 1)
            XCTAssertEqual(stock.items.last?.amount, 2000)
            XCTAssertNil(cart.atHomeAmount(for: try XCTUnwrap(cart.cartItems.first)), "Already At home: not offered again")
            model.undo()
            XCTAssertEqual(stock.items.count, before.count)
            XCTAssertFalse(try XCTUnwrap(cart.cartItems.first).isBought)
        }
    }

    /// UX review N10: food added for a reason is combined, and adding it again changes nothing.
    func testEnsureCombinesAndRunningAgainDoesNotDuplicate() throws {
        try withCleanList { cart in
            let item = try XCTUnwrap(CatalogItem.all.first)
            cart.add(item, store: .catalog)
            XCTAssertEqual(cart.ensure(item, quantity: 2, reason: "For Tuesday's dinner"), 1)
            XCTAssertEqual(cart.ensure(item, quantity: 2, reason: "For Tuesday's dinner"), 0)
            XCTAssertEqual(cart.cartItems.count, 1)
            XCTAssertEqual(cart.cartItems.first?.quantity, 2)
            XCTAssertEqual(cart.cartItems.first?.reason, "For Tuesday's dinner")
            XCTAssertNotNil(cart.addCustom(name: "Rice, white", amountText: "150 g", reason: "For Rice bowl", key: "planned_op_rice"))
            XCTAssertNil(cart.addCustom(name: "Rice, white", amountText: "200 g", reason: "For Rice bowl", key: "planned_op_rice"))
            XCTAssertEqual(cart.cartItems.count, 2)
            XCTAssertEqual(cart.cartItems.last?.amountText, "200 g")
        }
    }

    func testQuickActionsSearchIsLocalAndFindsDestinations() {
        XCTAssertEqual(MealioQuickAction.matching(" CART "), [.cart])
        XCTAssertEqual(MealioQuickAction.matching("groceries"), [.shop, .groceries])
        XCTAssertEqual(MealioQuickAction.matching("shopping list"), [.cart, .groceries])
        XCTAssertEqual(MealioQuickAction.matching("nothing-matches"), [])
        XCTAssertEqual(MealioQuickAction.matching("").count, 8)
    }

    func testQuickLoggerStartsWithSavedMealPlanWithoutNetwork() {
        let previous = AppState.shared.weeklyMealPlan
        defer { AppState.shared.weeklyMealPlan = previous }
        AppState.shared.weeklyMealPlan = FallbackData.mealPlan(targetKcal: 2000, pantry: [])
        let logger = HomeViewModel()
        XCTAssertFalse(logger.plannedEntries(for: .breakfast).isEmpty)
    }

    func testFoodLogClearAllRemovesBothEntriesAndRecentIDs() {
        let domain = Bundle.main.bundleIdentifier ?? "com.mostafa.mealio"
        let saved = UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
        defer {
            UserDefaults.standard.setPersistentDomain(saved, forName: domain)
            FoodLogStore.shared.reload()
        }
        let log = FoodLogStore.shared
        log.add(FoodLogEntry(foodId: "apple", name: "Apple", slot: .snack, servingG: 100,
                            calories: 52, proteinG: 0.3, carbsG: 14, fatG: 0.2))
        XCTAssertFalse(log.recentFoodIDs.isEmpty)
        log.clearAll()
        XCTAssertTrue(log.entries.isEmpty)
        XCTAssertTrue(log.recentFoodIDs.isEmpty)
        XCTAssertNil(UserDefaults.standard.object(forKey: "foodLogEntries"))
        XCTAssertNil(UserDefaults.standard.object(forKey: "recentFoodIDs"))
    }
}
