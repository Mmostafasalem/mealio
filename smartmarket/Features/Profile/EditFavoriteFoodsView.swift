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
        .background(Color.surfaceGrouped.ignoresSafeArea())
        .searchable(text: $query, prompt: "Search \(CatalogItem.countText(offered.count)) foods")
        .onChange(of: query)            { _, _ in scheduleFilter() }
        .onChange(of: selectedCategory) { _, _ in scheduleFilter() }
        .onChange(of: vm.selectedPreferences) { _, _ in rebuild() }
        .onChange(of: showsHidden) { _, _ in rebuild() }
        .onAppear { rebuild() }
        .confirmationDialog(allergyQuestion.map { "Add \($0.name) anyway?" } ?? "", isPresented: Binding(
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
                        Text(selectedOnly == nil ? "\(vm.favoriteFoodIDs.count) selected" as String : "Show all")
                            .font(.caption).fontWeight(.semibold)
                            .foregroundStyle(selectedOnly == nil ? Color.brandPrimary : Color.onAccent)
                            .padding(.horizontal, selectedOnly == nil ? 0 : 10).padding(.vertical, 4)
                            .background(selectedOnly == nil ? Color.clear : Color.dullPink, in: Capsule())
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
            HStack(spacing: 8) {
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
            .padding(.horizontal, 20).padding(.vertical, 10)
        }
        .background(Color.surfaceGrouped)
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
                        .filter { query.isEmpty || $0.name.lowercased().contains(query.lowercased()) }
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
        .scrollDismissesKeyboard(.immediately)
    }

    /// What the diet took out, said plainly, with a way to list those foods anyway.
    private var hiddenRow: some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Label {
                    Text(showsHidden
                         ? "Showing foods your diet hides. They are greyed and marked; tap one to add it anyway."
                         : "Hidden for your diet: \(hidden.summary)")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: showsHidden ? "eye" : "eye.slash")
                }
                .font(.footnote)
                .foregroundStyle(Color.labelSecondary)
                .accessibilityIdentifier("favorites.hiddenLine")
                Button(showsHidden ? "Hide them again" : "Show anyway") {
                    withAnimation(.snappy) { showsHidden.toggle() }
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
            HStack(spacing: 8) {
                SectionHeader(section: sec, selectedIDs: vm.favoriteFoodIDs)
                selectAllButton(items, label: "all \(sec.title)")
                    .accessibilityIdentifier("favorites.selectAll.\(sec.id)")
            }
        }
    }

    private func subgroupHeader(_ title: String, items: [CatalogItem]) -> some View {
        let picked = items.filter { vm.favoriteFoodIDs.contains($0.id) }.count
        return HStack(spacing: 8) {
            Text(title).font(.subheadline.weight(.bold)).foregroundStyle(Color.labelPrimary)
            Text("\(picked) of \(items.count)" as String).font(.caption).foregroundStyle(Color.labelSecondary)
                .monospacedDigit()
            Spacer()
            selectAllButton(items, label: title)
                .accessibilityIdentifier("favorites.selectAll.\(title)")
        }
        .padding(.top, 6)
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
            withAnimation(.snappy) { vm.setFavorites(items, selected: !allPicked) }
            if allPicked {
                exceptions.subtract(items.map(\.id))
                DietExceptions.save(exceptions.intersection(vm.favoriteFoodIDs))
            }
            if allPicked, !starred.isDisjoint(with: items.map(\.id)) {
                starred.subtract(items.map(\.id))
                StarredFoods.save(starred)
            }
        } label: {
            Text(allPicked ? "Clear" : "Select all")
                .font(.caption.weight(.semibold))
                .foregroundStyle(allPicked ? Color.labelSecondary : Color.brandPrimary)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Color(.tertiarySystemFill), in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .textCase(nil)
        .accessibilityLabel(allPicked ? "Clear \(label)" : "Select \(label)")
    }

    private func scheduleFilter() {
        filterTask?.cancel()
        filterTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 100_000_000)
            guard !Task.isCancelled else { return }
            var base = offered
            if let id = selectedCategory { base = sections.first { $0.id == id }?.items ?? [] }
            let q = query.lowercased()
            if !q.isEmpty { base = base.filter { $0.name.lowercased().contains(q) } }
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
                .padding(.horizontal, 14).padding(.vertical, 6)
                .background(isSelected ? Color.dullPink : Color(.tertiarySystemFill))
                .foregroundStyle(isSelected ? Color.onAccent : Color.labelPrimary)
                .clipShape(Capsule())
                // The chip stays small; the tap area is 44 pt.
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
    private var count: Int {
        section.items.filter { selectedIDs.contains($0.id) }.count
    }
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: section.symbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.labelPrimary)
            Text(section.title)
            Spacer()
            if count > 0 {
                Text("\(count)" as String).font(.caption2).fontWeight(.bold).foregroundStyle(Color.onAccent)
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Color.dullPink, in: Capsule())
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        HStack(spacing: 14) {
            Button(action: onTap) {
                HStack(spacing: 14) {
                    Circle()
                        .fill(Color.labelPrimary.opacity(0.18))
                        .frame(width: 32, height: 32)
                        .overlay(Image(systemName: item.category.symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.labelPrimary))
                    VStack(alignment: .leading, spacing: 2) {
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
            .accessibilityLabel(item.name + (isStarred ? ", starred" : "") + FoodDietMark.spoken(hiddenBy))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityAction(named: isStarred ? "Remove star" : "Star", onStar)
            // A star for the foods bought most, its own 44 pt button.
            Button(action: onStar) {
                Image(systemName: isStarred ? "star.fill" : "star")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(isStarred ? Color.brandAmber : Color(.tertiaryLabel))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityHidden(true)
            .accessibilityIdentifier("favorites.star.\(item.id)")
            Button(action: onTap) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(isSelected ? Color.dullPink : Color(.tertiaryLabel))
                    .contentTransition(.symbolEffect(.replace))
                    .animation(reduceMotion ? .none : .snappyValue, value: isSelected)
                    .frame(minWidth: 32, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityHidden(true)
        }
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}

#Preview {
    NavigationStack { EditFavoriteFoodsView(vm: ProfileViewModel()) }
}
