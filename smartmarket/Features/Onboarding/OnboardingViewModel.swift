import SwiftUI
import Observation

/// Single shared view model for the entire onboarding flow.
@Observable
final class OnboardingViewModel {

    // MARK: - Navigation
    var path: [OnboardingStep] = []

    // MARK: - Features (what Nourlo is for); all on until the person changes them
    var features: Set<AppFeature> = AppFeature.all

    func toggleFeature(_ feature: AppFeature) {
        if features.contains(feature) { features.remove(feature) } else { features.insert(feature) }
    }

    var canContinueFromFeatures: Bool { !features.isEmpty }

    /// Whether the online AI account step is shown; nil asks the account service
    /// (tests set it so the screen count doesn't depend on the server).
    var offersAI: Bool? = nil

    /// The screens these features need, in order (`pace` only when losing weight).
    var steps: [OnboardingStep] {
        FeatureLayout.onboardingSteps(for: features, losingWeight: weightGoal == .lose,
                                      offersAI: offersAI ?? AIAccountService.shared.offersOnlineAI)
    }

    /// The screen after `step`, or nil when `step` is the last one.
    func step(after step: OnboardingStep) -> OnboardingStep? {
        let steps = steps
        guard let index = steps.firstIndex(of: step) else {
            // A screen these features don't use: the next one that is used.
            return steps.first { $0.rawValue > step.rawValue }
        }
        return steps.indices.contains(index + 1) ? steps[index + 1] : nil
    }

    /// Screens counted in "3 / 8". `pace` shares the goal's number.
    var totalSteps: Int { steps.filter { $0 != .pace }.count }

    /// 1-based number shown for `step`.
    func number(of step: OnboardingStep) -> Int {
        let counted = steps.filter { $0 != .pace }
        let key: OnboardingStep = step == .pace ? .goal : step
        return (counted.firstIndex(of: key) ?? max(counted.count - 1, 0)) + 1
    }

    func progress(of step: OnboardingStep) -> CGFloat {
        CGFloat(number(of: step)) / CGFloat(max(totalSteps, 1))
    }

    // MARK: - Step 1: Body stats
    var firstName: String        = ""
    var lastName: String         = ""
    var weight: Double           = 70.0
    var height: Double           = 170.0
    /// Only a working value until the person types their age on About you (the box
    /// starts empty and Next waits for it, so 25 is never saved as theirs; UX review N19).
    var age: Int                 = 25
    /// Whether the person gave their age on About you.
    var ageEntered = false
    var gender: Gender           = .male
    var activityLevel: ActivityLevel = .moderatelyActive

    // MARK: - Step 2: Goal
    var weightGoal: WeightGoal = .maintain
    var lossPace: LossPace     = .medium

    // MARK: - Step 3: Dietary preferences
    var selectedPreferences: Set<DietaryPreference> = []

    // MARK: - What the person likes to eat (`FoodLikes`)
    /// The chips chosen on "What do you like to eat?".
    private(set) var selectedLikes: Set<String> = []
    /// The chips these diets leave.
    private(set) var offeredLikes: [FoodLike] = FoodLikes.offered(diets: [])
    /// Set once the person changes a chip; until then a new diet or goal resets the defaults.
    private(set) var likesEdited = false
    @ObservationIgnored private var likesFor: String?

    /// Called when "What do you like to eat?" opens: shows the chips the diet leaves, with
    /// sensible ones already on (again when the diet or goal changed and nothing was edited).
    func prepareLikes() {
        let key = selectedPreferences.map(\.rawValue).sorted().joined(separator: ",") + "|" + weightGoal.rawValue
        offeredLikes = FoodLikes.offered(diets: selectedPreferences)
        let offered = Set(offeredLikes.map(\.id))
        if likesFor != key {
            likesFor = key
            if !likesEdited { selectedLikes = FoodLikes.defaults(diets: selectedPreferences, goal: weightGoal) }
        }
        selectedLikes.formIntersection(offered)
    }

