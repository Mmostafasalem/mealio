import Foundation

#if DEBUG
extension UITestSeeds {
    /// UI tests only: `-NourloSeedLegacyList YES` writes a cart and a checklist the way
    /// builds before the one Shopping list saved them (cart lines, their `cart_` mirror rows
    /// with a bought tick, a typed row, a plan ingredient and a row for a food also in the
    /// cart), then reloads the list, so the merge and the screens can be checked with
    /// real-looking data.
    @MainActor
    static func seedLegacyList() {
        let defaults = UserDefaults.standard
        guard NourloTips.isUITesting(), defaults.bool(forKey: "NourloSeedLegacyList") else { return }
        func line(_ id: String, _ name: String, _ category: String, _ price: Double, _ quantity: Int) -> [String: Any] {
            ["id": UUID().uuidString, "catalogId": id, "name": name, "store": "Catalogue", "price": price,
             "category": category, "quantity": quantity]
        }
        let cart: [[String: Any]] = [
            line("chicken-breast", "Chicken Breast", "meat", 5.49, 2),
            line("milk-25", "Milk 2.5%", "dairy", 0.99, 1),
            line("oats", "Rolled Oats", "grains", 1.29, 1),
            line("banana", "Banana", "fruits", 1.09, 3),
            line("spinach", "Spinach", "vegetables", 1.29, 1),
            line("greek-yogurt", "Greek Yogurt", "dairy", 1.79, 1),
        ]
        func row(_ id: String, _ foodId: String, _ name: String, _ quantity: String, _ price: Double, _ bought: Bool,
                 known: Bool? = nil) -> [String: Any] {
            var row: [String: Any] = ["id": id, "food_id": foodId, "food_name": name, "quantity": quantity,
                                      "estimated_price": price, "store_id": "catalog", "store_name": "", "is_bought": bought]
            if let known { row["priceKnown"] = known }
            return row
        }
        let rows: [[String: Any]] = [
            row("cart_chicken-breast_Catalogue", "chicken-breast", "Chicken Breast", "2", 10.98, false),
            row("cart_milk-25_Catalogue", "milk-25", "Milk 2.5%", "1", 0.99, false),
            row("cart_oats_Catalogue", "oats", "Rolled Oats", "1", 1.29, false),
            row("cart_banana_Catalogue", "banana", "Banana", "3", 3.27, true),
            row("cart_spinach_Catalogue", "spinach", "Spinach", "1", 1.29, false),
            row("cart_greek-yogurt_Catalogue", "greek-yogurt", "Greek Yogurt", "1", 1.79, false),
            row("manual-candles", "", "Birthday candles", "1 pack", 2.5, false),
            row("deal-milk", "milk-25", "Milk 2.5%", "3", 2.97, false),
            row("planned_op1_usda:168880", "usda:168880", "Rice, white, long-grain", "150 g", 0, false, known: false),
        ]
        if let data = try? JSONSerialization.data(withJSONObject: cart) { defaults.set(data, forKey: "shoppingCart_v1") }
        if let data = try? JSONSerialization.data(withJSONObject: rows) { defaults.set(data, forKey: "groceryList") }
        defaults.set(["cart_banana_Catalogue": 3], forKey: ShoppingCartService.tickedQuantitiesKey)
        defaults.removeObject(forKey: "cartStockLinks_v1")
        defaults.removeObject(forKey: ShoppingListMigration.mergedKey)
        ShoppingCartService.shared.reloadFromStorage()
    }
}
#endif
