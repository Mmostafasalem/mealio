import UserNotifications
import XCTest
@testable import smartmarket

/// The features chosen in onboarding ("What do you want Nourlo for?") and
/// Profile › Features: storage, defaults for earlier users, and what each
/// choice shows (tabs, quick actions, onboarding steps, quests, guide).
@MainActor
final class FeatureChoiceTests: XCTestCase {

    private var defaults: UserDefaults!
    private let suite = "FeatureChoiceTests"

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    // MARK: Storage and migration

    func testStorageKeyIsVersioned() {
        XCTAssertEqual(Constants.Storage.enabledFeatures, "enabledFeatures_v1")
    }

    func testNothingStoredMeansEveryFeature() {
        // People who finished onboarding before the choice existed have no key: no change for them.
        XCTAssertNil(defaults.string(forKey: Constants.Storage.enabledFeatures))
        XCTAssertEqual(AppFeature.load(from: defaults), AppFeature.all)
    }

    func testUnreadableOrEmptyValueMeansEveryFeature() {
        XCTAssertEqual(AppFeature.decode(""), AppFeature.all)
        XCTAssertEqual(AppFeature.decode("nonsense,more"), AppFeature.all)
        XCTAssertEqual(AppFeature.decode(nil), AppFeature.all)
    }

    func testSaveAndLoadRoundTrip() {
        AppFeature.save([.workouts, .tracking], to: defaults)
        XCTAssertEqual(defaults.string(forKey: Constants.Storage.enabledFeatures), "tracking,workouts")
        XCTAssertEqual(AppFeature.load(from: defaults), [.tracking, .workouts])
    }

    func testUnknownNamesAreIgnored() {
        XCTAssertEqual(AppFeature.decode("workouts, flying"), [.workouts])
    }

    func testEmptyChoiceIsNeverSaved() {
        AppFeature.save([.meals], to: defaults)
        AppFeature.save([], to: defaults)
        XCTAssertEqual(AppFeature.load(from: defaults), [.meals])
    }

