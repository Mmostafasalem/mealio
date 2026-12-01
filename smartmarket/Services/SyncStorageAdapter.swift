import Foundation

/// An explicit allowlist keeps tokens, locations, device preferences and caches
/// out of iCloud. Existing local persistence remains the source for offline UI.
@MainActor
enum SyncStorageAdapter {
    // App Review 5.1.3(ii): personal health information must not go to iCloud.
    // Excludes profile, BMR, intake, diets/allergies and nutrition meal plans.
    static let scalarKeys = SyncDataPolicy.scalarKeys
    static let listKeys = SyncDataPolicy.listKeys

    static func snapshot() throws -> [String: Data] {
        var result: [String: Data] = [:]
        for key in scalarKeys {
            if let value = UserDefaults.standard.object(forKey: key) {
                result[key] = try PropertyListSerialization.data(fromPropertyList: value,
                                                               format: .binary, options: 0)
            }
        }
        for key in listKeys {
            if var data = UserDefaults.standard.data(forKey: key) {
                if key == groceryKey { data = try groceryRows(in: data, planned: false) }
                if key == cartKey { data = try listLines(in: data, planned: false) }
                result.merge(try SyncSnapshotCodec.split(data, prefix: key)) { _, new in new }
            }
        }
        return result
    }

    private static let groceryKey = Constants.Storage.groceryList
    /// Missing-ingredient rows derived from the (unsynced) meal plan.
    private static let plannedPrefix = "planned_"

    /// Returns only the planned (`planned == true`) or only the shareable rows
    /// of an encoded grocery list. Planned rows come from the meal plan, which
    /// is health-derived and device-local, so they never go to iCloud.
    private static func groceryRows(in data: Data, planned: Bool) throws -> Data {
        guard let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw CocoaError(.coderInvalidValue)
        }
        let kept = rows.filter { row in
            let id = row["id"] as? String ?? ""
            return (id.hasPrefix(plannedPrefix) || id.hasPrefix("cart_" + plannedLinePrefix)) == planned
        }
        return try JSONSerialization.data(withJSONObject: kept)
    }

    private static let cartKey = "shoppingCart_v1"
    /// Shopping-list lines for a meal's missing ingredients (`custom-planned_…`, from the plan).
    private static let plannedLinePrefix = CartItem.customPrefix + plannedPrefix

    /// The Shopping list without what the meal plan put there: plan-made lines, and the reasons
    /// ("For Tuesday's dinner") that name a meal. Those stay on this device (`planned == true`
    /// returns only the plan-made lines).
    private static func listLines(in data: Data, planned: Bool) throws -> Data {
        guard let lines = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw CocoaError(.coderInvalidValue)
        }
        let kept = lines.filter { (($0["catalogId"] as? String)?.hasPrefix(plannedLinePrefix) ?? false) == planned }
        let shared = planned ? kept : kept.map { line in
            var line = line
            line["reason"] = nil
            return line
        }
        return try JSONSerialization.data(withJSONObject: shared)
    }

    static func apply(_ values: [String: Data]) throws {
        // Validate all payloads before modifying any local store.
        var scalars: [String: Any] = [:]
        for key in scalarKeys {
            if let data = values[key] {
                scalars[key] = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
            }
        }
        var lists: [String: Data] = [:]
        for key in listKeys { lists[key] = try SyncSnapshotCodec.join(values, prefix: key) }
        // Inbound rows replace only the shareable part of the grocery list:
        // drop any planned rows from older builds and keep local planned rows.
        if let inbound = lists[groceryKey] {
            let shared = try JSONSerialization.jsonObject(with: try groceryRows(in: inbound, planned: false)) as? [Any] ?? []
            let localPlanned = UserDefaults.standard.data(forKey: groceryKey)
                .flatMap { try? groceryRows(in: $0, planned: true) }
                .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [Any] } ?? []
            lists[groceryKey] = try JSONSerialization.data(withJSONObject: shared + localPlanned, options: [.sortedKeys])
        }
        // Inbound lines replace the shared part of the Shopping list; plan-made lines stay.
        if let inbound = lists[cartKey] {
            let local = UserDefaults.standard.data(forKey: cartKey)
                .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [[String: Any]] } ?? []
            // Reasons never leave the device: keep this device's own for the lines it already had.
            let reasons = Dictionary(local.compactMap { line in
                (line["id"] as? String).flatMap { id in (line["reason"] as? String).map { (id, $0) } }
            }, uniquingKeysWith: { first, _ in first })
            let shared = (try JSONSerialization.jsonObject(with: try listLines(in: inbound, planned: false)) as? [[String: Any]] ?? [])
                .map { line -> [String: Any] in
                    var line = line
                    if let id = line["id"] as? String, let reason = reasons[id] { line["reason"] = reason }
                    return line
                }
            let localPlanned = local.filter { (($0["catalogId"] as? String)?.hasPrefix(plannedLinePrefix) ?? false) }
            lists[cartKey] = try JSONSerialization.data(withJSONObject: shared + localPlanned, options: [.sortedKeys])
        }
        if let data = lists["shoppingCart_v1"] { _ = try JSONDecoder().decode([CartItem].self, from: data) }
        if let data = lists["groceryList"] { _ = try JSONDecoder().decode([GroceryItem].self, from: data) }
        for key in scalarKeys {
            if let value = scalars[key] { UserDefaults.standard.set(value, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }
        for (key, data) in lists { UserDefaults.standard.set(data, forKey: key) }
        ShoppingCartService.shared.reloadFromStorage()
        StockStore.shared.reload()
        FoodLogStore.shared.reload()
        AppState.shared.reloadStoredData()
        NotificationCenter.default.post(name: .personalDataDidChange, object: nil)
        NotificationCenter.default.post(name: .groceryListDidChange, object: nil)
        NotificationCenter.default.post(name: .mealPlanDidUpdate, object: nil)
        // The cart and stock just changed under the plan: rebuild it.
        NotificationCenter.default.post(name: .planInputsDidChange, object: nil)
    }
}
