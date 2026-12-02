import SwiftUI

struct EditFavoriteFoodsView: View {

    @Bindable var vm: ProfileViewModel
    @State private var query = ""
    /// The open section's id (`FoodSection.id`); nil shows every section.
    @State private var selectedCategory: String? = nil
    @State private var displayItems: [CatalogItem] = CatalogItem.all
    @State private var filterTask: Task<Void, Never>?
    /// The foods shown while "N selected" is on: the selection when it was tapped, so a
    /// food unticked by mistake stays in the list and can be ticked again.
    @State private var selectedOnly: Set<String>? = nil
    /// Foods starred as the ones bought most (saved straight away).
    @State private var starred: Set<String> = StarredFoods.load()

    /// Only what the diet allows is offered, with the same rule as onboarding (`FoodChoices`);
    /// worked out when the screen opens and when the diet or "Show anyway" changes, not on every tap.
    @State private var sections: [FoodSection] = []
    /// What the diet took out, and whether those foods are listed anyway (marked).
    @State private var hidden = HiddenFoods(sections: [], items: [])
    @State private var hiddenIDs: Set<String> = []
    @State private var showsHidden = false
    /// Foods added although the diet hides them (saved straight away).
    @State private var exceptions: Set<String> = DietExceptions.load()
    /// A food an allergy rules out, waiting for "Add anyway".
    @State private var allergyQuestion: CatalogItem?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var offered: [CatalogItem] { sections.flatMap(\.items) }

    private func rebuild() {
        sections = FoodChoices.sections(diets: vm.selectedPreferences, includingHidden: showsHidden)
        hidden = FoodChoices.hidden(diets: vm.selectedPreferences)
        hiddenIDs = Set(hidden.items.map(\.id))
        if hidden.isEmpty { showsHidden = false }
        scheduleFilter()
    }

    private func hidingDiets(_ item: CatalogItem) -> [DietaryPreference] {
        hiddenIDs.contains(item.id) ? vm.selectedPreferences.conflicting(item, owned: true) : []
    }

    /// Picks or unpicks a food; one the diet hides is remembered as added on purpose, and
    /// an allergy asks first.
    private func pick(_ item: CatalogItem, confirmed: Bool = false) {
        let adding = !vm.favoriteFoodIDs.contains(item.id)
        if adding, !confirmed, hidingDiets(item).contains(where: \.isAllergy) {
            allergyQuestion = item
            return
        }
        vm.toggleFavorite(item)
        if adding, hiddenIDs.contains(item.id) { exceptions.insert(item.id) } else { exceptions.remove(item.id) }
        DietExceptions.save(exceptions.intersection(vm.favoriteFoodIDs))
        if !adding, starred.remove(item.id) != nil { StarredFoods.save(starred) }
    }

