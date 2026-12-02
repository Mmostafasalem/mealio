import SwiftUI

/// "Your foods": opens already filled from what the person likes, their diet and goal
/// (`FoodChoices.starterList`), so "Looks good" is all it needs. Fine-tuning is optional:
/// take a food off, star the ones bought most, or tap "Edit list" for search and every
/// section. What the diet rules out isn't offered, but the screen says what it hid
/// ("Hidden for your diet: Meat & Poultry, Fish & Seafood") and "Show anyway" brings those
/// foods back, greyed and marked, to add on purpose (an allergy asks first).
struct FavoriteFoodsView: View {

    @Bindable var vm: OnboardingViewModel
    /// One section open at a time; with none open the screen shows the list and the sections.
    @State private var openSection: FoodSection?
    /// A food an allergy rules out, waiting for "Add anyway".
    @State private var allergyQuestion: CatalogItem?
    /// What each section had chosen before its "Select all", while that can still be undone.
    @State private var beforeSelectAll: [String: Set<String>] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        OnboardingScaffold(vm: vm, step: .favorites, title: "Your foods",
                           subtitle: vm.editingFoods
                               ? "Take off what you don't buy, star what you buy most, and add anything that's missing."
                               : "Made from what you like, your diet and goal. Tap a food to take it off, or the star for the ones you buy most.",
                           contentPadding: 0) {
            VStack(spacing: 0) {
                if vm.editingFoods {
                    searchField
                        .padding(.bottom, Spacing.md)
                }
                itemList
            }
        } footer: {
            finishButton
            if !vm.editingFoods {
                Button { withAnimation(reduceMotion ? nil : .smoothCard) { vm.editingFoods = true } } label: {
                    Label("Edit list", systemImage: "slider.horizontal.3")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.labelPrimary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows search and every food section")
                .accessibilityIdentifier("onboarding.favorites.edit")
            }
        }
        .onAppear { vm.prepareFavorites() }
        .confirmationDialog(allergyQuestion.map { String(localized: "Add \($0.name) anyway?", bundle: .app) } ?? "", isPresented: Binding(
            get: { allergyQuestion != nil }, set: { if !$0 { allergyQuestion = nil } }), titleVisibility: .visible) {
            Button("Add anyway", role: .destructive) {
                if let item = allergyQuestion { vm.toggleFavorite(item) }
                allergyQuestion = nil
            }
            .accessibilityIdentifier("favorites.addAnyway")
            Button("Cancel", role: .cancel) { allergyQuestion = nil }
        } message: {
            if let item = allergyQuestion {
                Text(FoodDietMark.allergyWarning(for: item, diets: vm.hidingDiets(item)))
            }
        }
    }

    /// Picks or unpicks a food. One the diet hides is added straight away unless an allergy
    /// is the reason: then the person is asked first.
    private func pick(_ item: CatalogItem) {
        // A change by hand ends "Undo select all" (it would take this one back too).
        beforeSelectAll = [:]
        let hiding = vm.hidingDiets(item)
        if !vm.favoriteFoodIDs.contains(item.id), hiding.contains(where: \.isAllergy) {
            allergyQuestion = item
        } else {
            vm.toggleFavorite(item)
        }
    }

    /// "Select all" in a section, or, right after it, taking exactly that back: the foods
    /// chosen before stay chosen. Opening a section never chooses anything (UX review N03).
    private func selectAllTapped(in section: FoodSection) {
        let inSection = Set(section.items.map(\.id))
        withAnimation(reduceMotion ? nil : .snappyValue) {
            if let before = beforeSelectAll[section.id] {
                for item in section.items where vm.favoriteFoodIDs.contains(item.id) && !before.contains(item.id) {
                    vm.toggleFavorite(item)
                }
                beforeSelectAll[section.id] = nil
            } else {
                let chosen = vm.favoriteFoodIDs.intersection(inSection)
                let wasAll = Set(section.items.filter { !vm.isHidden($0) }.map(\.id)).isSubset(of: vm.favoriteFoodIDs)
                vm.toggleAll(section.items)
                if !wasAll { beforeSelectAll[section.id] = chosen }
            }
        }
    }

    private func open(_ section: FoodSection?) {
        // Leaving a section ends its undo.
        beforeSelectAll = [:]
        withAnimation(reduceMotion ? nil : .snappy) { openSection = section }
    }

