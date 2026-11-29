import Foundation
import SwiftUI

// MARK: - Cart item

struct CartItem: Codable, Identifiable, Hashable {
    let id: UUID
    let catalogId: String
    let name: String
    let store: String
    let price: Double          // single estimated price (or the real price the user entered)
    let category: String
    var quantity: Int

    var lineTotal: Double { price * Double(quantity) }
}

// MARK: - Shopping store definition

// The app no longer names retailers: there is one product catalogue with one
// estimated price per item. `ShopStore` and the `store` field on cart rows stay
// only so saved carts, price corrections and sync keep their shape; every row
// now belongs to `ShopStore.catalog`.
struct ShopStore: Identifiable {
    let id: String
    let name: String
    let priceMultiplier: Double

    static let catalog = ShopStore(id: "catalog", name: "Catalogue", priceMultiplier: 1.0)
    static let all: [ShopStore] = [catalog]
}

// MARK: - Price helpers for static catalog

extension CatalogItem {

    // Hand-curated budget estimates (€) per typical unit/package, not a live
    // retailer feed or verified current shelf prices. Shoppers can replace an
    // estimate with the price they actually paid.
    static let itemBasePrices: [String: Double] = [
        // Meat & Poultry
        "chicken-breast": 5.49, "chicken-thighs": 4.29, "chicken-wings": 3.79,
        "whole-chicken": 5.99, "ground-chicken": 3.99, "pork-tenderloin": 7.99,
        "pork-belly": 5.49, "pork-ribs": 8.49, "pork-chops": 5.99,
        "ground-pork": 4.49, "beef-steak": 10.99, "ground-beef": 6.99,
        "beef-ribs": 8.99, "lamb-chops": 13.99, "ground-lamb": 10.49,
        "turkey-breast": 7.99, "ground-turkey": 5.99, "duck-breast": 9.99,
        "bacon": 3.29, "ham": 3.49, "salami": 3.29, "sausages": 3.79,
        "hot-dogs": 2.79, "chicken-liver": 2.29,
        // Fish & Seafood
        "salmon-fillet": 5.99, "trout-fillet": 4.99, "cod-fillet": 4.49,
        "hake-fillet": 3.99, "pollock": 3.49, "tilapia": 3.99,
        "sea-bass": 6.99, "tuna-steak": 7.99, "herring": 3.49,
        "mackerel": 3.99, "canned-tuna": 1.29, "canned-sardines": 1.09,
        "canned-herring": 1.49, "shrimp": 5.99, "prawns": 7.49,
        "mussels": 4.99, "crab-sticks": 2.49, "smoked-salmon": 5.49,
        "smoked-mackerel": 3.49, "anchovies": 2.49,
        // Dairy
        "milk-25": 0.99, "milk-35": 1.09, "skimmed-milk": 0.89,
        "oat-milk": 1.89, "almond-milk": 1.99, "kefir": 0.99,
        "greek-yogurt": 1.79, "plain-yogurt": 0.89, "sour-cream-15": 0.99,
        "sour-cream-30": 1.29, "heavy-cream": 1.49, "cottage-cheese": 1.49,
        "ricotta": 2.49, "cream-cheese": 1.99, "butter": 2.49,
        "ghee": 6.99, "gouda": 3.99, "edam": 3.49, "cheddar": 3.99,
        "mozzarella": 1.99, "feta": 2.99, "parmesan": 4.99,
        "brie": 3.49, "dziugas": 5.99,
        // Eggs
        "eggs-6": 1.49, "eggs-10": 2.29, "eggs-12": 2.79, "free-range-eggs": 3.29,
        // Bread & Bakery
        "whole-grain-bread": 1.99, "rye-bread": 1.69, "white-bread": 1.29,
        "sourdough-bread": 2.49, "baguette": 0.79, "ciabatta": 1.49,
        "pita-bread": 1.29, "tortillas": 1.49, "bagels": 1.99,
        "crispbread": 1.79, "english-muffins": 1.99, "croissants": 2.49,
        "flatbread": 1.29, "bread-rolls": 1.49,
        // Vegetables
        "potato": 1.09, "sweet-potato": 1.49, "onion": 0.79,
        "red-onion": 1.09, "spring-onion": 0.79, "leek": 0.99,
        "garlic": 1.29, "shallots": 1.49, "carrot": 0.89,
        "beet": 0.99, "parsnip": 1.29, "radish": 0.79,
        "cabbage": 0.89, "red-cabbage": 1.09, "sauerkraut": 0.99,
        "broccoli": 1.49, "cauliflower": 1.29, "brussels-sprouts": 1.49,
        "spinach": 1.29, "kale": 1.49, "lettuce": 1.09,
        "arugula": 1.49, "cucumber": 0.59, "tomato": 1.29,
        "cherry-tomatoes": 1.99, "bell-pepper": 0.99, "chili-pepper": 0.79,
        "zucchini": 0.99, "eggplant": 1.29, "asparagus": 2.49,
        "celery": 1.09, "corn": 0.79, "mushrooms": 1.99,
        "green-beans": 1.29, "pumpkin": 1.49, "butternut-squash": 1.79,
        // Fruits
        "apple": 1.29, "pear": 1.49, "banana": 1.09,
        "orange": 1.49, "mandarin": 1.69, "grapefruit": 0.79,
        "lemon": 0.49, "lime": 0.39, "grapes-green": 2.49,
        "grapes-red": 2.99, "strawberries": 2.99, "blueberries": 3.49,
        "raspberries": 2.99, "blackberries": 2.49, "cherries": 3.99,
        "peach": 1.99, "nectarine": 1.99, "plum": 1.49,
        "apricot": 1.79, "mango": 1.49, "pineapple": 1.99,
        "kiwi": 0.49, "avocado": 0.99, "watermelon": 2.99,
        "melon": 2.49, "pomegranate": 1.99, "dates": 2.99, "figs": 2.49,
        // Grains & Pasta
        "white-rice": 1.49, "brown-rice": 1.99, "basmati-rice": 2.99,
        "arborio-rice": 2.49, "oats": 1.29, "instant-oats": 1.49,
        "buckwheat": 1.49, "millet": 1.49, "barley": 1.29,
        "bulgur": 1.79, "couscous": 1.99, "quinoa": 3.99,
        "polenta": 1.49, "spaghetti": 0.99, "penne": 0.99,
        "fusilli": 0.99, "rigatoni": 1.09, "tagliatelle": 1.49,
        "lasagna-sheets": 1.29, "orzo": 1.49, "egg-noodles": 1.29,
        "rice-noodles": 1.49, "soba-noodles": 2.49, "bread-crumbs": 0.99,
        // Legumes
        "red-lentils": 1.49, "green-lentils": 1.49, "black-lentils": 1.79,
        "chickpeas-dried": 1.29, "chickpeas-canned": 0.89, "black-beans": 0.89,
        "white-beans": 0.89, "red-kidney-beans": 0.99, "cannellini-beans": 0.99,
        "pinto-beans": 0.99, "green-peas-frozen": 1.09, "green-peas-canned": 0.79,
        "edamame": 2.49, "soybeans": 1.49,
        // Canned & Preserved
        "canned-tomatoes": 0.79, "tomato-paste": 0.59, "tomato-sauce": 0.99,
        "canned-corn": 0.79, "canned-mushrooms": 0.99, "canned-salmon": 2.99,
        "coconut-milk": 1.49, "vegetable-broth": 1.29, "chicken-broth": 1.49,
        "beef-broth": 1.49, "pickles": 1.29, "olives": 1.99,
        "artichoke-hearts": 2.99, "sun-dried-tomatoes": 2.49, "capers": 1.99,
        "roasted-peppers": 1.79, "bamboo-shoots": 1.29, "water-chestnuts": 1.49,
        // Frozen
        "frozen-peas": 1.49, "frozen-corn": 1.29, "frozen-spinach": 1.49,
        "frozen-broccoli": 1.79, "frozen-veg-mix": 1.99, "frozen-berries": 3.49,
        "frozen-mango": 2.99, "frozen-fish-fillets": 4.99, "frozen-shrimp": 5.99,
        "frozen-pizza": 4.99, "frozen-fries": 1.99, "frozen-dumplings": 3.99,
        "frozen-edamame": 2.99, "ice-cream": 2.99,
        // Oils & Fats
        "extra-virgin-olive": 7.99, "olive-oil": 5.49, "sunflower-oil": 1.79,
        "rapeseed-oil": 1.99, "coconut-oil": 5.99, "avocado-oil": 7.99,
        "sesame-oil": 3.99, "truffle-oil": 14.99, "margarine": 1.79, "lard": 1.49,
        // Condiments & Sauces
        "ketchup": 1.29, "yellow-mustard": 0.89, "dijon-mustard": 1.79,
        "mayonnaise": 1.49, "balsamic-vinegar": 2.49, "apple-cider-vinegar": 1.99,
        "white-wine-vinegar": 1.29, "soy-sauce": 1.69, "tamari": 2.99,
        "oyster-sauce": 2.49, "fish-sauce": 2.49, "worcestershire": 2.29,
        "hot-sauce": 1.99, "sriracha": 2.49, "hoisin-sauce": 2.29,
        "bbq-sauce": 2.49, "pesto": 2.49, "tahini": 3.49,
        "honey": 4.99, "maple-syrup": 5.99, "peanut-butter": 3.49, "almond-butter": 5.99,
        // Spices & Herbs
        "salt": 0.59, "black-pepper": 1.29, "cayenne-pepper": 1.49,
        "paprika": 1.29, "smoked-paprika": 1.49, "cumin": 1.29,
        "coriander": 1.29, "turmeric": 1.49, "curry-powder": 1.79,
        "garam-masala": 2.49, "chili-flakes": 1.29, "oregano": 0.99,
        "basil": 0.99, "thyme": 0.99, "rosemary": 1.09,
        "bay-leaves": 0.89, "dill": 0.99, "cinnamon": 1.29,
        "nutmeg": 1.79, "cardamom": 2.99, "vanilla": 2.99,
        "garlic-powder": 1.49, "onion-powder": 1.29, "dried-ginger": 1.49,
        // Nuts & Seeds
        "almonds": 3.99, "walnuts": 3.49, "cashews": 4.99,
        "peanuts": 1.99, "hazelnuts": 3.99, "pecans": 5.99,
        "pistachios": 5.49, "pine-nuts": 4.99, "sunflower-seeds": 1.29,
        "pumpkin-seeds": 1.79, "sesame-seeds": 1.29, "chia-seeds": 2.99,
        "flaxseeds": 1.49, "mixed-nuts": 4.49,
        // Snacks
        "potato-chips": 1.49, "tortilla-chips": 1.79, "rice-cakes": 1.49,
        "crackers": 1.29, "pretzels": 1.29, "popcorn": 1.29,
        "dark-chocolate": 1.49, "milk-chocolate": 1.49, "granola-bars": 2.99,
        "protein-bars": 2.49, "dried-fruit": 2.49, "beef-jerky": 3.99,
        // Beverages
        "still-water": 0.49, "sparkling-water": 0.59, "orange-juice": 1.49,
        "apple-juice": 1.29, "grapefruit-juice": 1.49, "tomato-juice": 1.09,
        "green-tea": 1.49, "black-tea": 1.29, "herbal-tea": 1.79,
        "coffee-beans": 6.99, "ground-coffee": 4.99, "instant-coffee": 3.99,
        "beer": 0.89, "red-wine": 5.99, "white-wine": 5.49,
        "sparkling-wine": 7.99, "kombucha": 2.49, "energy-drink": 1.09,
        "coconut-water": 1.99, "protein-shake": 3.49,
        // Baking
        "all-purpose-flour": 0.89, "whole-wheat-flour": 1.29, "bread-flour": 1.09,
        "almond-flour": 4.99, "baking-powder": 0.59, "baking-soda": 0.49,
        "yeast": 0.39, "cocoa-powder": 1.99, "dark-chocolate-chips": 2.49,
        "white-sugar": 0.79, "brown-sugar": 1.49, "powdered-sugar": 0.99,
        "cornstarch": 0.89, "vanilla-pod": 2.99,
    ]

