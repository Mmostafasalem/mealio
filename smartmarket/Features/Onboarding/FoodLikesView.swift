import SwiftUI

/// "What do you like to eat?": big chips that pick many foods at once (`FoodLikes`), so
/// nobody has to walk the whole food list. Only the chips the chosen diets leave are
/// shown, with sensible ones already on. The next screen, "Your foods", opens filled from
/// these choices.
struct FoodLikesView: View {

    @Bindable var vm: OnboardingViewModel

    var body: some View {
        OnboardingScaffold(vm: vm, step: .likes, title: "What do you like to eat?",
                           subtitle: "Tap everything you enjoy. Your food list is made from it, so you don't have to pick foods one by one.",
                           contentPadding: 0) {
            FoodLikeChips(offered: vm.offeredLikes, selected: vm.selectedLikes, allSelected: vm.allLikesSelected,
                          onToggle: { vm.toggleLike($0) }, onSelectAll: { vm.toggleAllLikes() }, onSurprise: { vm.surpriseLikes() })
                .padding(.horizontal, Spacing.xl)
        } footer: {
            Button { vm.continueFrom(.likes) } label: {
                Text(vm.selectedLikes.isEmpty ? "Skip — use everyday foods" : "Next — about \(vm.likedFoodCount) foods")
                    .contentTransition(.numericText())
                    .primaryButtonLabel(enabled: true)
            }
            .buttonStyle(ScalePressStyle())
            .accessibilityIdentifier("onboarding.likes.continue")
            .animation(.snappyValue, value: vm.selectedLikes)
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
        .accessibilityIdentifier("likes.list")
    }

    private func shortcut(_ title: String, symbol: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.labelPrimary)
                .padding(.horizontal, 14)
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
                FlowLayout(spacing: 10) {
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

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 8) {
                Image(systemName: like.symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .accessibilityHidden(true)
                Text(like.title)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .background(isSelected ? Color.dullPink : Color.surface, in: Capsule())
            .foregroundStyle(isSelected ? Color.onAccent : Color.labelPrimary)
            .overlay(Capsule().strokeBorder(isSelected ? Color.clear : Color.hairline, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(ScalePressStyle())
        .sensoryFeedback(.selection, trigger: isSelected)
        .animation(.spring(duration: 0.2, bounce: 0.3), value: isSelected)
        .accessibilityLabel(like.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("likes.chip.\(like.id)")
    }
}

#Preview {
    NavigationStack { FoodLikesView(vm: OnboardingViewModel()) }
}
