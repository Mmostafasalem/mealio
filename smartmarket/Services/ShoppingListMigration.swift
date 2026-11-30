import Foundation

// MARK: - Cart + checklist → one Shopping list (UX review N08, section 11 "Keep existing data safe")
//
// Builds before the one Shopping list kept two lists: the cart (`shoppingCart_v1`, `[CartItem]`)
// and the checklist (`groceryList`, `[GroceryItem]`). The checklist held a `cart_` mirror row
// for every cart line (with the bought tick) and its own rows (typed or said foods, a meal's
// missing ingredients, deals). `merge` folds both into one `[CartItem]` list:
//
// - every cart line is kept with its amount and price (price corrections stay where they are);
// - a cart line's bought tick comes from its mirror row, while the tick still covers every unit
//   (`cartTickedQuantities_v1`, how many units were ticked);
// - a checklist row for a food already on the list keeps the larger amount (amounts are not
//   added: both lists usually meant the same shopping), and counts as bought only when both were;
// - any other checklist row becomes its own line (`custom-<row id>`), with its amount text, price
//   and tick;
// - `cart_` mirror rows never become lines of their own.
//
// It's a pure function and safe to run again: a row already folded in changes nothing, so a
// sync from an older build or a retried launch can never add anything twice.

enum ShoppingListMigration {

    /// Set once the first merge has run; the old keys stay readable until then (and after).
    nonisolated static let mergedKey = "shoppingListMerged_v1"

    /// - Parameters:
    ///   - firstRun: read the bought ticks from the `cart_` mirror rows (only before the first
    ///     merge: afterwards those rows are this list's own mirror).
    static func merge(cart: [CartItem], rows: [GroceryItem], ticked: [String: Int], firstRun: Bool,
                      catalogue: [String: CatalogItem] = CatalogItem.byID) -> [CartItem] {
        var list = cart
        if firstRun {
            let mirror = ShoppingCartService.previousCartRows(rows)
            for index in list.indices where !list[index].isBought {
                let line = list[index]
                let rowId = ShoppingCartService.cartRowId(catalogId: line.catalogId, store: ShopStore.catalog.name)
                guard let row = mirror[rowId], row.allBought else { continue }
                let covered = max(ticked[rowId] ?? 0, row.quantity)
                if line.quantity <= covered { list[index].bought = true }
            }
        }
        for row in rows where ShoppingCartService.parseCartRowId(row.id) == nil {
            let customId = CartItem.customPrefix + row.id
            // Folded in before (a retry, or a sync from an older build): nothing to do.
            if list.contains(where: { $0.catalogId == customId }) { continue }
            let text = row.quantity.trimmingCharacters(in: .whitespacesAndNewlines)
            let count = Int(text).map { max($0, 1) }
            let product = catalogue[row.foodId]
            let name = row.foodName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty || product != nil else { continue }
            if let index = list.firstIndex(where: { line in
                (product != nil && line.catalogId == row.foodId)
                    || (!name.isEmpty && line.name.caseInsensitiveCompare(name) == .orderedSame)
            }) {
                // The same food on both lists: the larger amount, bought only if both were.
                if let count, count > list[index].quantity { list[index].quantity = count }
                if !row.isBought, list[index].isBought { list[index].bought = false }
                continue
            }
            let known = row.priceKnown != false && row.estimatedPrice > 0
            let units = count ?? 1
            if let product {
                list.append(CartItem(id: UUID(), catalogId: product.id, name: product.name, store: ShopStore.catalog.name,
                                     price: known ? (row.estimatedPrice / Double(units) * 100).rounded() / 100 : 0,
                                     category: product.category.rawValue, quantity: units,
                                     bought: row.isBought ? true : nil, reason: nil,
                                     amountText: count == nil && !text.isEmpty ? text : nil,
                                     priceKnown: known ? nil : false))
            } else {
                list.append(CartItem(id: UUID(), catalogId: customId, name: name, store: ShopStore.catalog.name,
                                     price: known ? (row.estimatedPrice / Double(units) * 100).rounded() / 100 : 0,
                                     category: "", quantity: units,
                                     bought: row.isBought ? true : nil, reason: nil,
                                     amountText: count == nil && !text.isEmpty ? text : nil,
                                     priceKnown: known ? nil : false))
            }
        }
        return list
    }
}