    /// A single estimated shelf price. There is no real price feed, so nothing is
    /// ever presented as a "sale" or compared against a fabricated "regular" price.
    func estimatedPrice(for store: ShopStore) -> Double {
        let base = CatalogItem.itemBasePrices[id] ?? CatalogItem.additionPrices[id] ?? 1.99
        // ±5% variation per item so identical categories aren't identical prices.
        // Uses a STABLE hash so prices don't change between app launches.
        let nudge = 1.0 + (Double(id.stableHash % 10) - 5) / 100.0
        return (base * store.priceMultiplier * nudge).roundedTo2()
    }
}

private extension Double {
    func roundedTo2() -> Double { (self * 100).rounded() / 100 }
}

private extension String {
    /// Deterministic FNV-1a hash — stable across app launches, unlike the
    /// randomly-seeded `hashValue`. Returns a non-negative Int.
    var stableHash: Int {
        var h: UInt64 = 1469598103934665603
        for byte in utf8 { h = (h ^ UInt64(byte)) &* 1099511628211 }
        return Int(truncatingIfNeeded: h & 0x7FFF_FFFF)
    }
}

// MARK: - Cart service

@MainActor
@Observable
final class ShoppingCartService {

    static let shared = ShoppingCartService()
    private init() { load() }

    var cartItems: [CartItem] = []
    var weeklyBudget: Double = 60.0 {
        didSet {
            saveSettings()
            // The plan's note quotes the budget, and the groceries fit it.
            if oldValue != weeklyBudget { NotificationCenter.default.post(name: .planInputsDidChange, object: nil) }
        }
    }

