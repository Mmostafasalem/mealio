import UIKit
import XCTest
@testable import smartmarket

/// "What do you like to eat?": the chips behind it, what each diet leaves of them, and the
/// starting list ("Your foods") they make.
@MainActor
final class FoodLikesTests: XCTestCase {

    private func ids(_ items: [CatalogItem]) -> Set<String> { Set(items.map(\.id)) }

    func testEveryChipNamesRealFoodsOnce() {
        XCTAssertEqual(FoodLikes.tastes.count, 24)
        XCTAssertEqual(FoodLikes.cuisines.count, 8)
        XCTAssertEqual(Set(FoodLikes.all.map(\.id)).count, FoodLikes.all.count, "no chip id twice")
        for like in FoodLikes.all {
            XCTAssertGreaterThanOrEqual(like.foods.count, 3, like.id)
            XCTAssertEqual(Set(like.foods).count, like.foods.count, "\(like.id): a food twice")
            for id in like.foods { XCTAssertNotNil(CatalogItem.byID[id], "\(like.id): no catalogue food \(id)") }
            XCTAssertNotNil(UIImage(systemName: like.symbol), "\(like.id): \(like.symbol)")
        }
    }

    func testEveryChipIsOfferedWithNoDiet() {
        XCTAssertEqual(FoodLikes.offered(diets: []).count, FoodLikes.all.count)
    }

    func testChipsOnlyHoldFoodsTheDietAllows() {
        for diet in DietaryPreference.allCases {
            for like in FoodLikes.offered(diets: [diet]) {
                let foods = FoodLikes.foods(for: like, diets: [diet])
                XCTAssertGreaterThanOrEqual(foods.count, 2, "\(diet.rawValue) \(like.id)")
                for item in foods { XCTAssertTrue(Set([diet]).allows(item), "\(diet.rawValue): \(like.id) offers \(item.name)") }
            }
        }
        let vegan = Set(FoodLikes.offered(diets: [.vegan]).map(\.id))
        XCTAssertTrue(vegan.isDisjoint(with: ["chicken", "beef", "pork", "lamb", "fish", "seafood", "eggs", "dairy"]), "\(vegan)")
        XCTAssertTrue(vegan.isSuperset(of: ["tofu", "beans", "plantDairy", "fruit", "rice"]))
        let pescatarian = Set(FoodLikes.offered(diets: [.pescatarian]).map(\.id))
        XCTAssertTrue(pescatarian.isSuperset(of: ["fish", "seafood", "eggs", "dairy"]))
        XCTAssertTrue(pescatarian.isDisjoint(with: ["chicken", "beef", "pork", "lamb"]))
        XCTAssertFalse(FoodLikes.offered(diets: [.noPork]).contains { $0.id == "pork" })
    }

    func testDefaultsAndSurpriseAreOfferedChips() {
        for diet in [nil] + DietaryPreference.allCases.map(Optional.some) {
            let diets: Set<DietaryPreference> = diet.map { [$0] } ?? []
            let offered = Set(FoodLikes.offered(diets: diets).map(\.id))
            for goal in WeightGoal.allCases {
                let defaults = FoodLikes.defaults(diets: diets, goal: goal)
                XCTAssertFalse(defaults.isEmpty, "\(diets) \(goal)")
                XCTAssertTrue(defaults.isSubset(of: offered), "\(diets) \(goal)")
            }
            let surprise = FoodLikes.surprise(diets: diets, seed: 7)
            XCTAssertTrue(surprise.isSubset(of: offered))
            XCTAssertEqual(surprise, FoodLikes.surprise(diets: diets, seed: 7), "the same seed, the same pick")
        }
    }

    func testTheStartingListIsThirtyToSixtyFoodsTheDietAllows() {
        var combos: [Set<DietaryPreference>] = [[]] + DietaryPreference.allCases.map { [$0] }
        combos += [[.vegan, .glutenFree], [.pescatarian, .nutAllergy], [.halal, .lowCarb], [.keto, .dairyFree], [.vegetarian, .lowFODMAP]]
        for diets in combos {
            for goal in WeightGoal.allCases {
                let offered = Set(FoodLikes.offered(diets: diets).map(\.id))
                for likes in [FoodLikes.defaults(diets: diets, goal: goal), offered] {
                    let list = FoodChoices.starterList(diets: diets, goal: goal, likes: likes)
                    XCTAssertTrue((FoodChoices.targetWithLikes...FoodChoices.maximumWithLikes).contains(list.count),
                                  "\(diets) \(goal) \(likes.count) likes: \(list.count)")
                    XCTAssertEqual(Set(list).count, list.count, "no food twice")
                    for item in list { XCTAssertTrue(diets.allows(item), "\(item.name) for \(diets)") }
                }
            }
        }
    }

