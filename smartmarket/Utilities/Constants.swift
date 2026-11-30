import Foundation

// MARK: - Notification names used across the app
extension Notification.Name {
    static let mealPlanDidUpdate    = Notification.Name("mealPlanDidUpdate")
    static let groceryListDidChange = Notification.Name("groceryListDidChange")
    static let cartDidChange        = Notification.Name("cartDidChange")
    /// Something the meal plan is built from changed that isn't a cart edit (My Stock, the
    /// budget, the meal split): the plan rebuilds, but it doesn't count as shopping.
    static let planInputsDidChange  = Notification.Name("planInputsDidChange")
    /// Ask Home to show Profile (it lives behind the avatar, not in the tab bar).
    static let openProfile          = Notification.Name("openProfile")
    /// Ask the tab bar to show Train (from a workout reminder).
    static let openTrain            = Notification.Name("openTrain")
    /// Ask the tab bar to show Home / Shop (streak nudge, quest rows).
    static let openHome             = Notification.Name("openHome")
    static let openShop             = Notification.Name("openShop")
    /// Shop's switch to "To buy" / "At home" (posted with `openShop`).
    static let openShoppingList     = Notification.Name("openShoppingList")
    static let openAtHome           = Notification.Name("openAtHome")
    /// The bowl in Home's header was tapped: open or close its guide.
    /// Home's microphone button: `MainTabView` shows the voice sheet.
    static let openVoice            = Notification.Name("openVoice")
    /// A voice command asked for a fresh meal plan; Meals builds it.
    static let regenerateMealPlan   = Notification.Name("regenerateMealPlan")
    /// The food logger's "From a photo" button: `MainTabView` shows the photo sheet.
    static let openMealPhoto        = Notification.Name("openMealPhoto")
    static let personalDataDidChange = Notification.Name("personalDataDidChange")
    /// Logged food changed (added, removed, cleared, or logged from stock). Listeners
    /// (Apple Health, widgets) re-read `FoodLogStore.allEntries` and sync the difference.
    static let foodLogDidChange     = Notification.Name("foodLogDidChange")
    /// Completed workouts changed. Listeners re-read `WorkoutStore.completed`.
    static let workoutsDidChange    = Notification.Name("workoutsDidChange")
    /// The person turned a feature on or off (`AppState.enabledFeatures`).
    static let enabledFeaturesDidChange = Notification.Name("enabledFeaturesDidChange")
}

// MARK: - Grocery list persistence (used by AppDelegate, ViewModels, and Views)
enum GroceryStorage {
    static func load() -> [GroceryItem] {
        ResilientStorage.loadArray(GroceryItem.self, key: Constants.Storage.groceryList)
    }

    static func save(_ items: [GroceryItem]) {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: Constants.Storage.groceryList)
    }

    /// Adds item only if no existing entry has the same foodId + storeName combo.
    static func add(_ item: GroceryItem) {
        var list = load()
        guard !list.contains(where: { $0.foodId == item.foodId && $0.storeName == item.storeName }) else { return }
        list.append(item)
        save(list)
    }
}

enum Constants {

    // MARK: - Support
    enum Support {
        static let email = "nourlo.app.support@gmail.com"
        static let mailURL = URL(string: "mailto:nourlo.app.support@gmail.com?subject=Nourlo%20support")!
    }

    // MARK: - API
    enum API {
        /// Base URL of the backend.
        /// Read from the `API_BASE_URL` key in Info.plist so it can be set per
        /// build configuration (via an xcconfig) without touching code.
        static let baseURL: String = infoPlistValue("API_BASE_URL") ?? defaultBaseURL

        /// Fallback used only when `API_BASE_URL` is absent/empty. In DEBUG this
        /// is the local dev server; in release we fall back to the production
        /// HTTPS backend rather than a cleartext localhost URL, so a misconfigured
        /// build can never silently downgrade the connection to HTTP.
        #if DEBUG
        private static let defaultBaseURL = "http://localhost:5000"
        #else
        private static let defaultBaseURL = "https://mealio-backend-d7aa.onrender.com"
        #endif

        /// Shared secret that must match the backend's `APP_API_KEY` env var.
        /// Read from the `API_KEY` key in Info.plist. Empty string disables auth
        /// (dev only — the backend treats a blank key as "open").
        static let appKey: String = infoPlistValue("API_KEY") ?? ""

        /// Reads a non-empty string from the app's Info.plist, or nil.
        private static func infoPlistValue(_ key: String) -> String? {
            guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String,
                  !value.trimmingCharacters(in: .whitespaces).isEmpty
            else { return nil }
            return value
        }

        enum Endpoint {
            static let health           = "/api/health"
            static let products         = "/api/products"
            static let deals            = "/api/deals"
            static let mealPlan         = "/api/meal-plan"
            static let shoppingAdvice   = "/api/shopping-advice"
            static let agentChat        = "/api/agent-chat"
            static let recipe           = "/api/recipe"
            static let foodPhoto        = "/api/food-photo"
            static let workout          = "/api/workout"
        }
    }

    // MARK: - UserDefaults keys
    enum Storage {
        static let hasCompletedOnboarding   = "hasCompletedOnboarding"
        static let userProfile              = "userProfile"
        static let bmrResponse              = "bmrResponse"
        static let favoriteFoodIDs          = "favoriteFoodIDs"
        static let selectedDietaryFilters   = "selectedDietaryFilters"
        static let groceryList              = "groceryList"
        static let groceryDeals             = "groceryDeals"
        static let caloriesConsumedToday    = "caloriesConsumedToday"
        static let loggedMealEntries        = "loggedMealEntries"
        static let currentMealPlan          = "currentMealPlan"
        static let notifiedDealIds          = "notifiedDealIds"
        static let lang                     = "lang"
        /// "" follows the iPhone setting, otherwise "light" or "dark" (set by the pull cord in Profile).
        static let appearanceOverride       = "appearanceOverride_v1"
        /// The colour theme's `AppTheme` raw value (missing = Nourlo Pink); mirrored into the App Group.
        static let appTheme                 = AppTheme.storageKey
        /// "kg" or "lb" — display only; weight is always stored in kg.
        static let weightUnit               = "weightUnit_v1"
        /// "cm" or "ft" — display only; height is always stored in cm.
        static let heightUnit               = "heightUnit_v1"
        /// Version of the calorie-target maths the saved profile was computed with.
        static let targetsVersion           = "targetsVersion"
        /// Comma-separated `AppFeature` raw values chosen in onboarding or Profile.
        /// Missing means every feature (people onboarded before the choice existed).
        static let enabledFeatures          = "enabledFeatures_v1"
    }

    // MARK: - BMR safety floors
    enum Calories {
        static let minimumFemale: Int = 1200
        static let minimumMale: Int   = 1500
        static let minimumOther: Int  = 1200
        /// Below this age no weight-loss deficit is ever applied.
        static let adultAge: Int      = 18
        /// Daily surplus for "gain weight" (lean bulk).
        static let gainSurplus: Int   = 300
    }

    // MARK: - Onboarding limits
    enum Onboarding {
        static let minimumFavorites = 5
        static let minimumAge = 13
        static let maximumAge = 100
    }
}