    /// Sensible bounds for user-entered amounts; anything outside is rejected
    /// with an inline message instead of corrupting totals.
    nonisolated static let budgetRange: ClosedRange<Double> = 5...2000
    nonisolated static let priceRange: ClosedRange<Double> = 0.01...500

    // Store-scoped corrections use cartRowId keys in the existing Sync dictionary.
    // Legacy catalog-only entries are retained for compatibility, but cannot
    // verify any store or supply new estimates. Re-enter them for a chosen store.
    private(set) var priceOverrides: [String: Double] = [:]

    func setRealPrice(_ price: Double, for catalogId: String, store: String) {
        guard price.isFinite, Self.priceRange.contains(price) else { return }
        priceOverrides[Self.cartRowId(catalogId: catalogId, store: store)] = price
        savePriceOverrides()
        // Update any matching cart items immediately
        for i in cartItems.indices where cartItems[i].catalogId == catalogId && cartItems[i].store == store {
            cartItems[i] = CartItem(
                id: cartItems[i].id, catalogId: catalogId,
                name: cartItems[i].name, store: cartItems[i].store,
                price: price, category: cartItems[i].category,
                quantity: cartItems[i].quantity
            )
        }
        save()
    }

    func isEstimated(_ catalogId: String, store: String) -> Bool {
        correctedPrice(for: catalogId, store: store) == nil
    }

