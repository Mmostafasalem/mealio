import SwiftUI
import CoreSpotlight
import UserNotifications

@main
struct SmartMarketAgentApp: App {

    /// The app's language, set before anything else is created or reads the locale, so this
    /// launch's numbers and dates are in it too (a switch made in Profile is complete from the
    /// next launch). Declared first: stored properties are set up in order.
    private let languageApplied: Bool = {
        AppLocalization.startUITestingInEnglishUnlessAsked()
        AppLocalization.adoptLanguageChosenInSettings()
        AppLocalization.apply(VoiceLanguage.current)
        return true
    }()

    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @State private var appState = AppState.shared
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(Constants.Storage.appearanceOverride) private var appearanceOverride = ""

    /// nil follows the iPhone setting.
    private var preferredScheme: ColorScheme? {
        switch appearanceOverride {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    /// One curve for every root swap; a short fade under Reduce Motion.
    static var rootTransition: Animation { UIAccessibility.isReduceMotionEnabled ? .reducedFade : .rootSwap }
    private var rootTransition: Animation? { Self.rootTransition }

    /// How a whole screen leaves and arrives: the old one grows a touch as it fades
    /// (as if we pass through it), the new one settles in from slightly smaller.
    private func rootSwap(leavingScale: CGFloat) -> AnyTransition {
        guard !UIAccessibility.isReduceMotionEnabled else { return .opacity }
        return .asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.96)),
                           removal: .opacity.combined(with: .scale(scale: leavingScale)))
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                // A shared floor, so a cross-fade never shows the window behind it.
                Color.surfaceGrouped.ignoresSafeArea()
                if !appState.hasSeenWelcome {
                    WelcomeView {
                        withAnimation(Self.rootTransition) { appState.hasSeenWelcome = true }
                        UserDefaults.standard.set(true, forKey: "hasSeenWelcome")
                    }
                    .transition(rootSwap(leavingScale: 1.08))
                    .zIndex(2)
                } else if appState.isOnboarded {
                    MainTabView()
                        .transition(rootSwap(leavingScale: 1.04))
                        .zIndex(1)
                } else {
                    OnboardingFlow()
                        .transition(rootSwap(leavingScale: 1.04))
                        .zIndex(appState.isOnboarded ? 0 : 1.5)
                }
            }
            .animation(rootTransition, value: appState.isOnboarded)
            .animation(rootTransition, value: appState.hasSeenWelcome)
            .preferredColorScheme(preferredScheme)
            .foregroundStyle(Color.labelPrimary)
            .environment(appState)
            // The language chosen for voice is the app's language too (Profile › Language).
            .appLanguage()
            .tint(Color.brandPrimary)
            // Every spinner is Nourlo's fruit slice, in the theme's colour.
            .progressViewStyle(FruitProgressStyle())
            // The colour theme (Profile › Appearance): SwiftUI views follow it through the
            // observed Color tokens; UIKit's window tint is set here.
            .onChange(of: ThemeStore.shared.theme, initial: true) { ThemeStore.shared.applyWindowTint() }
            // nourlo:// links (widgets) and Spotlight results open screens through the router.
            .onOpenURL { AppRouter.shared.open($0) }
            .onContinueUserActivity(CSSearchableItemActionType) { AppRouter.shared.handle($0) }
            .safeAreaInset(edge: .bottom) {
                if PrivateSyncService.shared.deletionPending {
                    VStack(spacing: 6) {
                        Text(PrivateSyncService.shared.status).font(.footnote)
                        HStack(spacing: 24) {
                            Button("Retry iCloud deletion") { Task { await PrivateSyncService.shared.sync() } }
                                .disabled(PrivateSyncService.shared.isSyncing)
                            // For someone who changed Apple Account or left iCloud: the copy can't be reached from here.
                            Button("Stop trying", role: .destructive) { PrivateSyncService.shared.abandonPendingDeletion() }
                        }
                    }
                    .padding().frame(maxWidth: .infinity).background(.regularMaterial)
                }
            }
            .id(appState.uiIdentity)
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await PrivateSyncService.shared.sync() } }
                // The daily loop: apply savers on open, line up tonight's nudge on leaving.
                if phase == .active { DailyLoopStore.shared.refresh(); appState.recoverProfileIfNeeded() }
                if phase == .background {
                    ReminderStore.shared.scheduleStreakNudges(DailyQuestsSetting.shared.nudgeState(DailyLoopStore.shared.stateForNudge()))
                }
            }
            .task(id: appState.isOnboarded) {
                // Let the screen swap finish before the start-up work begins, so it stays smooth.
                try? await Task.sleep(for: .milliseconds(800))
                SpotlightIndexer.shared.indexIfNeeded()
                // No evening nudge while daily quests are off.
                ReminderStore.shared.streakState = { DailyQuestsSetting.shared.nudgeState(DailyLoopStore.shared.state) }
                // A new week brings new lines to the workout reminder.
                Task { await ReminderStore.shared.reschedule() }
                DailyLoopStore.shared.startObservingCart()
                DailyLoopStore.shared.onTodayKeptChange = {
                    ReminderStore.shared.scheduleStreakNudges(DailyQuestsSetting.shared.nudgeState($0))
                }
                // Whether online AI is switched on, so its entries show only when it can work.
                Task { await AIAccountService.shared.prepare() }
                await PrivateSyncService.shared.start()
                await NotificationService.shared.checkPermission()
                appState.agentLoop.start(appState: appState)
                // Read the offline food catalogue while nothing is happening, instead of on
                // the first Log Food or cart tap (it is a few megabytes of JSON).
                try? await Task.sleep(for: .milliseconds(600))
                await NutritionCatalogService.warmUp()
                // The plan can now carry each meal's foods (macros, "Review and log").
                NotificationCenter.default.post(name: .planInputsDidChange, object: nil)
            }
        }
    }
}

