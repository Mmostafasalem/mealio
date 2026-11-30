import XCTest
@testable import smartmarket

@MainActor
final class StorageResilienceTests: XCTestCase {
    func testOneBadElementKeepsTheRestAndBacksUpRawData() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "StorageResilienceTests"))
        defer { defaults.removePersistentDomain(forName: "StorageResilienceTests") }
        let raw = Data(#"[{"id":"a","food_id":"x","food_name":"Apples","quantity":"1","estimated_price":1,"store_id":"s","store_name":"S","is_bought":false},{"id":"b"}]"#.utf8)
        defaults.set(raw, forKey: "list")
        let items = ResilientStorage.loadArray(GroceryItem.self, key: "list", defaults: defaults)
        XCTAssertEqual(items.map(\.id), ["a"])
        XCTAssertEqual(defaults.data(forKey: "list.corrupt"), raw)
    }

    func testUnreadableBlobIsBackedUp() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "StorageResilienceTests2"))
        defer { defaults.removePersistentDomain(forName: "StorageResilienceTests2") }
        let raw = Data("not json".utf8)
        defaults.set(raw, forKey: "log")
        XCTAssertTrue(ResilientStorage.loadArray(FoodLogEntry.self, key: "log", defaults: defaults).isEmpty)
        XCTAssertEqual(defaults.data(forKey: "log.corrupt"), raw)
    }

    func testPlannedGroceryRowsStayLocalThroughSync() throws {
        let domain = Bundle.main.bundleIdentifier ?? "com.mostafa.mealio"
        let saved = UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
        defer {
            UserDefaults.standard.setPersistentDomain(saved, forName: domain)
            ShoppingCartService.shared.reloadFromStorage()
        }
        let cart = ShoppingCartService.shared
        cart.resetAll()
        cart.addCustom(name: "Apples", price: 1, reason: "Balanced week", key: "manual_1")
        cart.addCustom(name: "Rice", amountText: "100 g", reason: "For Rice bowl", key: "planned_op_rice")
        let snapshot = try SyncStorageAdapter.snapshot()
        XCTAssertTrue(snapshot.keys.contains("groceryList/cart_custom-manual_1_Catalogue"))
        // Plan-made lines and every reason (which can name a meal) stay on this device.
        let text = snapshot.values.map { String(decoding: $0, as: UTF8.self) }.joined()
        XCTAssertFalse(snapshot.keys.contains { $0.contains("planned_") })
        XCTAssertFalse(text.contains("planned_"))
        XCTAssertFalse(text.contains("Balanced week"))
        // An inbound document without the planned line must not delete it, nor the local reasons.
        try SyncStorageAdapter.apply(snapshot)
        XCTAssertEqual(Set(cart.cartItems.map(\.name)), ["Apples", "Rice"])
        XCTAssertEqual(cart.cartItems.first { $0.name == "Apples" }?.reason, "Balanced week")
        XCTAssertEqual(Set(GroceryStorage.load().map(\.id)),
                       ["cart_custom-manual_1_Catalogue", "cart_custom-planned_op_rice_Catalogue"])
    }
}