    func testAppStateKeepsAtLeastOneFeature() {
        let saved = UserDefaults.standard.string(forKey: Constants.Storage.enabledFeatures)
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: Constants.Storage.enabledFeatures) }
            else { UserDefaults.standard.removeObject(forKey: Constants.Storage.enabledFeatures) }
            AppState.shared.reloadStoredData()
        }
        let state = AppState.shared
        state.setEnabledFeatures([.workouts])
        XCTAssertEqual(state.enabledFeatures, [.workouts])
        XCTAssertEqual(AppFeature.load(), [.workouts])
        state.setFeature(.workouts, enabled: false)
        XCTAssertEqual(state.enabledFeatures, [.workouts], "the last feature stays on")
        state.setFeature(.meals, enabled: true)
        XCTAssertEqual(state.enabledFeatures, [.workouts, .meals])
        XCTAssertTrue(state.isEnabled(.meals))
        XCTAssertFalse(state.isEnabled(.tracking))
    }

    func testFinishingOnboardingSavesTheChoice() {
        let domain = Bundle.main.bundleIdentifier ?? "com.mostafa.mealio"
        let saved = UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
        let profile = KeychainHelper.load(key: Constants.Storage.userProfile)
        let bmr = KeychainHelper.load(key: Constants.Storage.bmrResponse)
        defer {
            AppState.shared.agentLoop.stop()
            UserDefaults.standard.setPersistentDomain(saved, forName: domain)
            if let profile { KeychainHelper.save(profile, key: Constants.Storage.userProfile) }
            else { KeychainHelper.delete(key: Constants.Storage.userProfile) }
            if let bmr { KeychainHelper.save(bmr, key: Constants.Storage.bmrResponse) }
            else { KeychainHelper.delete(key: Constants.Storage.bmrResponse) }
            AppState.shared.reloadStoredData()
        }
        let vm = OnboardingViewModel()
        vm.offersAI = false
        XCTAssertEqual(vm.features, AppFeature.all, "every feature starts on")
        vm.toggleFeature(.tracking)
        vm.toggleFeature(.meals)
        vm.toggleFeature(.groceries)
        XCTAssertEqual(vm.features, [.workouts])
        vm.finish()
        XCTAssertEqual(AppState.shared.enabledFeatures, [.workouts])
        XCTAssertEqual(UserDefaults.standard.string(forKey: Constants.Storage.enabledFeatures), "workouts")
    }

    // MARK: Tabs

    func testEveryFeatureKeepsTodaysTabBar() {
        XCTAssertEqual(FeatureLayout.tabs(for: AppFeature.all), [.home, .meals, .shop, .train])
        XCTAssertEqual(FeatureLayout.tabs(for: AppFeature.all).map(\.name), ["Home", "Meals", "Shop", "Train"])
    }

    func testWorkoutsOnlyShowsHomeAndTrain() {
        XCTAssertEqual(FeatureLayout.tabs(for: [.workouts]), [.home, .train])
    }

    func testTrackingOnlyShowsHomeAlone() {
        XCTAssertEqual(FeatureLayout.tabs(for: [.tracking]), [.home])
    }

    func testTabsForOtherChoices() {
        XCTAssertEqual(FeatureLayout.tabs(for: [.meals, .groceries]), [.home, .meals, .shop])
        XCTAssertEqual(FeatureLayout.tabs(for: [.groceries, .tracking]), [.home, .shop])
        XCTAssertEqual(FeatureLayout.tabs(for: [.meals, .workouts]), [.home, .meals, .train])
    }

    func testTabTagsStayFixed() {
        XCTAssertEqual(AppTab.home.rawValue, 0)
        XCTAssertEqual(AppTab.meals.rawValue, 1)
        XCTAssertEqual(AppTab.shop.rawValue, 2)
        XCTAssertEqual(AppTab.train.rawValue, 3)
        XCTAssertEqual(AppTab.allCases.count, 4, "quick actions is the bowl button beside the bar, not a tab")
    }

    // MARK: Quick actions

    func testEveryFeatureKeepsAllQuickActions() {
        // One Nourlo menu (UX review N09): voice, chat and page help first, then the shortcuts.
        XCTAssertEqual(FeatureLayout.quickActionIDs(for: AppFeature.all),
                       ["voice", "chat", "pageHelp", "profile", "logFood", "groceries", "stock"])
    }

    func testQuickActionsFollowTheChoice() {
        XCTAssertEqual(FeatureLayout.quickActionIDs(for: [.workouts]), ["voice", "chat", "pageHelp", "profile"])
        XCTAssertEqual(FeatureLayout.quickActionIDs(for: [.meals]), ["chat", "pageHelp", "profile", "stock"])
        XCTAssertEqual(FeatureLayout.quickActionIDs(for: [.tracking]), ["voice", "chat", "pageHelp", "profile", "logFood"])
        XCTAssertEqual(FeatureLayout.quickActionIDs(for: [.groceries]), ["voice", "chat", "pageHelp", "profile", "groceries", "stock"])
    }

    func testNourloMenuOffersNoDestinationTwice() {
        for size in 1...AppFeature.allCases.count {
            for features in combinations(AppFeature.allCases, size) {
                let ids = FeatureLayout.quickActionIDs(for: Set(features))
                XCTAssertEqual(ids.count, Set(ids).count, "\(features)")
                // A tab is never a pill too (Profile is, on purpose: the owner wants it from Nourlo).
                XCTAssertTrue(Set(ids).isDisjoint(with: ["meals", "train", "cart", "mealPhoto", "addRecipe"]), "\(features)")
                XCTAssertTrue(ids.contains("profile"), "Profile is always in Nourlo's menu")
                XCTAssertEqual(Array(ids.prefix(while: FeatureLayout.nourloMenuFirst.contains)),
                               FeatureLayout.nourloMenuFirst.filter(ids.contains), "the first pills lead")
            }
        }
    }

    private func combinations(_ all: [AppFeature], _ size: Int) -> [[AppFeature]] {
        guard size > 0 else { return [[]] }
        guard let first = all.first else { return [] }
        let rest = Array(all.dropFirst())
        return combinations(rest, size - 1).map { [first] + $0 } + combinations(rest, size)
    }

    func testLinksAndActionsNameTheirFeature() {
        XCTAssertNil(FeatureLayout.feature(for: NourloLink.home))
        XCTAssertEqual(FeatureLayout.feature(for: NourloLink.logFood), .tracking)
        XCTAssertEqual(FeatureLayout.feature(for: NourloLink.scan), .tracking)
        XCTAssertEqual(FeatureLayout.feature(for: NourloLink.meals), .meals)
        XCTAssertEqual(FeatureLayout.feature(for: NourloLink.groceries), .groceries)
        XCTAssertEqual(FeatureLayout.feature(for: NourloLink.train), .workouts)
        XCTAssertEqual(FeatureLayout.feature(for: MealioQuickAction.cart), .groceries)
        XCTAssertNil(FeatureLayout.feature(for: MealioQuickAction.profile))
    }

    func testStockStaysWithMealsOrGroceries() {
        XCTAssertTrue(FeatureLayout.showsStock([.meals]), "meal planning uses the stock, so it stays reachable")
        XCTAssertTrue(FeatureLayout.showsStock([.groceries]))
        XCTAssertFalse(FeatureLayout.showsStock([.tracking, .workouts]))
    }

    // MARK: Onboarding steps

    func testEveryFeatureAsksElevenQuestions() {
        let vm = OnboardingViewModel()
        vm.offersAI = false
        XCTAssertEqual(vm.steps, [.name, .features, .height, .weight, .activity, .goal, .diet, .likes, .favorites, .week, .alerts])
        XCTAssertEqual(vm.totalSteps, 11)
        XCTAssertEqual(vm.number(of: .name), 1)
        XCTAssertEqual(vm.number(of: .features), 2)
        XCTAssertEqual(vm.number(of: .likes), 8, "what you like comes right after the diet")
        XCTAssertEqual(vm.step(after: .diet), .likes)
        XCTAssertEqual(vm.step(after: .likes), .favorites)
        XCTAssertEqual(vm.number(of: .favorites), 9)
        XCTAssertEqual(vm.step(after: .favorites), .week)
        XCTAssertNil(vm.step(after: .alerts), "reminders and Health always end onboarding")
    }

    func testPaceSharesTheGoalsNumber() {
        let vm = OnboardingViewModel()
        vm.offersAI = false
        vm.weightGoal = .lose
        XCTAssertEqual(vm.steps, [.name, .features, .height, .weight, .activity, .goal, .pace, .diet, .likes, .favorites, .week, .alerts])
        XCTAssertEqual(vm.totalSteps, 11)
        XCTAssertEqual(vm.number(of: .pace), vm.number(of: .goal))
        XCTAssertEqual(vm.step(after: .goal), .pace)
        XCTAssertEqual(vm.step(after: .pace), .diet)
    }

    func testWorkoutsOnlySkipsFoodQuestions() {
        // Body stats and the goal still matter: calorie estimates and Train's focus.
        XCTAssertEqual(FeatureLayout.onboardingSteps(for: [.workouts], losingWeight: true),
                       [.name, .features, .height, .weight, .activity, .goal, .alerts])
        let vm = OnboardingViewModel()
        vm.offersAI = false
        vm.features = [.workouts]
        XCTAssertEqual(vm.step(after: .goal), .alerts)
        XCTAssertEqual(vm.totalSteps, 7)
    }

    func testGroceriesOnlySkipsBodyQuestions() {
        XCTAssertEqual(FeatureLayout.onboardingSteps(for: [.groceries], losingWeight: false),
                       [.name, .features, .diet, .likes, .favorites, .week, .alerts])
    }

    func testTrackingOnlySkipsFavourites() {
        XCTAssertEqual(FeatureLayout.onboardingSteps(for: [.tracking], losingWeight: true),
                       [.name, .features, .height, .weight, .activity, .goal, .pace, .diet, .week, .alerts])
    }

    func testMealsKeepsFavourites() {
        XCTAssertEqual(FeatureLayout.onboardingSteps(for: [.meals], losingWeight: false),
                       [.name, .features, .height, .weight, .activity, .goal, .diet, .likes, .favorites, .week, .alerts])
    }

    func testRemindersFollowTheChoice() {
        XCTAssertTrue(FeatureLayout.offersReminder(.workout, [.workouts]))
        XCTAssertFalse(FeatureLayout.offersReminder(.breakfast, [.workouts]))
        XCTAssertTrue(FeatureLayout.offersReminder(.breakfast, [.tracking]))
        XCTAssertFalse(FeatureLayout.offersReminder(.workout, [.tracking, .meals]))
    }

    func testNoFeatureCannotContinue() {
        let vm = OnboardingViewModel()
        vm.offersAI = false
        AppFeature.allCases.forEach(vm.toggleFeature)
        XCTAssertTrue(vm.features.isEmpty)
        XCTAssertFalse(vm.canContinueFromFeatures)
    }

    // MARK: Quests and guide

    func testQuestsFollowTheChoice() {
        var inputs = LoopFixture.inputs(cartHasItems: true, hasStock: true)
        XCTAssertTrue(DailyLoop.available(day: LoopFixture.day(), inputs).contains(.logAny))

        inputs.features = [.workouts]
        let workoutsOnly = DailyLoop.available(day: LoopFixture.day(), inputs)
        XCTAssertEqual(Set(workoutsOnly), [.workout, .anyWorkout], "workout quests every day without tracking")
        XCTAssertTrue(DailyLoop.pickQuests(for: LoopFixture.day(), inputs).allSatisfy { [.workout, .anyWorkout].contains($0) })

        inputs.features = [.tracking]
        let trackingOnly = DailyLoop.available(day: LoopFixture.day(), inputs)
        XCTAssertFalse(trackingOnly.contains(.budget))
        XCTAssertFalse(trackingOnly.contains(.fromStock))
        XCTAssertFalse(trackingOnly.contains(.workout))
    }

    func testTodaysPickIsRedoneWhenItsFeatureIsTurnedOff() {
        let day = LoopFixture.day()
        var inputs = LoopFixture.inputs(ledger: [.questsChosen(day, [.logAny, .workout, .budget])])
        // A pick saved with the old budget quest is redone (UX review N15).
        XCTAssertNil(DailyLoop.chosenQuests(day: day, inputs))
        inputs.ledger = [.questsChosen(day, [.logAny, .workout, .protein])]
        XCTAssertEqual(DailyLoop.chosenQuests(day: day, inputs), [.logAny, .workout, .protein])
        inputs.features = [.tracking]
        XCTAssertNil(DailyLoop.chosenQuests(day: day, inputs))
        XCTAssertTrue(DailyLoop.quests(for: day, inputs).allSatisfy { FeatureLayout.allows($0.id, [.tracking]) })
    }

    func testQuickActionPillsFollowTheChoice() {
        let all = QuickActionsMenu.items(for: AppFeature.all, offersChat: true)
        XCTAssertEqual(all.map(\.id), ["voice", "chat", "pageHelp", "profile", "logFood", "groceries", "stock"])
        let split = QuickActionsMenu.split(all)
        XCTAssertEqual(split.head.map(\.title), ["Log by voice", "Ask Nourlo", "Help with this page", "Profile"])
        XCTAssertEqual(split.rest.map(\.id), ["logFood", "groceries", "stock"], "behind More")
        XCTAssertEqual(QuickActionsMenu.items(for: AppFeature.all, offersChat: false).map(\.id),
                       ["voice", "pageHelp", "profile", "logFood", "groceries", "stock"], "no chat pill while online AI isn't offered")
        XCTAssertEqual(QuickActionsMenu.items(for: [.workouts], offersChat: false).map(\.id), ["voice", "pageHelp", "profile"])
        XCTAssertTrue(QuickActionsMenu.split(QuickActionsMenu.items(for: [.workouts], offersChat: false)).rest.isEmpty,
                      "no More without shortcuts")
        XCTAssertEqual(QuickActionsMenu.items(for: [.meals], offersChat: false).map(\.id), ["pageHelp", "profile", "stock"])
    }
}

