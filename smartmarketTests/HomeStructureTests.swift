import XCTest
@testable import smartmarket

/// UX review N07, N15, N21: Home shows what to do next, and quests are optional.
@MainActor
final class HomeStructureTests: XCTestCase {

    // MARK: Home rows for every mix of features

    func testHomeRowsForEveryMixOfFeatures() {
        typealias R = FeatureLayout.HomeRow
        XCTAssertEqual(FeatureLayout.homeRows(AppFeature.all, questsOn: false),
                       [.calories, .nextMeal, .groceryLine, .workoutLine, .todaysLog])
        XCTAssertEqual(FeatureLayout.homeRows(AppFeature.all, questsOn: true),
                       [.calories, .nextMeal, .groceryLine, .quests, .todaysLog], "quests take the optional line")
        // Tracking off: the next meal leads.
        XCTAssertEqual(FeatureLayout.homeRows([.meals, .groceries, .workouts], questsOn: false),
                       [.nextMeal, .groceryLine, .workoutLine])
        // Meals off too: the groceries lead, as their full card.
        XCTAssertEqual(FeatureLayout.homeRows([.groceries, .workouts], questsOn: false), [.groceryCard, .workoutLine])
        // Only workouts: today's training leads.
        XCTAssertEqual(FeatureLayout.homeRows([.workouts], questsOn: false), [.workoutCard, .activity])
        XCTAssertEqual(FeatureLayout.homeRows([.workouts], questsOn: true), [.workoutCard, .quests])
        // Meals or groceries alone have no quests to show.
        XCTAssertEqual(FeatureLayout.homeRows([.meals], questsOn: true), [.nextMeal, .activity])
        XCTAssertEqual(FeatureLayout.homeRows([.groceries], questsOn: true), [.groceryCard, .activity])

        // Every mix: one lead at most, no row twice, and never more than one optional line.
        let all = AppFeature.allCases
        for mask in 1..<(1 << all.count) {
            let features = Set(all.enumerated().filter { mask & (1 << $0.offset) != 0 }.map(\.element))
            for questsOn in [false, true] {
                let rows = FeatureLayout.homeRows(features, questsOn: questsOn)
                XCTAssertEqual(Set(rows).count, rows.count, "\(features)")
                let optional = rows.filter { [R.quests, .workoutLine, .activity].contains($0) }
                XCTAssertEqual(optional.count, 1, "\(features) \(questsOn)")
                XCTAssertFalse(rows.contains(.groceryLine) && rows.contains(.groceryCard))
                XCTAssertFalse(rows.contains(.workoutLine) && rows.contains(.workoutCard))
                XCTAssertEqual(rows.contains(.calories), features.contains(.tracking))
                XCTAssertEqual(rows.contains(.nextMeal), features.contains(.meals))
            }
        }
    }

    // MARK: Next meal

    private func entry(_ name: String) -> MealEntry {
        MealEntry(id: name, foodName: name, portionG: 300, calories: 500, proteinG: 0, carbsG: 0, fatG: 0, notes: nil)
    }

    private var plan: MealPlan {
        MealPlan(id: "p", date: Date(), breakfast: [entry("Oats")], lunch: [entry("Chicken plate")],
                 dinner: [entry("Salmon plate")], snacks: [entry("Apple")], totalCalories: 2000,
                 totalProteinG: 0, totalCarbsG: 0, totalFatG: 0, agentNotes: "")
    }

    private func at(_ hour: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date())!
    }

    func testNextMealFollowsTheClockAndSkipsLoggedMeals() {
        XCTAssertEqual(NextMeal.pick(plan: plan, now: at(8), logged: [])?.entry.foodName, "Oats")
        XCTAssertEqual(NextMeal.pick(plan: plan, now: at(8), logged: [.breakfast])?.entry.foodName, "Chicken plate")
        XCTAssertEqual(NextMeal.pick(plan: plan, now: at(16), logged: [])?.slot, .snack)
        XCTAssertEqual(NextMeal.pick(plan: plan, now: at(19), logged: [])?.slot, .dinner)
        XCTAssertNil(NextMeal.pick(plan: plan, now: at(19), logged: [.dinner]), "the day's plan is done")
        XCTAssertNil(NextMeal.pick(plan: nil, now: at(8), logged: []))
    }

    // MARK: Daily quests switch

    private func freshDefaults() -> UserDefaults {
        let suite = "HomeStructureTests-\(UUID().uuidString)"
        return UserDefaults(suiteName: suite)!
    }

    func testQuestsAreOffForNewPeople() {
        let defaults = freshDefaults()
        XCTAssertFalse(DailyQuestsSetting(defaults: defaults).isOn)
        // Progress made later doesn't flip the decision.
        defaults.set(try? JSONEncoder().encode([LoopEvent.questDone(LoopFixture.day(), .logAny)]), forKey: DailyLoopStore.key)
        DailyQuestsSetting.migrate(defaults: defaults)
        XCTAssertFalse(DailyQuestsSetting(defaults: defaults).isOn)
    }

    func testQuestsStayOnForPeopleWithProgress() {
        let defaults = freshDefaults()
        defaults.set(try? JSONEncoder().encode([LoopEvent.loopStarted(LoopFixture.day(-5)),
                                                LoopEvent.questDone(LoopFixture.day(-3), .breakfast)]),
                     forKey: DailyLoopStore.key)
        DailyQuestsSetting.migrate(defaults: defaults)
        DailyQuestsSetting.migrate(defaults: defaults) // safe twice
        let setting = DailyQuestsSetting(defaults: defaults)
        XCTAssertTrue(setting.isOn)
        setting.set(false)
        XCTAssertFalse(DailyQuestsSetting(defaults: defaults).isOn, "the person's choice is kept")
    }

    func testAStartedLoopWithoutAFinishedQuestIsNotProgress() {
        let defaults = freshDefaults()
        defaults.set(try? JSONEncoder().encode([LoopEvent.loopStarted(LoopFixture.day(-5))]), forKey: DailyLoopStore.key)
        XCTAssertFalse(DailyQuestsSetting(defaults: defaults).isOn)
    }

    func testNoNudgeWhileQuestsAreOff() {
        let setting = DailyQuestsSetting(defaults: freshDefaults())
        XCTAssertEqual(setting.nudgeState(LoopState(streak: 6)), LoopState())
        setting.set(true)
        XCTAssertEqual(setting.nudgeState(LoopState(streak: 6)).streak, 6)
    }

    // MARK: Days this week instead of a streak

    func testDaysThisWeekCountsOnlyDaysThatCounted() {
        let state = LoopState(week: [.kept, .open, .saved, .today(kept: true), .future, .future, .future])
        XCTAssertEqual(state.daysThisWeek, 2)
        XCTAssertEqual(LoopState(week: [.open, .open, .today(kept: false)]).daysThisWeek, 0)
        XCTAssertEqual(DailyQuestCard.daysThisWeekText(2), "2 days this week")
        XCTAssertEqual(DailyQuestCard.daysThisWeekText(1), "1 day this week")
    }

    func testGroceryLineWording() {
        let empty = GroceryLine.detail(total: 0, budget: 60, isEmpty: true)
        XCTAssertTrue(empty.hasPrefix("Nothing on your list"), empty)
        XCTAssertTrue(GroceryLine.detail(total: 20, budget: 60, isEmpty: false).hasSuffix("left"))
        XCTAssertTrue(GroceryLine.detail(total: 70, budget: 60, isEmpty: false).hasSuffix("over"))
    }
}