    private func chip(_ item: CatalogItem) -> some View {
        FoodChip(item: item, isSelected: vm.favoriteFoodIDs.contains(item.id),
                 isStarred: vm.starredFoodIDs.contains(item.id), hiddenBy: vm.hidingDiets(item)) { pick(item) }
    }

    /// Foods as wrapping chips, like the diet screen.
    private func chips(_ items: [CatalogItem]) -> some View {
        FlowLayout(spacing: Spacing.sm) {
            ForEach(items, content: chip)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Your list

    private var yourList: some View {
        let list = vm.yourList
        let picked = list.filter { vm.favoriteFoodIDs.contains($0.id) }.count
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                Label("Your list", systemImage: "checklist")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.labelPrimary)
                Spacer()
                Text(String(localized: "\(picked) picked · \(vm.starredFoodIDs.count) starred", bundle: .app))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.labelSecondary)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            FlowLayout(spacing: Spacing.sm) {
                ForEach(list) { item in
                    ListChip(item: item, isSelected: vm.favoriteFoodIDs.contains(item.id),
                             isStarred: vm.starredFoodIDs.contains(item.id),
                             onToggle: { vm.toggleFavorite(item) }, onStar: { vm.toggleStar(item) })
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("favorites.yourList")
        }
    }

    // MARK: - A section, open

    /// A section: its header with Select all, then its foods by kind (chicken, pork…),
    /// each kind with its own Select all, and "Select more foods" to go back to the sections.
    private func section(_ section: FoodSection) -> some View {
        let groups = CatalogSubgroups.groups(of: section.items, in: section.category)
        return VStack(alignment: .leading, spacing: Spacing.md) {
            let allowed = section.items.filter { !vm.isHidden($0) || vm.favoriteFoodIDs.contains($0.id) }
            CategorySectionHeader(section: section, selectedIDs: vm.favoriteFoodIDs,
                                  allSelected: Set(section.items.filter { !vm.isHidden($0) }.map(\.id)).isSubset(of: vm.favoriteFoodIDs),
                                  selectable: allowed.count,
                                  canUndo: beforeSelectAll[section.id] != nil,
                                  onClose: { open(nil) }) {
                selectAllTapped(in: section)
            }
            ForEach(groups, id: \.title) { group in
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    if groups.count > 1 { subgroupHeader(group.title, items: group.items.filter { !vm.isHidden($0) || vm.favoriteFoodIDs.contains($0.id) }) }
                    chips(group.items)
                }
            }
        }
    }