// MARK: - AppDelegate (notification responses)

class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        MotionSettings.prepare()
        // Daily quests: on for people who already had quest progress, off for new installs (UX review N15).
        DailyQuestsSetting.migrate()
        // The Keychain outlives the app: a fresh install starts clean, not signed in as
        // whoever used it before. (An update of an existing install is left alone.)
        let launchedKey = "hasLaunchedBefore_v1"
        if !UserDefaults.standard.bool(forKey: launchedKey) {
            if !UserDefaults.standard.bool(forKey: Constants.Storage.hasCompletedOnboarding),
               UserDefaults.standard.object(forKey: "hasSeenWelcome") == nil,
               UIApplication.shared.isProtectedDataAvailable {
                _ = KeychainHelper.deleteAll()
            }
            UserDefaults.standard.set(true, forKey: launchedKey)
        }
        // UI tests only: start with an empty cart, stock and plan (a launch argument
        // can't do this itself, because it would hide everything the app saves later).
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-NourloUITesting"), args.contains("-NourloEmptyKitchen") {
            for key in ["shoppingCart_v1", Constants.Storage.groceryList, ShoppingCartService.tickedQuantitiesKey,
                        "nourloStock_v1", "cartStockLinks_v1", Constants.Storage.currentMealPlan] {
                UserDefaults.standard.removeObject(forKey: key)
            }
            // The shared stores may already have read the old values: read again.
            ShoppingCartService.shared.reloadFromStorage()
            StockStore.shared.reload()
            AppState.shared.weeklyMealPlan = nil
        }
        UITestSeeds.apply()
        UITestSeeds.seedLegacyList()
        #endif
        // Native navigation titles follow the same adaptive palette as content.
        UINavigationBar.appearance().titleTextAttributes = [.foregroundColor: UIColor(Color.labelPrimary)]
        UINavigationBar.appearance().largeTitleTextAttributes = [.foregroundColor: UIColor(Color.labelPrimary)]
        // Search placeholders in secondary ink: the system grey is 2.5:1 on the dark canvas
        // (UX review contrast table, needs 4.5:1); secondary ink is 5.1:1 light, 7:1 dark.
        UILabel.appearance(whenContainedInInstancesOf: [UISearchTextField.self]).textColor = UIColor(Color.labelSecondary)
        UNUserNotificationCenter.current().delegate = self
        // Apple features. Each is safe to call more than once and degrades
        // gracefully when a capability (Health, App Group) isn't available.
        NourloTips.configure()                  // before any view with a tip appears
        WidgetSync.shared.start()               // keeps widgets and Siri answers current
        WorkoutSession.shared.restore()         // resumes a workout, or logs one finished from the lock screen
        HealthService.shared.start()            // syncs with Apple Health while it's turned on
        NourloIntents.start()                   // the foods Siri knows by name
        return true
    }

    // Called when user acts on a notification (app in foreground OR background)
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        if info["streakNudge"] != nil {
            await MainActor.run { AppRouter.shared.open(.home) }
            return
        }
        // A reminder opens what it reminds about: training, or the food logger.
        if let kind = info["reminder"] as? String {
            await MainActor.run { AppRouter.shared.open(kind == "workout" ? .train : .logFood) }
            return
        }
        guard let foodIdStr  = info["food_id"]       as? String,
              let foodId     = Int(foodIdStr),
              let name       = info["product_name"]   as? String,
              let storeName  = info["store_name"]      as? String
        else { return }

        // discount_price is serialised as NSNumber by UNNotification; cast via NSNumber
        let price    = (info["discount_price"] as? NSNumber)?.doubleValue ?? 0.0
        let quantity = info["quantity"] as? String ?? "1"

        if response.actionIdentifier == NotificationService.actionBuyID {
            await MainActor.run {
                guard AppState.shared.isOnboarded else { return }
                // GroceryStorage is the single source of truth for the grocery list UI.
                // Build a GroceryItem and write directly to it, then notify observers.
                let item = GroceryItem(
                    id: UUID().uuidString,
                    foodId: String(foodId),
                    foodName: name,
                    quantity: quantity,
                    estimatedPrice: price,
                    storeId: info["store_id"] as? String ?? storeName.lowercased(),
                    storeName: storeName,
                    isBought: false
                )
                // The one Shopping list takes it (combined with the same food, never twice).
                ShoppingCartService.shared.absorb([item])
            }
        }
        // Skip = do nothing
    }

    // Show notification even when app is foreground
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        // The rest timer is on screen with its own haptic: its notice is for a locked phone only.
        if [WorkoutModeModel.restNoticeID, WorkoutModeModel.timerNoticeID].contains(notification.request.identifier) { return [] }
        return [.banner, .sound, .badge]
    }
}
