import SwiftUI

/// Profile › Food & diet › What you like: the same chips as onboarding's "What do you
/// like to eat?". Saving offers to rebuild the favourite foods from them.
struct EditFoodLikesView: View {

    @Bindable var vm: ProfileViewModel
    @State private var selected: Set<String> = []
    @State private var offered: [FoodLike] = []
    @State private var loaded = false
    @State private var askRefresh = false
    @State private var saved = false
    @Environment(\.dismiss) private var dismiss

    private var changed: Bool { selected != (vm.foodLikes ?? []) }
    private var newListCount: Int {
        FoodChoices.starterList(diets: vm.selectedPreferences, goal: vm.profile.weightGoal, likes: selected).count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("Tap everything you enjoy. Nourlo can fill your favourite foods from it, so you don't have to pick them one by one.")
                .font(.subheadline)
                .foregroundStyle(Color.labelSecondary)
                .fixedSize(horizontal: false, vertical: true)
            FoodLikeChips(offered: offered, selected: selected,
                          allSelected: !offered.isEmpty && selected.count == offered.count,
                          onToggle: { like in
                              if selected.contains(like.id) { selected.remove(like.id) } else { selected.insert(like.id) }
                          },
                          onSelectAll: {
                              let every = Set(offered.map(\.id))
                              selected = selected == every ? [] : every
                          },
                          onSurprise: { selected = FoodLikes.surprise(diets: vm.selectedPreferences) })
            Button { askRefresh = true } label: {
                Text(saved && !changed ? "Saved" : "Save")
                    .primaryButtonLabel(enabled: changed || vm.foodLikes == nil)
            }
            .buttonStyle(ScalePressStyle())
            .disabled(!(changed || vm.foodLikes == nil))
            .accessibilityIdentifier("likes.save")
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background(Color.surfaceGrouped.ignoresSafeArea())
        .navigationTitle("What you like")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            offered = FoodLikes.offered(diets: vm.selectedPreferences)
            let ids = Set(offered.map(\.id))
            selected = (vm.foodLikes ?? FoodLikes.defaults(diets: vm.selectedPreferences, goal: vm.profile.weightGoal)).intersection(ids)
        }
        .confirmationDialog("Update your favourite foods too?", isPresented: $askRefresh, titleVisibility: .visible) {
            Button("Update favourites (\(newListCount) foods)") {
                vm.setFoodLikes(selected, refreshFavourites: true)
                saved = true
            }
            .accessibilityIdentifier("likes.refreshFavourites")
            Button("Keep my favourites as they are") {
                vm.setFoodLikes(selected, refreshFavourites: false)
                saved = true
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Nourlo can replace your favourite foods with a list made from these choices. Your weekly groceries and meal plan follow your favourites.")
        }
    }
}

#Preview {
    NavigationStack { EditFoodLikesView(vm: ProfileViewModel()) }
}