    private func correctedPrice(for catalogId: String, store: String) -> Double? {
        guard let price = priceOverrides[Self.cartRowId(catalogId: catalogId, store: store)],
              price.isFinite, price > 0 else { return nil }
        return price
    }

    func effectivePrice(for item: CatalogItem, store: ShopStore) -> Double {
        correctedPrice(for: item.id, store: store.name) ?? item.estimatedPrice(for: store)
    }

    var total: Double { cartItems.reduce(0) { $0 + $1.lineTotal } }
    var itemCount: Int { cartItems.reduce(0) { $0 + $1.quantity } }
    var budgetRemaining: Double { weeklyBudget - total }
    var budgetFraction: Double { min(total / max(weeklyBudget, 1), 1) }

    var budgetColor: Color {
        switch budgetFraction {
        case ..<0.7:   return .brandPrimary
        case 0.7..<0.9: return .brandAmber
        default:       return .brandDanger
        }
    }

    // MARK: - Mutations

    func quantity(of catalogId: String, store: String) -> Int {
        cartItems.first { $0.catalogId == catalogId && $0.store == store }?.quantity ?? 0
    }

    func add(_ item: CatalogItem, store: ShopStore) {
        let price = effectivePrice(for: item, store: store)
        if let idx = cartItems.firstIndex(where: { $0.catalogId == item.id && $0.store == store.name }) {
            cartItems[idx].quantity += 1
        } else {
            cartItems.append(CartItem(
                id: UUID(), catalogId: item.id, name: item.name, store: store.name,
                price: price, category: item.category.rawValue, quantity: 1
            ))
        }
        save()
        // What goes in the cart is in the kitchen too: no second step to add it to My Stock.
        CartStockLink.added(item)
    }