    func testEverythingLikedMakesTheBiggestList() {
        let all = Set(FoodLikes.all.map(\.id))
        let list = FoodChoices.starterList(diets: [], goal: .maintain, likes: all)
        XCTAssertEqual(list.count, FoodChoices.maximumWithLikes)
        // Every chip gives at least one food to the list.
        for like in FoodLikes.all {
            XCTAssertFalse(ids(list).isDisjoint(with: like.foods), like.id)
        }
    }

    func testTheListFollowsWhatWasChosen() {
        let fishAndRice = FoodChoices.starterList(diets: [], goal: .maintain, likes: ["fish", "rice", "salads"])
        let picked = ids(fishAndRice)
        XCTAssertTrue(picked.isSuperset(of: ["salmon-fillet", "cod-fillet", "brown-rice", "basmati-rice", "lettuce"]))
        // Kinds of food left off don't come back as filler (no pork, beef or lamb chosen).
        XCTAssertTrue(picked.isDisjoint(with: ["pork-chops", "ground-beef", "lamb-chops", "bacon"]), "\(picked)")
        // Every part of the plan is still covered: a breakfast grain, fruit, dairy, nuts.
        let roles = Set(fishAndRice.compactMap { FallbackData.planRole(name: $0.name, category: $0.category.rawValue) })
        for role in ["grains", "fruits", "dairy", "vegetables", "nuts", "seafood"] { XCTAssertTrue(roles.contains(role), role) }
    }

    func testOmnivoreVeganAndPescatarianLists() {
        let omnivore = FoodChoices.starterList(diets: [], goal: .maintain, likes: FoodLikes.defaults(diets: [], goal: .maintain))
        XCTAssertTrue(Set(omnivore.map(\.category)).isSuperset(of: [.meat, .seafood, .eggs, .dairy, .vegetables, .fruits, .grains]))

        let vegan = FoodChoices.starterList(diets: [.vegan], goal: .maintain, likes: FoodLikes.defaults(diets: [.vegan], goal: .maintain))
        XCTAssertTrue(Set(vegan.map(\.category)).isDisjoint(with: [.meat, .seafood]))
        XCTAssertTrue(vegan.filter { $0.category == .dairy }.allSatisfy(FoodChoices.isPlantMilk))
        XCTAssertTrue(ids(vegan).contains("tofu"))

        let pesc = FoodChoices.starterList(diets: [.pescatarian], goal: .maintain, likes: FoodLikes.defaults(diets: [.pescatarian], goal: .maintain))
        XCTAssertFalse(pesc.contains { $0.category == .meat })
        XCTAssertTrue(pesc.contains { $0.category == .seafood })
    }

    func testLikesAreStoredAndUnknownOnesDropped() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "FoodLikesTests"))
        defaults.removePersistentDomain(forName: "FoodLikesTests")
        XCTAssertNil(FoodLikes.load(defaults: defaults), "never chosen")
        FoodLikes.save(["fish", "rice", "gone"], defaults: defaults)
        XCTAssertEqual(FoodLikes.load(defaults: defaults), ["fish", "rice"])
        defaults.removePersistentDomain(forName: "FoodLikesTests")
    }

    func testTheLikesScreenFeedsYourFoods() {
        let vm = OnboardingViewModel()
        vm.selectedPreferences = [.pescatarian]
        vm.prepareLikes()
        XCTAssertFalse(vm.offeredLikes.contains { $0.id == "chicken" })
        vm.setLikes(["fish", "seafood", "pasta", "fruit"])
        vm.prepareFavorites()
        XCTAssertEqual(vm.favoriteFoodIDs, ids(FoodChoices.starterList(diets: [.pescatarian], goal: vm.weightGoal, likes: vm.selectedLikes)))
        XCTAssertTrue(vm.favoriteFoodIDs.contains("shrimp") || vm.favoriteFoodIDs.contains("mussels"))
        XCTAssertTrue(vm.canFinish)
        // Changing the likes before editing the list rebuilds it.
        vm.setLikes(["beans", "rice"])
        vm.prepareFavorites()
        XCTAssertTrue(vm.favoriteFoodIDs.contains("red-lentils"))
        vm.toggleAllLikes()
        XCTAssertTrue(vm.allLikesSelected)
    }
}