    var body: some View {
        VStack(spacing: 0) {
            categoryStrip
            itemList
        }
        .background { GrainyGradient().ignoresSafeArea() }
        .searchable(text: $query, prompt: String(localized: "Search \(CatalogItem.countText(offered.count)) foods", bundle: .app))
        .onChange(of: query)            { _, _ in scheduleFilter() }
        .onChange(of: selectedCategory) { _, _ in scheduleFilter() }
        .onChange(of: vm.selectedPreferences) { _, _ in rebuild() }
        .onChange(of: showsHidden) { _, _ in rebuild() }
        .onAppear { rebuild() }
        .confirmationDialog(allergyQuestion.map { String(localized: "Add \($0.name) anyway?", bundle: .app) } ?? "", isPresented: Binding(
            get: { allergyQuestion != nil }, set: { if !$0 { allergyQuestion = nil } }), titleVisibility: .visible) {
            Button("Add anyway", role: .destructive) {
                if let item = allergyQuestion { pick(item, confirmed: true) }
                allergyQuestion = nil
            }
            Button("Cancel", role: .cancel) { allergyQuestion = nil }
        } message: {
            if let item = allergyQuestion { Text(FoodDietMark.allergyWarning(for: item, diets: hidingDiets(item))) }
        }
        .navigationTitle("Favourite foods")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if vm.favoriteFoodIDs.count > 0 || selectedOnly != nil {
                    Button {
                        selectedOnly = selectedOnly == nil ? vm.favoriteFoodIDs : nil
                    } label: {
                        Text(selectedOnly == nil ? String(localized: "\(vm.favoriteFoodIDs.count) selected", bundle: .app) : "Show all")
                            .font(.footnote).fontWeight(.semibold)
                            .monospacedDigit()
                            .foregroundStyle(Color.labelPrimary)
                            .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.xs)
                            // Tint while the list is narrowed to the picked foods, like a selected chip.
                            .background(selectedOnly == nil ? Color.clear : Color.brandLight, in: Capsule())
                    }
                    .accessibilityIdentifier("favorites.selectedOnly")
                    .accessibilityHint(selectedOnly == nil ? "Shows only the foods you picked" : "Shows every food again")
                }
            }
        }
        .onDisappear { vm.save() }
    }

    // MARK: - Category strip

    private var categoryStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.sm) {
                CategoryChip(label: "All", isSelected: selectedCategory == nil && selectedOnly == nil) {
                    selectedCategory = nil; selectedOnly = nil
                }
                ForEach(sections) { sec in
                    CategoryChip(label: sec.title, isSelected: selectedCategory == sec.id && selectedOnly == nil) {
                        selectedOnly = nil
                        selectedCategory = (selectedCategory == sec.id) ? nil : sec.id
                    }
                }
            }
            .padding(.horizontal, Spacing.lg).padding(.vertical, Spacing.xs)
        }
        .overlay(Divider(), alignment: .bottom)
    }

    // MARK: - List

    private func favoriteRow(_ item: CatalogItem) -> some View {
        ItemRow(item: item, isSelected: vm.favoriteFoodIDs.contains(item.id), isStarred: starred.contains(item.id),
                hiddenBy: hidingDiets(item),
                onTap: { pick(item) },
                onStar: {
                    if starred.remove(item.id) == nil {
                        // Starring picks the food too (a hidden one goes through the same question).
                        if !vm.favoriteFoodIDs.contains(item.id) { pick(item) }
                        if vm.favoriteFoodIDs.contains(item.id) { starred.insert(item.id) }
                    }
                    StarredFoods.save(starred)
                })
    }

    private var itemList: some View {
        List {
            if !hidden.isEmpty && selectedOnly == nil { hiddenRow }
            if let chosen = selectedOnly {
                // Only the foods picked, grouped like the full list.
                ForEach(sections) { sec in
                    let items = sec.items.filter { chosen.contains($0.id) }
                        .filter { CatalogSearch.matches($0, readings: CatalogSearch.readings(of: query)) }
                    if !items.isEmpty { categorySection(sec, items: items) }
                }
            } else if displayItems.isEmpty {
                Text("No foods match your search.")
                    .foregroundStyle(Color.labelSecondary)
                    .listRowBackground(Color.clear)
            } else if query.isEmpty {
                // Grouped by section, then by what the food is (Chicken, Pork, Beef …).
                ForEach(sections.filter { selectedCategory == nil || $0.id == selectedCategory }) { sec in
                    categorySection(sec, items: sec.items)
                }
            } else {
                Section {
                    ForEach(displayItems, content: favoriteRow)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
    }

    /// What the diet took out, said plainly, with a way to list those foods anyway.
    private var hiddenRow: some View {
        Section {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Label {
                    Text(showsHidden
                         ? "Showing foods your diet hides. They are greyed and marked; tap one to add it anyway."
                         : String(localized: "Hidden for your diet: \(hidden.summary)", bundle: .app))
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: showsHidden ? "eye" : "eye.slash")
                }
                .font(.footnote)
                .foregroundStyle(Color.labelSecondary)
                .accessibilityIdentifier("favorites.hiddenLine")
                Button(showsHidden ? "Hide them again" : "Show anyway") {
                    withAnimation(reduceMotion ? .reducedFade : .snappyValue) { showsHidden.toggle() }
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.brandPrimary)
                .buttonStyle(.borderless)
                .frame(minHeight: 44)
                .accessibilityIdentifier("favorites.showHidden")
            }
        }
    }

    /// One section: a header with "Select all" for the whole section, then its
    /// subgroups, each with its own heading and "Select all".
    private func categorySection(_ sec: FoodSection, items: [CatalogItem]) -> some View {
        let groups = CatalogSubgroups.groups(of: items, in: sec.category)
        return Section {
            ForEach(groups, id: \.title) { group in
                if groups.count > 1 { subgroupHeader(group.title, items: group.items) }
                ForEach(group.items, content: favoriteRow)
            }
        } header: {
            HStack(spacing: Spacing.sm) {
                SectionHeader(section: sec, selectedIDs: vm.favoriteFoodIDs)
                selectAllButton(items, label: String(localized: "all \(sec.title.localizedForApp)", bundle: .app))
                    .accessibilityIdentifier("favorites.selectAll.\(sec.id)")
            }
        }
    }

    private func subgroupHeader(_ title: String, items: [CatalogItem]) -> some View {
        let picked = items.filter { vm.favoriteFoodIDs.contains($0.id) }.count
        return HStack(spacing: Spacing.sm) {
            Text(title).font(.subheadline.weight(.bold)).foregroundStyle(Color.labelPrimary)
            Text(String(localized: "\(picked) of \(items.count)", bundle: .app)).font(.caption).foregroundStyle(Color.labelSecondary)
                .monospacedDigit()
            Spacer()
            selectAllButton(items, label: title)
                .accessibilityIdentifier("favorites.selectAll.\(title)")
        }
        // Trailing as the section header's, so the two "Select all" buttons share one edge.
        .listRowInsets(EdgeInsets(top: Spacing.xs, leading: Spacing.lg, bottom: 0, trailing: Spacing.lg))
        .listRowBackground(Color.surface.opacity(0.6))
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isHeader)
    }

    /// "Select all" when anything in the group is unpicked, otherwise "Clear".
    private func selectAllButton(_ items: [CatalogItem], label: String) -> some View {
        // "Select all" never adds a food the diet hides: those are added one at a time.
        let items = items.filter { !hiddenIDs.contains($0.id) || vm.favoriteFoodIDs.contains($0.id) }
        let allPicked = !items.isEmpty && items.allSatisfy { vm.favoriteFoodIDs.contains($0.id) }
        return Button {
            withAnimation(reduceMotion ? .reducedFade : .snappyValue) { vm.setFavorites(items, selected: !allPicked) }
            if allPicked {
                exceptions.subtract(items.map(\.id))
                DietExceptions.save(exceptions.intersection(vm.favoriteFoodIDs))
            }
            if allPicked, !starred.isDisjoint(with: items.map(\.id)) {
                starred.subtract(items.map(\.id))
                StarredFoods.save(starred)
            }
        } label: {
            Text(allPicked ? AppLocalization.translate("Clear", context: "selection") : "Select all".localizedForApp)
                .font(.caption.weight(.semibold))
                .foregroundStyle(allPicked ? Color.labelSecondary : Color.brandPrimary)
                .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.xs)
                .background(Color.surfaceSecondary, in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .textCase(nil)
        .accessibilityLabel(allPicked ? String(localized: "Clear \(label)", bundle: .app) : String(localized: "Select \(label)", bundle: .app))
    }

    private func scheduleFilter() {
        filterTask?.cancel()
        filterTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 100_000_000)
            guard !Task.isCancelled else { return }
            var base = offered
            if let id = selectedCategory { base = sections.first { $0.id == id }?.items ?? [] }
            let q = query.lowercased()
            if !q.isEmpty { base = CatalogSearch.filter(base, query: q) }
            displayItems = base
        }
    }
}

