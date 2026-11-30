import XCTest
@testable import smartmarket

/// Cart + checklist → one Shopping list (UX review N08 and section 11 "Keep existing data safe"):
/// amounts, bought ticks, typed foods and prices are kept, a food on both lists keeps the larger
/// amount, `cart_` mirror rows are never duplicated, and running it twice changes nothing.
@MainActor
final class ShoppingListMigrationTests: XCTestCase {

    private func line(_ id: String, quantity: Int, price: Double = 2) -> CartItem {
        let item = CatalogItem.byID[id]
        return CartItem(id: UUID(), catalogId: id, name: item?.name ?? id, store: ShopStore.catalog.name, price: price,
                        category: item?.category.rawValue ?? "", quantity: quantity)
    }

    private func row(_ id: String, food: String = "", name: String, quantity: String, price: Double = 0,
                     bought: Bool = false, known: Bool? = nil) -> GroceryItem {
        GroceryItem(id: id, foodId: food, foodName: name, quantity: quantity, estimatedPrice: price,
                    storeId: "catalog", storeName: "", isBought: bought, priceKnown: known)
    }

    private func merge(_ cart: [CartItem], _ rows: [GroceryItem], ticked: [String: Int] = [:], firstRun: Bool = true) -> [CartItem] {
        ShoppingListMigration.merge(cart: cart, rows: rows, ticked: ticked, firstRun: firstRun)
    }

    func testEmpty() {
        XCTAssertEqual(merge([], []), [])
        XCTAssertEqual(merge([], [], firstRun: false), [])
    }

    func testCartOnlyKeepsEveryLineAndReadsTheBoughtTickFromItsMirrorRow() {
        let chicken = line("chicken-breast", quantity: 2, price: 5.49)
        let milk = line("milk-25", quantity: 1, price: 0.99)
        let rows = [row("cart_chicken-breast_Catalogue", food: "chicken-breast", name: chicken.name, quantity: "2", bought: true),
                    row("cart_milk-25_Catalogue", food: "milk-25", name: milk.name, quantity: "1")]
        let merged = merge([chicken, milk], rows)
        XCTAssertEqual(merged.count, 2, "Mirror rows never become lines of their own")
        XCTAssertEqual(merged.map(\.id), [chicken.id, milk.id])
        XCTAssertEqual(merged.map(\.quantity), [2, 1])
        XCTAssertEqual(merged.map(\.price), [5.49, 0.99], "Prices (and corrections) stay")
        XCTAssertEqual(merged.map(\.isBought), [true, false])
    }

    func testABoughtTickCoversOnlyTheUnitsThatWereTicked() {
        let banana = line("banana", quantity: 3)
        let rows = [row("cart_banana_Catalogue", food: "banana", name: "Banana", quantity: "2", bought: true)]
        XCTAssertFalse(merge([banana], rows)[0].isBought, "One more was added after the tick")
        XCTAssertTrue(merge([banana], rows, ticked: ["cart_banana_Catalogue": 3])[0].isBought)
    }

    func testChecklistOnlyBecomesLinesWithAmountPriceAndTick() throws {
        let rows = [row("manual-candles", name: "Birthday candles", quantity: "1 pack", price: 2.5, bought: true),
                    row("voice_1", food: "voice_1", name: "Apples", quantity: "3", price: 0, known: false),
                    row("planned_op_rice", food: "usda:1", name: "Rice, white", quantity: "150 g", known: false),
                    row("deal-oats", food: "oats", name: "Rolled Oats", quantity: "2", price: 2.58)]
        let merged = merge([], rows)
        XCTAssertEqual(merged.count, 4)
        let candles = try XCTUnwrap(merged.first { $0.name == "Birthday candles" })
        XCTAssertEqual(candles.catalogId, "custom-manual-candles")
        XCTAssertEqual(candles.amountText, "1 pack")
        XCTAssertEqual(candles.price, 2.5)
        XCTAssertTrue(candles.isBought)
        let apples = try XCTUnwrap(merged.first { $0.name == "Apples" })
        XCTAssertEqual(apples.quantity, 3)
        XCTAssertNil(apples.amountText)
        XCTAssertEqual(apples.priceKnown, false)
        XCTAssertEqual(apples.lineTotal, 0)
        let rice = try XCTUnwrap(merged.first { $0.name == "Rice, white" })
        XCTAssertEqual(rice.catalogId, "custom-planned_op_rice")
        XCTAssertEqual(rice.amountText, "150 g")
        let oats = try XCTUnwrap(merged.first { $0.catalogId == "oats" })
        XCTAssertEqual(oats.quantity, 2)
        XCTAssertEqual(oats.price, 1.29, "A catalogue food keeps its row price, per unit")
        XCTAssertEqual(oats.category, CatalogCategory.grains.rawValue)
    }