    /// "Select more foods", pinned under an open section: a section of the bigger catalogue
    /// is long, and the way back to the others stays in reach.
    private var selectMoreButton: some View {
            Button { open(nil) } label: {
                Label("Select more foods", systemImage: "square.grid.2x2")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.labelPrimary)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Color.surfaceSecondary, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)
                        .strokeBorder(Color.hairline, lineWidth: 1))
                    .contentShape(Rectangle())
            }
            .buttonStyle(ScalePressStyle())
            .accessibilityHint("Goes back to every section")
            .accessibilityIdentifier("favorites.selectMore")
            .padding(.horizontal, Spacing.xl)
            .padding(.vertical, Spacing.sm)
            .background(Color.surfaceGrouped)
    }

    private func subgroupHeader(_ title: String, items: [CatalogItem]) -> some View {
        let picked = items.filter { vm.favoriteFoodIDs.contains($0.id) }.count
        let allPicked = picked == items.count
        return HStack(spacing: Spacing.sm) {
            Text(title).font(.caption.weight(.bold)).foregroundStyle(Color.labelPrimary)
            Text(String(localized: "\(picked) of \(items.count)", bundle: .app))
                .font(.caption).foregroundStyle(Color.labelSecondary).monospacedDigit()
            Spacer()
            Button {
                beforeSelectAll = [:]
                withAnimation(reduceMotion ? nil : .snappyValue) { vm.toggleAll(items) }
            } label: {
                Text(allPicked ? AppLocalization.translate("Clear", context: "selection") : "Select all".localizedForApp)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(allPicked ? Color.labelSecondary : Color.labelPrimary)
                    .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.xs + 1)
                    .background(Color.surfaceSecondary, in: Capsule())
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(allPicked ? String(localized: "Clear \(title)", bundle: .app) : String(localized: "Select all \(title)", bundle: .app))
            .accessibilityIdentifier("favorites.selectAll.\(title)")
        }
        .accessibilityElement(children: .contain)
    }

    // MARK: - Search

    private var searchField: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.labelSecondary)
            // The hint in secondary ink: the system placeholder grey is under 2:1 on white.
            let hint = String(localized: "Search \(CatalogItem.countText(vm.showsHiddenFoods ? CatalogItem.all.count : vm.offeredItems.count)) foods", bundle: .app)
            TextField(text: $vm.foodSearchQuery, prompt: Text(verbatim: hint).foregroundStyle(Color.labelSecondary)) { Text(verbatim: hint) }
                .accessibilityIdentifier("favorites.search")
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
            if !vm.foodSearchQuery.isEmpty {
                Button { vm.foodSearchQuery = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color.labelTertiary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, -Spacing.md)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, Spacing.lg)
        .frame(minHeight: 48)
        .background(Color.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.hairline, lineWidth: 1))
        .padding(.horizontal, Spacing.xl)
    }

    // MARK: - Item list

    private var showsSelectMore: Bool {
        guard vm.editingFoods, vm.foodSearchQuery.isEmpty, let open = openSection else { return false }
        return vm.foodSections.contains { $0.id == open.id }
    }

    private var itemList: some View {
        // The list is the one thing here that has to scroll.
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Spacing.lg) {
                if vm.editingFoods && !vm.foodSearchQuery.isEmpty {
                    if vm.filteredItems.isEmpty {
                        Text(vm.hiddenFoods.isEmpty || vm.showsHiddenFoods ? "No foods match your search."
                             : "No foods match your search. Foods your diet hides aren't searched.")
                            .foregroundStyle(Color.labelSecondary)
                        if !vm.hiddenFoods.isEmpty && !vm.showsHiddenFoods { hiddenLine }
                    } else {
                        // Search can match hundreds of foods: the first ones are enough to pick from.
                        chips(Array(vm.filteredItems.prefix(120)))
                        if vm.filteredItems.count > 120 {
                            Text("Showing the first 120 of \(CatalogItem.countText(vm.filteredItems.count)). Type more to narrow it down.")
                                .font(.footnote).foregroundStyle(Color.labelSecondary)
                        }
                    }
                } else if vm.editingFoods, let open = openSection, let current = vm.foodSections.first(where: { $0.id == open.id }) {
                    section(current)
                } else {
                    yourList
                    if vm.editingFoods {
                        VStack(alignment: .leading, spacing: Spacing.sm) {
                            Label("Add more foods", systemImage: "plus.circle")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color.labelPrimary)
                                .accessibilityAddTraits(.isHeader)
                            sectionGrid
                            if !vm.hiddenFoods.isEmpty { hiddenLine }
                        }
                    } else if !vm.hiddenFoods.isEmpty {
                        hiddenLine
                    }
                }
            }
            .padding(.horizontal, Spacing.xl)
            .padding(.bottom, Spacing.xl)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .accessibilityIdentifier("favorites.list")
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if showsSelectMore { selectMoreButton }
        }
        // The cut row fades into the page; not under the pinned "Select more foods".
        .bottomScrollFade(showsSelectMore ? 0 : Spacing.xl)
    }

    /// What the diet took out, said plainly, with a way to see those foods anyway.
    private var hiddenLine: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label {
                Text(vm.showsHiddenFoods
                     ? "Showing foods your diet hides. They are greyed and marked; tap one to add it anyway."
                     : String(localized: "Hidden for your diet: \(vm.hiddenFoods.summary)", bundle: .app))
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: vm.showsHiddenFoods ? "eye" : "eye.slash")
            }
            .font(.footnote)
            .foregroundStyle(Color.labelSecondary)
            .accessibilityIdentifier("favorites.hiddenLine")
            Button {
                withAnimation(reduceMotion ? nil : .snappy) {
                    vm.showsHiddenFoods.toggle()
                    if vm.showsHiddenFoods { vm.editingFoods = true }
                }
            } label: {
                Text(vm.showsHiddenFoods ? "Hide them again" : "Show anyway")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.labelPrimary)
                    .underline()
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, 28)
            .accessibilityHint(vm.showsHiddenFoods ? "Hides the foods your diet rules out" : "Shows the foods your diet rules out, marked")
            .accessibilityIdentifier("favorites.showHidden")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Spacing.xs)
    }

    /// Every section the diet allows as a small tile, three to a row: tap one to open it.
    private var sectionGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.sm), count: 3), spacing: Spacing.sm) {
            ForEach(vm.foodSections) { sec in
                let picked = sec.items.filter { vm.favoriteFoodIDs.contains($0.id) }.count
                // A section shown only because of "Show anyway" is greyed like its foods.
                let allHidden = sec.items.allSatisfy(vm.isHidden)
                Button { open(sec) } label: {
                    VStack(spacing: Spacing.xs) {
                        Image(systemName: sec.symbol)
                            .font(.subheadline.weight(.semibold))
                        Text(sec.title)
                            .font(.caption.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                    }
                    .foregroundStyle(allHidden ? Color.labelSecondary : Color.labelPrimary)
                    .padding(.horizontal, Spacing.xs)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(Color.surfaceSecondary, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)
                        .strokeBorder(picked > 0 ? Color.progress : Color.clear, lineWidth: 2))
                    .overlay(alignment: .topTrailing) {
                        if picked > 0 {
                            Text("\(picked)" as String)
                                .font(.caption2.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(Color.onAccent)
                                .padding(.horizontal, Spacing.xs + 2).padding(.vertical, 1)
                                .background(Color.dullPink, in: Capsule())
                                .padding(Spacing.xs)
                        }
                    }
                }
                .buttonStyle(ScalePressStyle())
                .accessibilityLabel(sec.title)
                .accessibilityValue((picked > 0 ? String(localized: "\(picked) of \(sec.items.count) picked", bundle: .app) : String(localized: "\(sec.items.count) foods", bundle: .app))
                                    + (allHidden ? ", hidden for your diet" : ""))
                .accessibilityHint("Opens this section")
                .accessibilityIdentifier("favorites.section.\(sec.id)")
            }
        }
    }

    // MARK: - Finish

    private var finishButton: some View {
        Button {
            vm.continueFrom(.favorites)
        } label: {
            Text(vm.canFinish
                 ? String(localized: "Continue with \(vm.favoritesCount) foods", bundle: .app)
                 : String(localized: "Pick \(Constants.Onboarding.minimumFavorites - vm.favoritesCount) more to continue", bundle: .app))
                .contentTransition(.numericText())
                .primaryButtonLabel(enabled: vm.canFinish)
        }
        .buttonStyle(ScalePressStyle())
        .disabled(!vm.canFinish)
        .accessibilityIdentifier("onboarding.favorites.finish")
        .animation(.snappyValue, value: vm.favoritesCount)
    }
}