// MARK: - Subviews (private, local copies)

private struct CategoryChip: View {
    let label: String
    let isSelected: Bool
    let onTap: () -> Void
    var body: some View {
        Button(action: onTap) {
            Text(label)
                .font(.subheadline)
                .padding(.horizontal, Spacing.md)
                // DESIGN chip: a 36 pt pill, tint when selected, inside a 44 pt tap area.
                .frame(minHeight: 36)
                .background(isSelected ? Color.brandLight : Color.surfaceSecondary, in: Capsule())
                .foregroundStyle(Color.labelPrimary)
                .selectionOutline(isSelected, cornerRadius: .infinity, showsResting: false)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Colour-only change, so it stays animated under Reduce Motion.
        .animation(.snappyValue, value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SectionHeader: View {
    let section: FoodSection
    let selectedIDs: Set<String>
    @ScaledMetric(relativeTo: .footnote) private var badgeHeight: CGFloat = 18
    private var count: Int {
        section.items.filter { selectedIDs.contains($0.id) }.count
    }
    var body: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: section.symbol).font(.footnote.weight(.semibold)).foregroundStyle(Color.labelPrimary)
                .accessibilityHidden(true)
            Text(section.title)
            Spacer()
            if count > 0 {
                Text("\(count)" as String).font(.caption2).fontWeight(.bold).monospacedDigit().foregroundStyle(Color.onAccent)
                    .padding(.horizontal, Spacing.sm)
                    .frame(minWidth: badgeHeight, minHeight: badgeHeight)
                    .background(Color.dullPink, in: Capsule())
                    .accessibilityLabel(String(localized: "\(count) picked", bundle: .app))
            }
        }
        .font(.footnote).fontWeight(.semibold).foregroundStyle(Color.labelSecondary).textCase(nil)
    }
}

private struct ItemRow: View {
    let item: CatalogItem
    let isSelected: Bool
    let isStarred: Bool
    /// The diets that hide this food ("Show anyway" lists it greyed, with a mark).
    var hiddenBy: [DietaryPreference] = []
    let onTap: () -> Void
    let onStar: () -> Void
    @ScaledMetric(relativeTo: .body) private var tile: CGFloat = 32
    var body: some View {
        HStack(spacing: Spacing.md) {
            Button(action: onTap) {
                HStack(spacing: Spacing.md) {
                    Circle()
                        .fill(Color.surfaceSecondary)
                        .frame(width: min(tile, 48), height: min(tile, 48))
                        .overlay(Image(systemName: item.category.symbol).font(.footnote.weight(.medium)).foregroundStyle(Color.labelPrimary))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                        Text(item.name).font(.body)
                            .foregroundStyle(hiddenBy.isEmpty || isSelected ? Color.labelPrimary : Color.labelSecondary)
                        if !hiddenBy.isEmpty { FoodDietBadge(diets: hiddenBy) }
                    }
                    Spacer()
                }
                .opacity(hiddenBy.isEmpty || isSelected ? 1 : 0.75)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            // Translated name and "starred" (they were glued English).
            .accessibilityLabel((isStarred ? String(localized: "\(item.name.localizedForApp), starred", bundle: .app)
                                           : item.name.localizedForApp) + FoodDietMark.spoken(hiddenBy))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityAction(named: isStarred ? "Remove star" : "Star", onStar)
            // A star for the foods bought most, its own 44 pt button.
            Button(action: onStar) {
                Image(systemName: isStarred ? "star.fill" : "star")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isStarred ? Color.brandAmber : Color.labelTertiary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityHidden(true)
            .accessibilityIdentifier("favorites.star.\(item.id)")
        }
        // No tick: a picked food gets the app's drawn outline.
        .padding(.leading, Spacing.sm)
        .padding(.vertical, Spacing.xs / 2)
        .selectionOutline(isSelected, cornerRadius: Radius.chip, showsResting: false)
        .sensoryFeedback(.selection, trigger: isSelected)
        // The star is already 44 pt; the list's own row padding made each food 70 pt tall.
        .listRowInsets(EdgeInsets(top: Spacing.xs / 2, leading: Spacing.sm, bottom: Spacing.xs / 2, trailing: Spacing.xs))
    }
}

#Preview {
    NavigationStack { EditFavoriteFoodsView(vm: ProfileViewModel()) }
}
