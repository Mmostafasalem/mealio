import SwiftUI

/// "What do you like to eat?": big chips that pick many foods at once (`FoodLikes`), so
/// nobody has to walk the whole food list. Only the chips the chosen diets leave are
/// shown, with sensible ones already on. The next screen, "Your foods", opens filled from
/// these choices.
struct FoodLikesView: View {

    @Bindable var vm: OnboardingViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        OnboardingScaffold(vm: vm, step: .likes, title: "What do you like to eat?",
                           subtitle: "Tap everything you enjoy. Your food list is made from it, so you don't have to pick foods one by one.",
                           contentPadding: 0) {
            FoodLikeChips(offered: vm.offeredLikes, selected: vm.selectedLikes, allSelected: vm.allLikesSelected,
                          onToggle: { vm.toggleLike($0) }, onSelectAll: { vm.toggleAllLikes() }, onSurprise: { vm.surpriseLikes() })
                .padding(.horizontal, Spacing.xl)
        } footer: {
            Button { vm.continueFrom(.likes) } label: {
                Text(vm.selectedLikes.isEmpty ? "Skip and use everyday foods" : String(localized: "Continue with about \(vm.likedFoodCount) foods", bundle: .app))
                    .contentTransition(.numericText())
                    .primaryButtonLabel(enabled: true)
            }
            .buttonStyle(ScalePressStyle())
            .accessibilityIdentifier("onboarding.likes.continue")
            .animation(reduceMotion ? nil : .snappyValue, value: vm.selectedLikes)
        }
        .onAppear { vm.prepareLikes() }
    }
}

/// The chips themselves: "Select all" and "Surprise me", then the foods and the cuisines.
/// Shared by onboarding and Profile › What you like.
struct FoodLikeChips: View {
    let offered: [FoodLike]
    let selected: Set<String>
    let allSelected: Bool
    let onToggle: (FoodLike) -> Void
    let onSelectAll: () -> Void
    let onSurprise: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                HStack(spacing: Spacing.sm) {
                    shortcut(allSelected ? "Clear all" : "Select all", symbol: allSelected ? "xmark.circle" : "checkmark.circle",
                             identifier: "likes.selectAll", action: onSelectAll)
                    shortcut("Surprise me", symbol: "dice", identifier: "likes.surprise", action: onSurprise)
                    Spacer(minLength: 0)
                }
                group("Foods", symbol: "fork.knife", likes: offered.filter { $0.kind == .taste })
                group("Cuisines", symbol: "globe.europe.africa.fill", likes: offered.filter { $0.kind == .cuisine })
            }
            .padding(.bottom, Spacing.xl)
        }
        .scrollIndicators(.hidden)
        .bottomScrollFade()
        .accessibilityIdentifier("likes.list")
    }

    private func shortcut(_ title: String, symbol: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.labelPrimary)
                .padding(.horizontal, Spacing.lg)
                .frame(minHeight: 44)
                .background(Color.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.hairline, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(ScalePressStyle())
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder
    private func group(_ title: String, symbol: String, likes: [FoodLike]) -> some View {
        if !likes.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Label(title, systemImage: symbol)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.labelPrimary)
                    .accessibilityAddTraits(.isHeader)
                FlowLayout(spacing: Spacing.sm) {
                    ForEach(likes) { like in
                        LikeChip(like: like, isSelected: selected.contains(like.id)) { onToggle(like) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

/// One big chip: a symbol and a name; the colour says whether it is on.
private struct LikeChip: View {
    let like: FoodLike
    let isSelected: Bool
    let onTap: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: Spacing.sm) {
                Image(systemName: like.symbol)
                    .font(.subheadline.weight(.semibold))
                    .accessibilityHidden(true)
                Text(like.title)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, Spacing.lg)
            .frame(minHeight: 52)
            .background(isSelected ? Color.brandLight : Color.surface, in: Capsule())
            .foregroundStyle(Color.labelPrimary)
            .selectionOutline(isSelected, cornerRadius: .infinity)
            .contentShape(Capsule())
        }
        .buttonStyle(ScalePressStyle())
        .sensoryFeedback(.selection, trigger: isSelected)
        .animation(reduceMotion ? .reducedFade : .snappyValue, value: isSelected)
        .accessibilityLabel(like.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("likes.chip.\(like.id)")
    }
}

#Preview {
    NavigationStack { FoodLikesView(vm: OnboardingViewModel()) }
}