    func remove(_ catalogId: String, store: String) {
        if let idx = cartItems.firstIndex(where: { $0.catalogId == catalogId && $0.store == store }) {
            if cartItems[idx].quantity > 1 {
                cartItems[idx].quantity -= 1
            } else {
                cartItems.remove(at: idx)
            }
            CartStockLink.removed(catalogId)
        }
        save()
    }

    /// Undo merges removed quantities with current edits; never overwrite a newer cart.
    /// `restock`: how much of each catalogue id left My Stock with the lines; exactly that comes back.
    func restoreRemovedLines(_ lines: [CartItem], restock: [String: Double] = [:]) {
        guard !lines.isEmpty else { return }
        for (catalogId, amount) in restock { CartStockLink.restore(catalogId, amount: amount) }
        for line in lines {
            if let index = cartItems.firstIndex(where: { $0.catalogId == line.catalogId && $0.store == line.store }) {
                cartItems[index].quantity += line.quantity
            } else {
                cartItems.append(CartItem(id: line.id, catalogId: line.catalogId, name: line.name,
                    store: line.store, price: correctedPrice(for: line.catalogId, store: line.store) ?? line.price,
                    category: line.category, quantity: line.quantity))
            }
        }
        save()
    }

    /// Empties the cart, and takes out of My Stock the packs its lines put there (as removing
    /// each line would). `keepStock` (the weekly "empty the cart only") leaves My Stock as it is.
    /// Returns how much of each food left My Stock, for an undo.
    @discardableResult
    func clear(keepStock: Bool = false) -> [String: Double] {
        var removed: [String: Double] = [:]
        if keepStock { CartStockLink.forgetAll() }
        else {
            for line in cartItems { removed[line.catalogId, default: 0] += CartStockLink.removed(line.catalogId, units: line.quantity) }
        }
        cartItems = []
        save()
        return removed.filter { $0.value > 0 }
    }

    func resetAll() {
        cartItems = []
        priceOverrides = [:]
        weeklyBudget = 60.0
        UserDefaults.standard.removeObject(forKey: cartKey)
        UserDefaults.standard.removeObject(forKey: budgetKey)
        UserDefaults.standard.removeObject(forKey: overridesKey)
        UserDefaults.standard.removeObject(forKey: Self.tickedQuantitiesKey)
        NotificationCenter.default.post(name: .cartDidChange, object: nil)
    }

    // MARK: - Persistence

    private let cartKey      = "shoppingCart_v1"
    private let budgetKey    = "weeklyBudget"
    private let overridesKey = "priceOverrides_v1"

    private func save() {
        guard let data = try? JSONEncoder().encode(cartItems) else { return }
        UserDefaults.standard.set(data, forKey: cartKey)
        syncToGroceryList()                                                 // mirror into Groceries tab
        NotificationCenter.default.post(name: .cartDidChange, object: nil)  // AgentLoop regenerates plan
    }