@MainActor
final class AccountStepTests: XCTestCase {
    func testAccountStepOnlyWhenOnlineAIIsOffered() {
        let without = FeatureLayout.onboardingSteps(for: AppFeature.all, losingWeight: false)
        XCTAssertFalse(without.contains(.account))
        let with = FeatureLayout.onboardingSteps(for: AppFeature.all, losingWeight: false, offersAI: true)
        XCTAssertEqual(Array(with.suffix(2)), [.account, .alerts], "just before reminders and Health")
    }
}

@MainActor
final class ReminderFeatureTests: XCTestCase {
    func testWorkoutReminderIsNotDueWithoutWorkouts() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "ReminderFeatureTests"))
        defaults.removePersistentDomain(forName: "ReminderFeatureTests")
        AppFeature.save([.tracking], to: defaults)
        defaults.set(true, forKey: "remindersEnabled_v1")
        let store = ReminderStore(scheduler: NoopReminderScheduler(), defaults: defaults)
        let late = Calendar.current.date(bySettingHour: 23, minute: 59, second: 0, of: Date())!
        XCTAssertFalse(store.due(now: late).contains { $0.kind == .workout }, "no workout reminder without Workouts")
    }
}

private final class NoopReminderScheduler: ReminderScheduling {
    func requestAuthorization() async -> Bool { true }
    func isDenied() async -> Bool { false }
    func pendingReminderIdentifiers() async -> [String] { [] }
    func remove(_ identifiers: [String]) {}
    func add(_ request: UNNotificationRequest) {}
}