    func toggleLike(_ like: FoodLike) {
        likesEdited = true
        if selectedLikes.contains(like.id) { selectedLikes.remove(like.id) } else { selectedLikes.insert(like.id) }
    }

    func setLikes(_ ids: Set<String>) {
        likesEdited = true
        selectedLikes = ids.intersection(Set(offeredLikes.map(\.id)))
    }

    /// "Select all", or clears them when they are all on.
    func toggleAllLikes() {
        let every = Set(offeredLikes.map(\.id))
        setLikes(selectedLikes == every ? [] : every)
    }

    func surpriseLikes() { setLikes(FoodLikes.surprise(diets: selectedPreferences)) }

    var allLikesSelected: Bool { !offeredLikes.isEmpty && selectedLikes.count == offeredLikes.count }

    /// How many foods the chosen chips would put on the list.
    var likedFoodCount: Int {
        FoodChoices.starterList(diets: selectedPreferences, goal: weightGoal, likes: selectedLikes).count
    }

    // MARK: - Step 4: Favorite foods (static catalog, no network required)
    /// "Edit list" was tapped: search and the sections are shown.
    var editingFoods = false
    /// "Show anyway": foods the diet hides are listed too, marked.
    var showsHiddenFoods = false { didSet { if oldValue != showsHiddenFoods { rebuildSections() } } }
    /// Foods added although the diet hides them (saved as `DietExceptions`).
    private(set) var dietExceptions: Set<String> = []
    /// What the diet took out of the picker.
    private(set) var hiddenFoods = HiddenFoods(sections: [], items: [])
    @ObservationIgnored private var hiddenIDs: Set<String> = []
    var favoriteFoodIDs: Set<String> = []
    /// Foods starred as the ones bought most (a subset of the picked foods).
    var starredFoodIDs: Set<String> = []
    /// The ready-made list the screen opened with (`FoodChoices.starterList`), in order;
    /// foods taken off it stay shown, unpicked, so they can be put back.
    private(set) var suggestedFoods: [CatalogItem] = []
    /// Set once the person changes the list; until then a new diet or goal rebuilds it.
    private(set) var favoritesEdited = false
    @ObservationIgnored private var suggestedFor: String?
    var selectedCategory: CatalogCategory? = nil   // nil = show all
    var foodSearchQuery: String = "" {
        didSet { scheduleFilter() }
    }
    private(set) var filteredItems: [CatalogItem] = CatalogItem.all
    @ObservationIgnored private var filterTask: Task<Void, Never>?

    // MARK: - Live computed values (local Mifflin-St Jeor; no network)
    // The same calculation `finish()` saves, so the number shown is the one saved.
    func liveTargets(goal: WeightGoal? = nil, pace: LossPace? = nil) -> BMRCalculator.Targets {
        BMRCalculator.targets(weight: weight, height: height, age: age, gender: gender,
                              activityLevel: activityLevel, goal: goal ?? weightGoal, pace: pace ?? lossPace)
    }

    var liveBMR: Int { Int(liveTargets().bmr.rounded()) }

    var liveTDEE: Int { Int(liveTargets().tdee.rounded()) }

    var liveDailyGoal: Int { liveTargets().dailyGoal }

    /// Under-18s are offered maintain or gain only.
    var allowsWeightLoss: Bool { BMRCalculator.allowsWeightLoss(age: age) }

    var availableGoals: [WeightGoal] {
        allowsWeightLoss ? WeightGoal.allCases : WeightGoal.allCases.filter { $0 != .lose }
    }

    /// Moves a weight-loss goal to maintain when the age no longer allows it.
    func normalizeGoalForAge() {
        weightGoal = BMRCalculator.effectiveGoal(weightGoal, age: age)
    }

    /// The deficit a pace will actually apply, after the safety floor.
    func effectiveDeficit(for pace: LossPace) -> Int {
        BMRCalculator.effectiveDeficit(tdee: liveTargets().tdee, pace: pace, gender: gender, age: age)
    }

    func isCappedBySafetyFloor(_ pace: LossPace) -> Bool {
        BMRCalculator.isCappedBySafetyFloor(tdee: liveTargets().tdee, pace: pace, gender: gender, age: age)
    }