    /// Mirrors the cart into the unified grocery list so Shop items appear in the
    /// Groceries tab. Cart-sourced rows use a "cart_" id prefix and are replaced
    /// wholesale on every change (one-way sync — the cart is the source of truth).
    private func syncToGroceryList() {
        let existing = GroceryStorage.load()
        let previous = Self.previousCartRows(existing)
        var list = existing.filter { !$0.id.hasPrefix("cart_") }
        let ticked = Self.loadTickedQuantities()
        var stillTicked: [String: Int] = [:]
        for ci in cartItems {
            let id = Self.cartRowId(catalogId: ci.catalogId, store: ci.store)
            // Keep the "bought" tick across re-syncs while it still covers every
            // unit: going above the amount that was ticked un-ticks it, so
            // removing one and adding it back keeps the tick.
            var isBought = false
            if let row = previous[id], row.allBought {
                let covered = max(ticked[id] ?? 0, row.quantity)
                isBought = ci.quantity <= covered
                if isBought { stillTicked[id] = covered }
            }
            list.append(GroceryItem(
                id: id,
                foodId: ci.catalogId,
                foodName: ci.name,
                quantity: String(ci.quantity),
                estimatedPrice: ci.lineTotal,
                storeId: ShopStore.catalog.id,
                storeName: "",
                isBought: isBought
            ))
        }
        GroceryStorage.save(list)
        if stillTicked != ticked { Self.saveTickedQuantities(stillTicked) }
        NotificationCenter.default.post(name: .groceryListDidChange, object: nil)
    }

    // MARK: Bought ticks

    /// How many units each bought cart row covered when it was ticked, so a
    /// net-zero quantity edit keeps the tick. Kept on this device only.
    nonisolated static let tickedQuantitiesKey = "cartTickedQuantities_v1"

    private static func loadTickedQuantities() -> [String: Int] {
        UserDefaults.standard.dictionary(forKey: tickedQuantitiesKey) as? [String: Int] ?? [:]
    }

    private static func saveTickedQuantities(_ ticked: [String: Int]) {
        if ticked.isEmpty {
            UserDefaults.standard.removeObject(forKey: tickedQuantitiesKey)
        } else {
            UserDefaults.standard.set(ticked, forKey: tickedQuantitiesKey)
        }
    }

    /// The Groceries tab ticked or un-ticked a cart row: remember how many
    /// units the tick covers (the row's quantity right now).
    static func noteBoughtTick(rowId: String, quantity: String, isBought: Bool) {
        guard parseCartRowId(rowId) != nil else { return }
        var ticked = loadTickedQuantities()
        if isBought, let units = Int(quantity.trimmingCharacters(in: .whitespaces)) {
            ticked[rowId] = units
        } else {
            ticked[rowId] = nil
        }
        saveTickedQuantities(ticked)
    }

    /// Existing cart-sourced grocery rows keyed by their catalogue row id.
    /// Rows saved under a retailer name (`cart_<id>_<Retailer>`) fold into the
    /// catalogue id they migrate to; the product counts as bought only when
    /// every folded row was bought, with their quantities added up.
    static func previousCartRows(_ rows: [GroceryItem]) -> [String: (allBought: Bool, quantity: Int)] {
        var result: [String: (allBought: Bool, quantity: Int)] = [:]
        for row in rows {
            guard let parsed = parseCartRowId(row.id) else { continue }
            let key = cartRowId(catalogId: parsed.catalogId, store: ShopStore.catalog.name)
            let quantity = Int(row.quantity.trimmingCharacters(in: .whitespaces)) ?? 0
            let current = result[key] ?? (allBought: true, quantity: 0)
            result[key] = (current.allBought && row.isBought, current.quantity + quantity)
        }
        return result
    }

    /// Removes an entire cart line (all quantities) — used when the Groceries tab
    /// deletes a cart-sourced row, so the deletion round-trips back to the cart.
    /// `keepStock`: the food was bought, so My Stock keeps it; otherwise its packs leave stock
    /// too. Returns how much left My Stock.
    @discardableResult
    func removeLine(catalogId: String, store: String, keepStock: Bool = false) -> Double {
        let units = cartItems.filter { $0.catalogId == catalogId && $0.store == store }.reduce(0) { $0 + $1.quantity }
        cartItems.removeAll { $0.catalogId == catalogId && $0.store == store }
        var left = 0.0
        if keepStock { CartStockLink.forget(catalogId) }
        else if units > 0 { left = CartStockLink.removed(catalogId, units: units) }
        save()
        return left
    }