// MARK: - Section header

private struct CategorySectionHeader: View {
    let section: FoodSection
    let selectedIDs: Set<String>
    let allSelected: Bool
    /// How many foods "Select all" would leave chosen (the ones the diet allows).
    let selectable: Int
    /// "Select all" was just used here: the button takes it back.
    let canUndo: Bool
    let onClose: () -> Void
    let onToggleAll: () -> Void

    private var count: Int { section.items.filter { selectedIDs.contains($0.id) }.count }

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Button(action: onClose) {
                HStack(spacing: Spacing.sm) {
                    Image(systemName: "chevron.left")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Color.labelSecondary)
                        .flipsForRightToLeftLayoutDirection(true)
                    Image(systemName: section.symbol)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.labelPrimary)
                    Text(section.title)
                        .foregroundStyle(Color.labelPrimary)
                    Spacer()
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back to every section")
            .accessibilityValue(section.title)
            .accessibilityIdentifier("favorites.sectionHeader.\(section.id)")
            if count > 0 {
                Text("\(count)" as String)
                    .font(.caption2).fontWeight(.bold)
                    .monospacedDigit()
                    .foregroundStyle(Color.onAccent)
                    .padding(.horizontal, Spacing.sm).padding(.vertical, Spacing.xs / 2)
                    .background(Color.dullPink, in: Capsule())
                    .accessibilityLabel(String(localized: "\(count) picked", bundle: .app))
            }
            Button(action: onToggleAll) {
                Text(canUndo ? "Undo select all"
                     : allSelected ? "Clear all" : String(localized: "Select all \(selectable)", bundle: .app))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.labelPrimary)
                    .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.xs + 2)
                    .background(Color.surface, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.hairline, lineWidth: 1))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(canUndo ? String(localized: "Undo select all in \(section.title)", bundle: .app)
                                : allSelected ? String(localized: "Clear \(section.title)", bundle: .app)
                                : String(localized: "Select all \(section.title)", bundle: .app))
            .accessibilityValue(canUndo || allSelected ? "" : String(localized: "\(selectable) foods", bundle: .app))
            .accessibilityIdentifier("favorites.selectAll.\(section.id)")
        }
        .font(.subheadline).fontWeight(.bold)
        .textCase(nil)
    }
}

// MARK: - Chips