    func testAFoodOnBothListsKeepsTheLargerAmountNotTheSum() throws {
        let milk = line("milk-25", quantity: 1)
        let oats = line("oats", quantity: 4)
        let rows = [row("cart_milk-25_Catalogue", food: "milk-25", name: milk.name, quantity: "1", bought: true),
                    row("cart_oats_Catalogue", food: "oats", name: oats.name, quantity: "4", bought: true),
                    row("deal-milk", food: "milk-25", name: milk.name, quantity: "3"),
                    row("typed-oats", name: oats.name, quantity: "2", bought: true)]
        let merged = merge([milk, oats], rows)
        XCTAssertEqual(merged.count, 2)
        let mergedMilk = try XCTUnwrap(merged.first { $0.catalogId == "milk-25" })
        XCTAssertEqual(mergedMilk.quantity, 3)
        XCTAssertFalse(mergedMilk.isBought, "Bought only when both lists had it bought")
        let mergedOats = try XCTUnwrap(merged.first { $0.catalogId == "oats" })
        XCTAssertEqual(mergedOats.quantity, 4)
        XCTAssertTrue(mergedOats.isBought)
    }

    func testRunningTwiceChangesNothing() {
        let cart = [line("milk-25", quantity: 1), line("banana", quantity: 2)]
        let rows = [row("cart_banana_Catalogue", food: "banana", name: "Banana", quantity: "2", bought: true),
                    row("manual-candles", name: "Birthday candles", quantity: "1 pack", price: 2.5),
                    row("deal-milk", food: "milk-25", name: "Milk 2.5%", quantity: "3")]
        let once = merge(cart, rows)
        XCTAssertEqual(merge(once, rows), once)
        XCTAssertEqual(merge(once, rows, firstRun: false), once)
    }

    /// The service runs the merge on load, sets the version flag, and keeps the old keys readable.
    func testServiceMergesOnceOnLoadAndMirrorsTheOneList() throws {
        let domain = Bundle.main.bundleIdentifier ?? "com.mostafa.mealio"
        let saved = UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
        defer {
            UserDefaults.standard.setPersistentDomain(saved, forName: domain)
            ShoppingCartService.shared.reloadFromStorage()
        }
        let cart = ShoppingCartService.shared
        cart.resetAll()
        let banana = line("banana", quantity: 3)
        UserDefaults.standard.set(try JSONEncoder().encode([banana]), forKey: "shoppingCart_v1")
        GroceryStorage.save([row("cart_banana_Catalogue", food: "banana", name: "Banana", quantity: "3", bought: true),
                             row("manual-candles", name: "Birthday candles", quantity: "1 pack", price: 2.5)])
        cart.reloadFromStorage()
        XCTAssertTrue(UserDefaults.standard.bool(forKey: ShoppingListMigration.mergedKey))
        XCTAssertEqual(cart.cartItems.count, 2)
        XCTAssertTrue(try XCTUnwrap(cart.cartItems.first { $0.catalogId == "banana" }).isBought)
        XCTAssertEqual(cart.total, 3 * 2 + 2.5, accuracy: 0.001, "Typed food with a price counts toward the budget")
        // The old checklist key now mirrors the one list (no duplicates), still readable.
        XCTAssertEqual(Set(GroceryStorage.load().map(\.id)), ["cart_banana_Catalogue", "cart_custom-manual-candles_Catalogue"])
        cart.reloadFromStorage()
        XCTAssertEqual(cart.cartItems.count, 2, "A second launch adds nothing")
    }
}