    /// The grocery-row id format for cart-sourced rows (see `syncToGroceryList`).
    nonisolated static func cartRowId(catalogId: String, store: String) -> String {
        "cart_\(catalogId)_\(store)"
    }

    /// Parses a `cart_<catalogId>_<store>` grocery-row id back into its cart
    /// coordinates so a Groceries-tab removal can round-trip to the cart. Store
    /// names contain no underscore and catalog ids use dashes, so the LAST
    /// underscore is the separator. Returns nil for non-cart ids.
    nonisolated static func parseCartRowId(_ id: String) -> (catalogId: String, store: String)? {
        let prefix = "cart_"
        guard id.hasPrefix(prefix) else { return nil }
        let body = id.dropFirst(prefix.count)
        guard let sep = body.lastIndex(of: "_") else { return nil }
        let catalogId = String(body[..<sep])
        let store = String(body[body.index(after: sep)...])
        guard !catalogId.isEmpty, !store.isEmpty else { return nil }
        return (catalogId, store)
    }

    /// The cart expressed as `[Deal]` for the meal-plan request, so the *online*
    /// AI plan also prioritises what the user is buying (offline already does).
    func planDeals() -> [Deal] {
        cartItems.map { ci in
            Deal(
                id: ci.catalogId.stableHash % 1_000_000,
                name: ci.name, brand: "", emoji: "🛒", store: ci.store,
                originalPrice: ci.price, discountedPrice: ci.price,
                discount: 0,
                category: ci.category, kcalPer100g: 0, proteinPer100g: 0,
                carbsPer100g: 0, fatPer100g: 0, weeklyQty: ci.quantity, unit: "",
                expiresIn: "7 days", allergens: [], latitude: nil, longitude: nil
            )
        }
    }

    private func saveSettings() {
        UserDefaults.standard.set(weeklyBudget, forKey: budgetKey)
    }

    private func savePriceOverrides() {
        guard let data = try? JSONEncoder().encode(priceOverrides) else { return }
        UserDefaults.standard.set(data, forKey: overridesKey)
    }

    private func load() {
        cartItems = ResilientStorage.loadArray(CartItem.self, key: cartKey)
        let saved = UserDefaults.standard.double(forKey: budgetKey)
        let budget = saved.isFinite && saved > 0 ? min(max(saved, Self.budgetRange.lowerBound), Self.budgetRange.upperBound) : 60.0
        if budget != weeklyBudget { weeklyBudget = budget }
        if let data = UserDefaults.standard.data(forKey: overridesKey),
           let overrides = ResilientStorage.decode([String: Double].self, from: data, key: overridesKey) {
            priceOverrides = overrides
        }
        migrateToSingleCatalogue()
        applyPriceOverrides()
        syncToGroceryList()   // ensure the Groceries tab reflects the cart on launch
    }

    /// A correction can arrive without the cart (e.g. pulled by sync), so every
    /// load puts the current corrected price on the matching cart lines.
    private func applyPriceOverrides() {
        var changed = false
        for i in cartItems.indices {
            let line = cartItems[i]
            guard let price = correctedPrice(for: line.catalogId, store: line.store), price != line.price else { continue }
            cartItems[i] = CartItem(id: line.id, catalogId: line.catalogId, name: line.name, store: line.store,
                                    price: price, category: line.category, quantity: line.quantity)
            changed = true
        }
        if changed, let data = try? JSONEncoder().encode(cartItems) { UserDefaults.standard.set(data, forKey: cartKey) }
    }