/// A food as a pill you tap to pick, matching the diet screen's chips.
private struct FoodChip: View {
    let item: CatalogItem
    let isSelected: Bool
    var isStarred = false
    /// The diets that hide this food ("Show anyway" lists it greyed, with a mark).
    var hiddenBy: [DietaryPreference] = []
    let onTap: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: onTap) {
            // No tick: picking a food only changes its colour, so the chip keeps its
            // width and nothing jumps to another row.
            HStack(spacing: Spacing.xs) {
                if isStarred && isSelected {
                    Image(systemName: "star.fill").font(.caption2.weight(.bold)).accessibilityHidden(true)
                }
                if !hiddenBy.isEmpty {
                    Image(systemName: FoodDietMark.symbol(for: hiddenBy)).font(.caption2.weight(.bold)).accessibilityHidden(true)
                }
                Text(item.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
            }
            .padding(.horizontal, Spacing.md + 2)
            .frame(minHeight: 44)
            // DESIGN.md chips: surface at rest, the tint when chosen (with the outline).
            .background(isSelected ? Color.brandLight : Color.surface, in: Capsule())
            .foregroundStyle(hiddenBy.isEmpty || isSelected ? Color.labelPrimary : Color.labelSecondary)
            // A food the diet hides keeps a dashed edge until it is added.
            .overlay(Capsule().strokeBorder(Color.labelTertiary, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .opacity(hiddenBy.isEmpty || isSelected ? 0 : 1))
            .selectionOutline(isSelected, cornerRadius: .infinity, showsResting: hiddenBy.isEmpty)
            .opacity(hiddenBy.isEmpty || isSelected ? 1 : 0.7)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isSelected)
        .animation(reduceMotion ? .reducedFade : .snappyValue, value: isSelected)
        .accessibilityIdentifier("favorite.item.\(item.id)")
        .accessibilityLabel(FoodChipSpeech.name(item, starred: isStarred && isSelected) + FoodDietMark.spoken(hiddenBy))
        .accessibilityHint(hiddenBy.isEmpty ? "" : "Your diet hides this food. Adds it anyway.")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A food on "Your list": a star to mark the ones bought most, and a tap to take it off
/// (it stays, unpicked, with a plus to put it back). The leading slot keeps its width
/// either way, so the chips don't reflow.
private struct ListChip: View {
    let item: CatalogItem
    let isSelected: Bool
    let isStarred: Bool
    let onToggle: () -> Void
    let onStar: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            Button(action: isSelected ? onStar : onToggle) {
                Image(systemName: isSelected ? (isStarred ? "star.fill" : "star") : "plus")
                    .font(.footnote.weight(.bold))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 34, height: 44)
                    .padding(.leading, Spacing.xs + 2)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.selection, trigger: isStarred)
            .accessibilityLabel(isStarred ? String(localized: "Remove star from \(item.name.localizedForApp)", bundle: .app) : String(localized: "Star \(item.name.localizedForApp)", bundle: .app))
            .accessibilityHint("Starred foods come first in your weekly groceries")
            .accessibilityHidden(!isSelected)
            .accessibilityIdentifier("favorite.star.\(item.id)")
            Button(action: onToggle) {
                Text(item.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                    .strikethrough(!isSelected, color: Color.labelTertiary)
                    .padding(.trailing, Spacing.md + 2)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("favorite.item.\(item.id)")
            .accessibilityLabel(FoodChipSpeech.name(item, starred: isStarred))
            .accessibilityHint(isSelected ? "Takes it off your list" : "Puts it back on your list")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
        .foregroundStyle(isSelected ? Color.labelPrimary : Color.labelSecondary)
        // DESIGN.md chips: surface when off the list, the tint when on it (with the outline).
        .background(isSelected ? Color.brandLight : Color.surface, in: Capsule())
        .selectionOutline(isSelected, cornerRadius: .infinity)
        .sensoryFeedback(.selection, trigger: isSelected)
        .animation(reduceMotion ? .reducedFade : .snappyValue, value: isSelected)
        .animation(reduceMotion ? nil : .snappyValue, value: isStarred)
    }
}

/// What VoiceOver says for a food chip: the name in the app's language, and "starred" as part
/// of one translated sentence (an English ", starred" was glued on before).
private enum FoodChipSpeech {
    static func name(_ item: CatalogItem, starred: Bool) -> String {
        let name = item.name.localizedForApp
        return starred ? String(localized: "\(name), starred", bundle: .app) : name
    }
}

#Preview {
    NavigationStack { FavoriteFoodsView(vm: OnboardingViewModel()) }
}