    /// The selected pace is limited by the minimum safe calories.
    var isBelowSafeFloor: Bool { weightGoal == .lose && isCappedBySafetyFloor(lossPace) }

    // MARK: - Catalog filtering (synchronous — catalog is static)

    func applyFilter(category: CatalogCategory?) {
        selectedCategory = category
        scheduleFilter()
    }

    private func scheduleFilter() {
        filterTask?.cancel()
        filterTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 100_000_000)
            guard !Task.isCancelled else { return }
            let q    = foodSearchQuery.lowercased()
            var base = showsHiddenFoods ? CatalogItem.all : offeredItems
            if let cat = selectedCategory { base = base.filter { $0.category == cat } }
            if !q.isEmpty { base = CatalogSearch.filter(base, query: q) }
            filteredItems = base
        }
    }

    // MARK: - What the diet allows, and the ready-made list

    /// Every food the chosen diet allows; nothing else is offered (set by `prepareFavorites`).
    private(set) var offeredItems: [CatalogItem] = CatalogItem.all

    /// The sections that still hold a food for this diet.
    private(set) var foodSections: [FoodSection] = FoodChoices.sections(diets: [])

    /// Called when "Pick your foods" opens: starts the list from the diet and goal (again
    /// when they changed and the person hasn't edited it yet), and drops foods the diet
    /// now rules out.
    func prepareFavorites() {
        // The screen can be reached without the likes screen (a jump in a test): its defaults apply.
        if steps.contains(.likes), likesFor == nil { prepareLikes() }
        let likes: Set<String>? = steps.contains(.likes) ? selectedLikes : nil
        let key = selectedPreferences.map(\.rawValue).sorted().joined(separator: ",") + "|" + weightGoal.rawValue
            + "|" + (likes.map { $0.sorted().joined(separator: ",") } ?? "-")
        offeredItems = FoodChoices.offeredItems(diets: selectedPreferences)
        hiddenFoods = FoodChoices.hidden(diets: selectedPreferences)
        hiddenIDs = Set(hiddenFoods.items.map(\.id))
        if hiddenFoods.isEmpty { showsHiddenFoods = false }
        rebuildSections()
        let offered = Set(offeredItems.map(\.id))
        // A food added on purpose stays; one the diet hid since then goes.
        dietExceptions.formIntersection(favoriteFoodIDs.intersection(hiddenIDs))
        favoriteFoodIDs.formIntersection(offered.union(dietExceptions))
        starredFoodIDs.formIntersection(favoriteFoodIDs)
        if suggestedFor != key {
            suggestedFor = key
            suggestedFoods = FoodChoices.starterList(diets: selectedPreferences, goal: weightGoal, likes: likes)
            if !favoritesEdited { favoriteFoodIDs = Set(suggestedFoods.map(\.id)); starredFoodIDs = [] }
        }
        suggestedFoods = suggestedFoods.filter { offered.contains($0.id) }
        scheduleFilter()
    }

    private func rebuildSections() {
        foodSections = FoodChoices.sections(diets: selectedPreferences, includingHidden: showsHiddenFoods)
        scheduleFilter()
    }

    /// The diets that hide this food (empty when it is offered).
    func hidingDiets(_ item: CatalogItem) -> [DietaryPreference] {
        hiddenIDs.contains(item.id) ? selectedPreferences.conflicting(item, owned: true) : []
    }

    func isHidden(_ item: CatalogItem) -> Bool { hiddenIDs.contains(item.id) }

    /// The foods shown under "Your list": the ready-made ones, then any added from a section.
    var yourList: [CatalogItem] {
        let suggested = Set(suggestedFoods.map(\.id))
        return suggestedFoods + CatalogItem.all.filter { favoriteFoodIDs.contains($0.id) && !suggested.contains($0.id) }
    }

    /// Stars a food (picking it too), or takes the star off.
    func toggleStar(_ item: CatalogItem) {
        favoritesEdited = true
        if starredFoodIDs.contains(item.id) { starredFoodIDs.remove(item.id) }
        else { starredFoodIDs.insert(item.id); favoriteFoodIDs.insert(item.id) }
    }

    var favoritesCount: Int { favoriteFoodIDs.count }
    var canFinish: Bool { favoritesCount >= Constants.Onboarding.minimumFavorites }

    /// Picks every food in `items`, or clears them all when they are all picked already.
    func toggleAll(_ items: [CatalogItem]) {
        favoritesEdited = true
        // "Select all" never adds a food the diet hides: those are added one at a time.
        let ids = Set(items.map(\.id)).subtracting(hiddenIDs.subtracting(favoriteFoodIDs))
        if ids.isSubset(of: favoriteFoodIDs) {
            favoriteFoodIDs.subtract(ids)
            starredFoodIDs.subtract(ids)
            dietExceptions.subtract(ids)
        } else {
            favoriteFoodIDs.formUnion(ids)
        }
    }

    /// Goes to the screen after `step`, or finishes onboarding when it was the last.
    @MainActor
    func continueFrom(_ step: OnboardingStep) {
        if let next = self.step(after: step) { advance(to: next) } else { finish() }
    }

    func toggleFavorite(_ item: CatalogItem) {
        favoritesEdited = true
        if favoriteFoodIDs.contains(item.id) {
            favoriteFoodIDs.remove(item.id)
            starredFoodIDs.remove(item.id)
            dietExceptions.remove(item.id)
        } else {
            favoriteFoodIDs.insert(item.id)
            // A food the diet hides, added on purpose.
            if hiddenIDs.contains(item.id) { dietExceptions.insert(item.id) }
        }
    }

    /// Turns a diet on or off; turning one on turns off those that can't go with it.
    func togglePreference(_ pref: DietaryPreference) {
        selectedPreferences.toggle(pref)
    }

    /// Pushes `step` unless it is already on the stack or isn't ahead of the
    /// current screen, so a double tap on Next (or a tap on the previous
    /// screen while the push animates) can't push the same step twice.
    func advance(to step: OnboardingStep) {
        let current = path.last ?? .name
        guard step.rawValue > current.rawValue, !path.contains(step) else { return }
        path.append(step)
    }

    // MARK: - Finish onboarding
    @MainActor
    func finish() {
        let profile = makeProfile()
        profile.save()
        UserProfile.markTargetsCurrent()
        AppState.shared.saveBMR(BMRCalculator.response(for: profile,
                                                       diets: selectedPreferences))

        selectedPreferences.save()
        UserDefaults.standard.set(Array(favoriteFoodIDs), forKey: Constants.Storage.favoriteFoodIDs)
        StarredFoods.save(starredFoodIDs.intersection(favoriteFoodIDs))
        DietExceptions.save(dietExceptions.intersection(favoriteFoodIDs))
        if steps.contains(.likes) { FoodLikes.save(selectedLikes) }

        AppState.shared.userProfile = profile
        // Saved before onboarding completes, so the first Home already fits the choice.
        AppState.shared.setEnabledFeatures(features)
        AppFeature.save(features)
        AppState.shared.completeOnboarding()
        // The app's start-up task (SmartMarketAgentApp) starts the agent loop once the screen
        // swap has finished, so the change to the app stays smooth.
    }

    /// The profile `finish()` saves, with its targets. Pure (no storage).
    func makeProfile() -> UserProfile {
        var profile = UserProfile()
        let fullName = [firstName.trimmingCharacters(in: .whitespaces),
                        lastName.trimmingCharacters(in: .whitespaces)]
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        profile.name          = fullName.isEmpty ? "Nourlo User" : fullName
        profile.weight        = weight
        profile.height        = height
        profile.age           = age
        profile.gender        = gender
        profile.activityLevel = activityLevel
        profile.weightGoal    = BMRCalculator.effectiveGoal(weightGoal, age: age)
        profile.lossPace      = lossPace
        BMRCalculator.populate(profile: &profile)
        return profile
    }
}