    /// Carts and price corrections saved while the app still listed retailers
    /// carry a retailer name. Fold them into the single catalogue: lines for the
    /// same product merge (quantities add up, the first line's price is kept),
    /// and a correction made for any retailer becomes the product's price.
    private func migrateToSingleCatalogue() {
        let catalogue = ShopStore.catalog.name
        var changed = false

        var overrides = priceOverrides
        for (key, price) in priceOverrides.sorted(by: { $0.key < $1.key }) {
            guard let row = Self.parseCartRowId(key), row.store != catalogue else { continue }
            let target = Self.cartRowId(catalogId: row.catalogId, store: catalogue)
            if overrides[target] == nil { overrides[target] = price }
            overrides[key] = nil
            changed = true
        }
        if changed {
            priceOverrides = overrides
            savePriceOverrides()
        }

        guard cartItems.contains(where: { $0.store != catalogue }) else { return }
        var merged: [CartItem] = []
        for line in cartItems {
            if let index = merged.firstIndex(where: { $0.catalogId == line.catalogId }) {
                merged[index].quantity += line.quantity
            } else {
                merged.append(CartItem(id: line.id, catalogId: line.catalogId, name: line.name, store: catalogue,
                                       price: correctedPrice(for: line.catalogId, store: catalogue) ?? line.price,
                                       category: line.category, quantity: line.quantity))
            }
        }
        cartItems = merged
        if let data = try? JSONEncoder().encode(cartItems) { UserDefaults.standard.set(data, forKey: cartKey) }
    }

    func reloadFromStorage() {
        cartItems = []
        priceOverrides = [:]
        load()
    }
}

// MARK: - Amount input

/// Parses and checks euro amounts typed by the user ("2", "2.50", "2,50", "€2").
enum EuroInput {
    enum Problem: Error, Equatable {
        case unreadable, outOfRange(ClosedRange<Double>)
    }

    /// Digits with at most one separator; a leading or trailing "€" and spaces
    /// are allowed. A comma or dot followed by 1–2 digits is a decimal point
    /// ("2,50", "2.5"). Followed by exactly 3 digits, with 1–3 digits before it,
    /// it separates thousands ("2,000", "1.000"; not "0,500"). Anything else is rejected:
    /// exponents, signs, several separators ("1,234.50") or other digit counts.
    static func parse(_ text: String) -> Double? {
        var body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if body.hasPrefix("€") { body.removeFirst() }
        if body.hasSuffix("€") { body.removeLast() }
        body = body.trimmingCharacters(in: .whitespaces)
        func isDigit(_ c: Character) -> Bool { c.isASCII && c.isNumber }
        guard !body.isEmpty, body.allSatisfy({ isDigit($0) || $0 == "." || $0 == "," }) else { return nil }
        let separator: Character = body.contains(where: { $0 == "," }) ? "," : "."
        let parts = body.split(separator: separator, maxSplits: Int.max, omittingEmptySubsequences: false)
        let normalized: String
        switch parts.count {
        case 1:
            normalized = body
        case 2:
            let whole = parts[0], fraction = parts[1]
            guard whole.allSatisfy(isDigit), fraction.allSatisfy(isDigit) else { return nil }
            if fraction.count == 3, (1...3).contains(whole.count), whole.first != "0" {
                normalized = String(whole) + String(fraction)      // thousands separator
            } else if (1...2).contains(fraction.count) {
                normalized = (whole.isEmpty ? "0" : String(whole)) + "." + String(fraction)
            } else {
                return nil
            }
        default:
            return nil
        }
        guard normalized.contains(where: isDigit), let value = Double(normalized), value.isFinite else { return nil }
        return (value * 100).rounded() / 100
    }

    static func validate(_ text: String, in range: ClosedRange<Double>) -> Result<Double, Problem> {
        guard let value = parse(text) else { return .failure(.unreadable) }
        guard range.contains(value) else { return .failure(.outOfRange(range)) }
        return .success(value)
    }

    /// Short message for an inline error under the field.
    static func message(for problem: Problem, example: String) -> String {
        switch problem {
        case .unreadable:
            return String(localized: "Enter an amount like \(example).", bundle: .app)
        case .outOfRange(let range):
            return String(localized: "Enter an amount from \(format(range.lowerBound)) to \(format(range.upperBound)).", bundle: .app)
        }
    }

    /// "€5", "€2000", "€0.01": whole euros without decimals, otherwise cents.
    /// No thousands separators, so the text reads back the same through `parse`.
    static func format(_ value: Double) -> String {
        value == value.rounded() ? String(format: "€%.0f", value) : String(format: "€%.2f", value)
    }
}
