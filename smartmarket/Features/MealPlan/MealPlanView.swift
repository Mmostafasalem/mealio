import SwiftUI
import TipKit

struct MealPlanView: View {
    @Environment(\.scenePhase) private var scenePhase

    @State private var vm = MealPlanViewModel()
    /// One meal open at a time, across every section.
    @State private var expandGroup = ExpandCardGroup()
    /// Last title shown per meal slot, so only titles a new plan changed decode.
    @State private var titleMemory = ScrambleMemory()
    /// Which way the last day change went, so the day slides in from that side.
    @State private var movingForward = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("aiSharingConsent_v1") private var aiSharingConsent = false
    @AppStorage("ownerAISharingConsent_v1") private var ownerAISharingConsent = false

    private var sharingEnabled: Bool {
        OwnerAITestConfiguration.current == nil ? aiSharingConsent : ownerAISharingConsent
    }

    /// Today and the next six days.
    private var days: [Date] {
        let today = Calendar.current.startOfDay(for: Date())
        return (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: today) }
    }

    private func plan(forDay offset: Int) -> MealPlan? {
        if offset == 0, let today = vm.todaysPlan { return today }
        guard days.indices.contains(offset) else { return nil }
        return vm.weekPlans.first { Calendar.current.isDate($0.date, inSameDayAs: days[offset]) }
    }

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(spacing: Spacing.lg) {
                if let message = vm.errorMessage, vm.todaysPlan != nil {
                    // Danger always comes with an icon, never colour alone.
                    Label(message, systemImage: "exclamationmark.circle.fill")
                        .font(.footnote).foregroundStyle(Color.brandDanger)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Spacing.lg)
                }
                DayStrip(days: days, selected: Binding(get: { vm.selectedDay }, set: select),
                         marker: marker(forDay:))
                    .padding(.horizontal, Spacing.lg)
                    .id(TourTarget.dayStrip)
                    .tourTarget(.dayStrip)

                if vm.isGenerating && vm.todaysPlan != nil {
                    HStack(spacing: Spacing.sm) {
                        ProgressView().controlSize(.small)
                        Text("Updating plan…").font(.footnote)
                    }
                    .foregroundStyle(Color.labelSecondary)
                    .transition(.opacity)
                }
                MissingFoodsBanner()
                    .padding(.horizontal, Spacing.lg)

                // Old and new day share one slot, so changing day cross-fades in place
                // instead of stacking both and jumping.
                ZStack(alignment: .top) {
                    dayContent(vm.selectedDay)
                        .id(vm.selectedDay)
                        .transition(dayTransition)
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .simultaneousGesture(daySwipe)
            }
            .padding(.top, Spacing.sm)
            .padding(.bottom, Spacing.xl)
            .animation(reduceMotion ? .reducedFade : .snappyValue, value: vm.isGenerating)
        }
        .tourScrolling([.meals], proxy: proxy)
        }
        .background { GrainyGradient().ignoresSafeArea() }
        .navigationTitle("Meal plan")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink("At home") { StockView() }
                    .accessibilityIdentifier("meals.stock")
                    .tourTarget(.mealsStock)
            }
            NourloToolbarItem()
        }
        // The tour shows today's first meal opened on its "Review recipe and log" button.
        .onChange(of: GuidedTour.shared.current?.id) { _, _ in followTour() }
        .onAppear { followTour() }
        .task {
            if vm.todaysPlan == nil { await vm.loadTodaysPlan() }
            await vm.loadWeekPlans()
        }
        .onReceive(NotificationCenter.default.publisher(for: .mealPlanDidUpdate)) { _ in refreshDay() }
        .onReceive(NotificationCenter.default.publisher(for: .regenerateMealPlan)) { _ in Task { await vm.regenerate() } }
        // A new day (midnight, a time-zone change, or the app opened the next morning):
        // "Today" moves on and the strip starts from the new day.
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in refreshDay() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in refreshDay() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { refreshDay() } }
    }

    /// On Meals, the tour starts from today; at "Review recipe and log" it opens
    /// today's first meal so the button is there to point at.
    private func followTour() {
        guard let step = GuidedTour.shared.current, step.page == .meals else { return }
        if vm.selectedDay != 0 { select(0) }
        if step.target == .reviewRecipe,
           let meal = plan(forDay: 0)?.allMeals.first, let entry = meal.entries.first {
            expandGroup.show("d0|\(meal.title.localizedForApp)#0|\(entry.id)", animated: !reduceMotion)
        } else if step.target == .mealCard || step.target == .dayStrip {
            expandGroup.show(nil, animated: !reduceMotion)
        }
    }

    private func refreshDay() {
        Task {
            await vm.loadTodaysPlan()
            await vm.loadWeekPlans()
        }
    }

    // MARK: - Changing day

    private func select(_ day: Int) {
        guard day != vm.selectedDay, (0..<7).contains(day) else { return }
        movingForward = day > vm.selectedDay
        // Each day's meals start folded; the open one belonged to the old day.
        expandGroup.show(nil, animated: false)
        withAnimation(reduceMotion ? .reducedFade : .smoothCard) { vm.selectedDay = day }
    }

    /// A short slide toward the new day with a cross-fade; Reduce Motion: a fade.
    private var dayTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let shift: CGFloat = 36
        return .asymmetric(
            insertion: .offset(x: movingForward ? shift : -shift).combined(with: .opacity),
            removal: .offset(x: movingForward ? -shift : shift).combined(with: .opacity))
    }

    /// A clearly sideways swipe on the meals moves to the next or previous day.
    private var daySwipe: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                let dx = value.translation.width, dy = value.translation.height
                guard abs(dx) > 70, abs(dx) > abs(dy) * 2 else { return }
                select(vm.selectedDay + (dx < 0 ? 1 : -1))
            }
    }

    private func marker(forDay offset: Int) -> DayStrip.Marker {
        var marker = DayStrip.Marker()
        guard let plan = plan(forDay: offset) else { return marker }
        marker.missing = plan.allMeals.contains { $0.entries.contains { !($0.missing ?? []).isEmpty } }
        marker.logged = offset == 0 && !FoodLogStore.shared.entries.isEmpty
        return marker
    }

    // MARK: - One day

    @ViewBuilder
    private func dayContent(_ offset: Int) -> some View {
        if vm.isGenerating && vm.todaysPlan == nil {
            SkeletonMealPlanContent()
        } else if let errorMessage = vm.errorMessage, vm.todaysPlan == nil {
            ErrorStateView(message: errorMessage) { Task { await vm.loadTodaysPlan() } }
                .padding(.top, Spacing.xxl)
        } else if let plan = plan(forDay: offset) {
            dayPlan(plan, offset: offset)
        } else if vm.todaysPlan != nil {
            EmptyStateView(icon: "calendar", title: "Nothing planned for this day",
                           message: "Regenerate to plan the whole week from your shopping list and the food At home.",
                           actionTitle: "Regenerate plan") { Task { await vm.regenerate() } }
                .padding(.top, Spacing.xl)
        } else {
            EmptyStateView(icon: "fork.knife", title: "No meal plan yet",
                           message: "Generate a plan tailored to your goals and favourite foods.",
                           actionTitle: "Generate plan") { Task { await vm.loadTodaysPlan() } }
                .padding(.top, Spacing.xxl)
        }
    }

    private func dayPlan(_ plan: MealPlan, offset: Int) -> some View {
        VStack(spacing: Spacing.md) {
            DaySummary(plan: plan, isToday: offset == 0)
            // Once, above today's meals, until a meal's review is first opened.
            if offset == 0 { TipView(MealReviewTip(), arrowEdge: .bottom) }
            // New identity per plan content, so a regenerated plan cross-fades in.
            VStack(spacing: Spacing.md) {
                ForEach(Array(plan.allMeals.enumerated()), id: \.offset) { index, meal in
                    MealSectionCard(title: meal.title, sfSymbol: meal.sfSymbol, entries: meal.entries,
                                    dayKey: "d\(offset)", isToday: offset == 0,
                                    expandGroup: expandGroup, titleMemory: titleMemory)
                        .modifier(FirstMealTarget(isFirst: index == 0))
                }
            }
            .id(planGenerationToken(plan))
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 6)))

            if offset == 0 {
                if !plan.agentNotes.isEmpty { WhyThisPlanCard(notes: plan.agentNotes) }
                if !vm.recommendations.isEmpty {
                    RecommendationsSection(items: vm.recommendations,
                                           onAdd: { vm.addToGroceryList([$0]) },
                                           onAddAll: { vm.addToGroceryList($0) })
                }
            }

            // One plan covers the whole week, so this rebuilds every day.
            RegenerateButton(isGenerating: vm.isGenerating) {
                Task { await vm.regenerate() }
            }
            .id(TourTarget.regenerate)
            .tourTarget(.regenerate)
            .padding(.top, Spacing.xs)
            if let notice = vm.notice {
                Text(notice).font(.footnote).foregroundStyle(Color.labelSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("meals.regenerateNotice")
            }

            Text("Calorie & macro values are estimates and may vary by product and preparation.")
                .font(.caption)
                .foregroundStyle(Color.labelSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, Spacing.xs)
        }
        .padding(.horizontal, Spacing.lg)
        .animation(reduceMotion ? .reducedFade : .smoothCard, value: planGenerationToken(plan))
        // A new plan starts with every meal folded.
        .onChange(of: planGenerationToken(plan)) { _, _ in expandGroup.show(nil, animated: false) }
    }

    /// Changes only when the plan's meals change (not on a reload of the same plan).
    private func planGenerationToken(_ plan: MealPlan) -> String {
        plan.allMeals
            .flatMap { meal in meal.entries.map { "\(meal.title.localizedForApp):\($0.foodName):\($0.portionG)" } }
            .joined(separator: "|")
    }
}

// MARK: - Day strip

/// Today and the next six days as compact date chips; the chosen day is filled,
/// today is outlined. A pink dot: a meal uses food you don't have yet; a green dot:
/// something is logged today.
private struct DayStrip: View {
    struct Marker { var missing = false; var logged = false }

    let days: [Date]
    @Binding var selected: Int
    let marker: (Int) -> Marker

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                ScrollView(.horizontal, showsIndicators: false) {
                    chips.padding(.vertical, 2)
                }
            } else {
                chips
            }
        }
        .sensoryFeedback(.selection, trigger: selected)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Days")
    }

    private var chips: some View {
        // 4 pt gaps keep seven chips at 44 pt or wider on the narrowest iPhone.
        HStack(spacing: Spacing.xs) {
            ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                chip(index, day)
            }
        }
    }

    private func chip(_ index: Int, _ day: Date) -> some View {
        let isSelected = index == selected
        let isToday = index == 0
        let mark = marker(index)
        return Button { selected = index } label: {
            VStack(spacing: Spacing.xs) {
                Text(day, format: .dateTime.weekday(.narrow))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.labelSecondary)
                Text(day, format: .dateTime.day())
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(Color.labelPrimary)
                HStack(spacing: 3) {
                    Circle().fill(Color.ringProtein).frame(width: 5, height: 5).opacity(mark.logged ? 1 : 0)
                    Circle().fill(Color.progress).frame(width: 5, height: 5).opacity(mark.missing ? 1 : 0)
                }
                .frame(height: 5)
                .accessibilityHidden(true)
            }
            .frame(maxWidth: typeSize.isAccessibilitySize ? nil : .infinity)
            .frame(minWidth: typeSize.isAccessibilitySize ? 72 : 44, minHeight: 62)
            .padding(.vertical, Spacing.xs)
            // The chosen day's accent outline draws itself round it; today, unchosen,
            // keeps a plain ring so it can still be found.
            .background {
                RoundedRectangle(cornerRadius: Radius.tile, style: .continuous)
                    .fill(Color.surface)
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.tile, style: .continuous)
                            .strokeBorder(isToday && !isSelected ? Color.labelSecondary : Color.hairline,
                                          lineWidth: isToday && !isSelected ? 1.5 : 1)
                    }
            }
            .selectionOutline(isSelected, cornerRadius: Radius.tile, showsResting: false)
            .contentShape(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
        }
        .buttonStyle(ScalePressStyle())
        .animation(reduceMotion ? nil : .snappyValue, value: selected)
        .accessibilityLabel(Text(isToday ? "Today, " : "") + Text(day, format: .dateTime.weekday(.wide).day().month(.wide)))
        .accessibilityValue([mark.logged ? "Food logged" : nil, mark.missing ? "Uses food you don't have yet" : nil]
            .compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint("Shows this day's meals")
        .accessibilityIdentifier("meals.day.\(index)")
    }
}

// MARK: - Day summary

/// The chosen day in one line: its name and date, and its planned calories and macros.
private struct DaySummary: View {
    let plan: MealPlan
    let isToday: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At accessibility sizes the totals go under the date instead of squeezing it.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.sm))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(isToday ? "Today" : plan.date.formatted(.dateTime.weekday(.wide)))
                    .font(.sectionTitle)
                    .foregroundStyle(Color.labelPrimary)
                Text(plan.date, format: .dateTime.day().month(.wide))
                    .font(.subheadline)
                    .foregroundStyle(Color.labelSecondary)
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: Spacing.sm) }
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                Text(String(localized: "\((plan.totalCalories).formatted()) kcal", bundle: .app))
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(Color.labelPrimary)
                    .contentTransition(.numericText(value: Double(plan.totalCalories)))
                Text("P \(Int(plan.totalProteinG)) · C \(Int(plan.totalCarbsG)) · F \(Int(plan.totalFatG)) g" as String)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Color.labelSecondary)
                    .accessibilityLabel(String(localized: "Protein \(Int(plan.totalProteinG)) g, carbs \(Int(plan.totalCarbsG)) g, fat \(Int(plan.totalFatG)) g", bundle: .app))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("meals.daySummary")
    }
}

// MARK: - Meal section

private struct MealSectionCard: View {
    let title: String
    let sfSymbol: String
    let entries: [MealEntry]
    /// The day's place in the strip ("d0" today), so each day keeps its own titles.
    let dayKey: String
    let isToday: Bool
    let expandGroup: ExpandCardGroup
    let titleMemory: ScrambleMemory
    @State private var expanded = true
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(spacing: Spacing.sm) {
                if entries.isEmpty {
                    Text("Nothing planned")
                        .font(.footnote).foregroundStyle(Color.labelSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    MealEntryRow(entry: entry, slot: title == "Breakfast" ? .breakfast : title == "Lunch" ? .lunch : title == "Dinner" ? .dinner : .snack,
                                 slotKey: "\(dayKey)|\(title)#\(index)", isToday: isToday,
                                 expandGroup: expandGroup, titleMemory: titleMemory,
                                 showsCalories: entries.count > 1)
                }
            }
            .padding(.top, Spacing.sm)
        } label: {
            let headerLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
                : AnyLayout(HStackLayout(spacing: Spacing.md))
            headerLayout {
                // One neutral icon tile for every meal (DESIGN.md: icon tiles use the fill
                // colour; the accent is for actions and progress, not decoration).
                IconTile(symbol: sfSymbol, size: 36, font: .subheadline.weight(.semibold))
                Text(title).font(.headline)
                    .foregroundStyle(Color.labelPrimary)
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Spacing.sm) }
                Text(String(localized: "\((entries.reduce(0) { $0 + $1.calories }).formatted()) kcal", bundle: .app))
                    .font(.subheadline).foregroundStyle(Color.labelSecondary)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
        }
        .tint(.primary)
        .padding(Spacing.lg)
        .premiumCard(radius: Radius.tile)
    }
}

private struct MealEntryRow: View {
    let entry: MealEntry
    let slot: MealSlot
    /// Stable per slot position ("Lunch#0"), so a new plan's title can decode in.
    let slotKey: String
    /// A later day's meal opens on its recipe; logging is for what you eat today.
    let isToday: Bool
    let expandGroup: ExpandCardGroup
    let titleMemory: ScrambleMemory
    /// False when the meal is its section's only one: the section header shows its kcal.
    var showsCalories = true

    @State private var showReview = false
    @State private var stock = StockStore.shared
    @State private var addedNotice: String?
    @State private var addedTrigger = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var ingredients: [NutritionIngredient] { entry.nutritionIngredients ?? [] }
    private var cardID: String { slotKey + "|" + entry.id }

    private var subtitle: String {
        entry.notes?.isEmpty == false ? entry.notes! : (entry.portionG > 0 ? "\(entry.portionG) g" : "Portion not specified")
    }

    var body: some View {
        ExpandCard(id: cardID, group: expandGroup,
                   accessibilityLabel: String(localized: "\(entry.foodName), \(subtitle), \((entry.calories).formatted()) kcal", bundle: .app),
                   hint: "Shows ingredients, portions and macros", identifier: "mealPlan.meal") { p in
            header(p)
        } detail: {
            detail
        }
        .sheet(isPresented: $showReview) { MealReviewSheet(entry: entry, slot: slot, startOn: isToday ? nil : .recipe) }
    }

    // MARK: Header

    private func header(_ p: Double) -> some View {
        let q = motionClamp(p, 0, 1)
        let rowLayout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            // Top-aligned: the macros and chevron sit beside the meal's name, not floating
            // halfway down a long ingredient summary.
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.md))
        return rowLayout {
            VStack(alignment: .leading, spacing: 2) {
                ScrambleText(text: entry.foodName.localizedForApp, key: slotKey, memory: titleMemory,
                             font: .subheadline.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                // The summary: while open, the ingredients list below says it once instead.
                VStack(alignment: .leading, spacing: 2) {
                    Text(subtitle)
                        .font(.footnote).foregroundStyle(Color.labelSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let missing = entry.missing, !missing.isEmpty {
                        Label(String(localized: "Not in your stock: \(missing.map(\.localizedForApp).joined(separator: ", "))", bundle: .app), systemImage: "cart.badge.plus")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.labelPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .modifier(FoldsAway(progress: ingredients.isEmpty ? 0 : q))
            }
            // The title rides up a little as the card opens.
            .offset(y: -2 * q)
            if !dynamicTypeSize.isAccessibilitySize { Spacer() }
            VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                // The section's header already shows a lone meal's kcal.
                if showsCalories {
                    Text(String(localized: "\((entry.calories).formatted()) kcal", bundle: .app))
                        .font(.footnote).fontWeight(.semibold)
                        .foregroundStyle(Color.labelPrimary).monospacedDigit()
                }
                // The macro summary moves into the details while open (shown there once).
                // Nothing extra when a meal has only an estimated calorie figure.
                // One line each, so the column stays narrow and the meal's name keeps the width.
                if entry.macrosAvailable {
                    VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                        Text("P\(Int(entry.proteinG)) · C\(Int(entry.carbsG)) · F\(Int(entry.fatG))" as String)
                            .font(.caption).foregroundStyle(Color.labelSecondary).monospacedDigit()
                        // Secondary ink: tertiary is for chevrons only (3.9:1 is too faint for text).
                        Text("from ingredients")
                            .font(.caption2).foregroundStyle(Color.labelSecondary)
                    }
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(String(localized: "Calculated from ingredient portions: protein \(Int(entry.proteinG)) g, carbs \(Int(entry.carbsG)) g, fat \(Int(entry.fatG)) g", bundle: .app))
                    .modifier(FoldsAway(progress: q))
                }
            }
            if !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.labelTertiary)
                    // Points to the trailing side, and turns down as the card opens (both ways
                    // round: the mirroring applies to the turn as well, so one angle serves both).
                    .flipsForRightToLeftLayoutDirection(true)
                    .rotationEffect(.degrees(90 * q))
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, Spacing.xs)
    }

    // MARK: Details

    private var detail: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Divider().overlay(Color.hairline)
            if !ingredients.isEmpty {
                // Each ingredient once, with its amount; a missing one is marked on its own row.
                let short = shortfall
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    ForEach(ingredients) { ingredient in
                        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ingredient.food.name)
                                    .font(.subheadline).foregroundStyle(Color.labelPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                                if let need = short[ingredient.food.id] {
                                    Label(need >= ingredient.amount - 0.000001
                                          ? "Not in your stock"
                                          : "Need \(need.rounded().formatted(.number.grouping(.never))) \(ingredient.food.basis.rawValue) more",
                                          systemImage: "cart.badge.plus")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(Color.labelPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            Spacer(minLength: Spacing.sm)
                            Text(String(localized: "\(ingredient.amount.formatted(.number.grouping(.never))) \(ingredient.food.basis.rawValue)", bundle: .app))
                                .font(.footnote.weight(.medium)).foregroundStyle(Color.labelSecondary)
                                .monospacedDigit()
                                .fixedSize()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            macros
            actions
            if let addedNotice {
                Label(addedNotice, systemImage: "checkmark.circle.fill")
                    .font(.footnote).foregroundStyle(Color.labelSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, Spacing.sm)
        .padding(.bottom, Spacing.xs)
    }

    @ViewBuilder private var macros: some View {
        if entry.macrosAvailable {
            // The macro's name in the app's language (it was passed in as English text).
            let chips = [(String(localized: "Protein", bundle: .app), entry.proteinG),
                         (String(localized: "Carbs", bundle: .app), entry.carbsG),
                         (String(localized: "Fat", bundle: .app), entry.fatG)]
            FlowLayout(spacing: Spacing.sm) {
                ForEach(chips, id: \.0) { chip in
                    Text(String(localized: "\(chip.0) \(chip.1.formatted(.number.precision(.fractionLength(0...1)))) g", bundle: .app))
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Color.labelPrimary)
                        .monospacedDigit()
                        .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.xs)
                        .background(Color.surfaceSecondary, in: Capsule())
                }
            }
        }
    }

    private var missing: [NutritionIngredient]? {
        guard entry.macrosAvailable else { return nil }
        if let id = entry.stockOperationID, stock.hasLoggedMeal(id) { return [] }
        return try? stock.missingIngredients(for: ingredients)
    }

    /// How much of each ingredient (by food id) is still to buy. Without a stock check,
    /// the plan's own "missing" names mark the ingredients they name.
    private var shortfall: [String: Double] {
        if let missing {
            return Dictionary(missing.map { ($0.food.id, $0.amount) }, uniquingKeysWith: +)
        }
        let names = (entry.missing ?? []).map { $0.lowercased() }
        guard !names.isEmpty else { return [:] }
        var out: [String: Double] = [:]
        for ingredient in ingredients {
            let food = ingredient.food.name.lowercased()
            if names.contains(where: { name in
                let first = name.split(separator: " ").first.map(String.init) ?? name
                return food.contains(name) || name.contains(food) || food.hasPrefix(first)
            }) {
                out[ingredient.food.id] = ingredient.amount
            }
        }
        return out
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            // One button: the recipe and the review-and-log flow share one sheet.
            actionButton(isToday ? "Review recipe and log" : "View recipe", systemImage: "fork.knife", prominent: true) {
                showReview = true
                if isToday { MealReviewTip().invalidate(reason: .actionPerformed) }
            }
                .accessibilityHint(entry.macrosAvailable ? "Shows how to make it, and reviews the portions to log from stock"
                                                         : "Shows how to make it")
                .accessibilityIdentifier("mealPlan.reviewRecipeLog")
                .id(TourTarget.reviewRecipe)
                .tourTarget(.reviewRecipe)
            if let missing, !missing.isEmpty, entry.stockOperationID != nil {
                actionButton("Add missing ingredients to checklist", systemImage: "cart.badge.plus", prominent: false) {
                    if MealReviewSheet.addMissingToGroceries(entry: entry, missing: missing) {
                        addedNotice = "Missing quantities added to your shopping list."
                        addedTrigger.toggle()
                    }
                }
                .sensoryFeedback(.success, trigger: addedTrigger)
                .accessibilityIdentifier("mealPlan.addMissing")
            }
        }
    }

    private func actionButton(_ title: String, systemImage: String, prominent: Bool,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            // Buttons are pills (DESIGN.md › Components); the main one is the accent, not
            // the progress colour (that one is for things filling up).
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(prominent ? Color.onAccent : Color.labelPrimary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Spacing.lg)
                .padding(.vertical, Spacing.sm)
                .frame(minHeight: 44)
                .background(prominent ? Color.dullPink : Color.surfaceSecondary, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(ScalePressStyle())
    }
}

/// Folds a header line away as its card opens (height and opacity follow `progress`),
/// so what the details say isn't also said above them.
private struct FoldsAway: ViewModifier {
    let progress: Double
    @State private var height: CGFloat?

    func body(content: Content) -> some View {
        let q = motionClamp(progress, 0, 1)
        content
            .fixedSize(horizontal: false, vertical: true)
            .background {
                GeometryReader { g in
                    Color.clear
                        .onAppear { height = g.size.height }
                        .onChange(of: g.size.height) { _, h in height = h }
                }
            }
            .opacity(1 - q)
            .frame(height: height.map { $0 * (1 - q) }, alignment: .top)
            .clipped()
            .accessibilityHidden(q > 0.5)
    }
}

// MARK: - Why this plan

private struct WhyThisPlanCard: View {
    let notes: String
    @State private var expanded = false

    var body: some View {
        // Same card as the meals above it (it was a one-off tinted box).
        DisclosureGroup(isExpanded: $expanded) {
            Text(notes)
                .font(.subheadline)
                .foregroundStyle(Color.labelSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Spacing.sm)
        } label: {
            Label("Why this plan?", systemImage: "info.circle")
                .font(.headline)
                .foregroundStyle(Color.labelPrimary)
        }
        .tint(Color.brandPrimary)
        .padding(Spacing.lg)
        .premiumCard(radius: Radius.tile)
    }
}

// MARK: - Recommendations

private struct RecommendationsSection: View {
    let items: [ShoppingRecommendation]
    let onAdd: (ShoppingRecommendation) -> Void
    let onAddAll: ([ShoppingRecommendation]) -> Void
    /// Cards still in the deck this session (skipped ones just leave it).
    @State private var remaining: [ShoppingRecommendation] = []
    @State private var addedTrigger = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(alignment: .firstTextBaseline) {
                Text("Gaps and recommendations")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if !remaining.isEmpty {
                    Text(String(localized: "\(remaining.count) left", bundle: .app))
                        .font(.caption).foregroundStyle(Color.labelSecondary)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
            }

            SwipeDeck(items: remaining, acceptLabel: "Add to list", skipLabel: "Skip",
                      label: { item in
                          String(localized: "\(item.foodName). \(item.reason). \(Money.format(eur: item.estimatedPrice)). \(PriorityBadge.label(item.priority)) priority", bundle: .app)
                      },
                      onDecide: { item, accepted in
                          if accepted { onAdd(item); addedTrigger.toggle() }
                          remaining.removeAll { $0.id == item.id }
                      }) { item in
                recommendationCard(item)
            } empty: {
                VStack(spacing: Spacing.xs) {
                    Label("All done", systemImage: "checkmark.circle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.labelPrimary)
                    Text("Added items are on your shopping list.")
                        .font(.footnote).foregroundStyle(Color.labelSecondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }

            if remaining.count > 1 {
                Button {
                    addedTrigger.toggle()
                    onAddAll(remaining)
                    remaining = []
                } label: {
                    Label("Add all to checklist", systemImage: "cart.badge.plus")
                        .font(.subheadline).fontWeight(.semibold)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(Color.labelPrimary)
                        .background(Color.surfaceSecondary, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(ScalePressStyle())
            }
        }
        .sensoryFeedback(.success, trigger: addedTrigger)
        .padding(Spacing.lg)
        .premiumCard(radius: Radius.tile)
        .onAppear { if remaining.isEmpty { remaining = items } }
        .onChange(of: items.map(\.id)) { _, _ in remaining = items }
    }

    private func recommendationCard(_ item: ShoppingRecommendation) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.foodName).font(.headline).foregroundStyle(Color.labelPrimary)
                Spacer(minLength: Spacing.sm)
                PriorityBadge(priority: item.priority)
            }
            Text(item.reason)
                .font(.subheadline).foregroundStyle(Color.labelSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Text(String(localized: "est. \(Money.format(eur: item.estimatedPrice))", bundle: .app))
                .font(.footnote).foregroundStyle(Color.labelSecondary)
                .monospacedDigit()
        }
        .padding(Spacing.lg)
        .padding(.top, Spacing.lg)   // room for the Add / Skip stamps
    }
}

private struct PriorityBadge: View {
    let priority: Int

    static func label(_ priority: Int) -> String {
        switch priority {
        case 1: return "High"
        case 2: return "Medium"
        default: return "Low"
        }
    }
    private var label: String { Self.label(priority) }

    /// The word carries the meaning; high priority stands out with the tint, never with
    /// danger red (that one means errors and destructive actions).
    var body: some View {
        Text(label)
            .font(.caption.weight(.semibold))
            .foregroundStyle(priority == 1 ? Color.labelPrimary : Color.labelSecondary)
            .padding(.horizontal, Spacing.sm).padding(.vertical, Spacing.xs)
            .background(priority == 1 ? Color.brandLight : Color.surfaceSecondary, in: Capsule())
            .fixedSize()
    }
}

// MARK: - Regenerate

private struct RegenerateButton: View {
    let isGenerating: Bool
    var idleTitle = "Regenerate plan"
    let onTap: () -> Void

    /// A strong secondary button (fill, ink label, pill, 52 pt): the open meal's
    /// "Review recipe and log" and the missing-foods button are the page's accent actions,
    /// and DESIGN.md keeps one accent button in view.
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: Spacing.sm) {
                if isGenerating {
                    FruitLoader(color: Color.labelPrimary, size: 20)
                } else {
                    Image(systemName: "arrow.clockwise")
                }
                Text(isGenerating ? "Building your plan…" : idleTitle).font(.headline)
            }
            .foregroundStyle(Color.labelPrimary)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Color.surfaceSecondary, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(ScalePressStyle())
        .disabled(isGenerating)
    }
}

// MARK: - States

// MARK: - Skeleton loaders

private struct SkeletonMealPlanContent: View {
    var body: some View {
        VStack(spacing: Spacing.md) {
            ForEach(0..<4, id: \.self) { _ in SkeletonMealSection() }
            // Placeholder for regenerate button
            Capsule()
                .fill(Color.surfaceSecondary)
                .frame(height: 52)
        }
        .padding(.horizontal, Spacing.lg)
        // One band across the whole placeholder, not one animation per bar.
        .shimmer()
        .accessibilityHidden(true)
    }
}

private struct SkeletonMealSection: View {
    var body: some View {
        // The same shape as a loaded meal card: icon tile, title and kcal, two meals.
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(spacing: Spacing.md) {
                RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)
                    .fill(Color.surfaceSecondary)
                    .frame(width: 36, height: 36)
                Capsule()
                    .fill(Color.surfaceSecondary)
                    .frame(width: 110, height: 15)
                Spacer()
                Capsule()
                    .fill(Color.surfaceSecondary)
                    .frame(width: 55, height: 13)
            }
            ForEach(0..<2, id: \.self) { i in
                HStack(spacing: Spacing.md) {
                    Capsule()
                        .fill(Color.surfaceSecondary)
                        .frame(width: i == 0 ? 160 : 120, height: 13)
                    Spacer()
                    Capsule()
                        .fill(Color.surfaceSecondary)
                        .frame(width: 48, height: 13)
                }
            }
        }
        .padding(Spacing.lg)
        .premiumCard(radius: Radius.tile)
    }
}

#Preview {
    NavigationStack { MealPlanView() }
}

/// Shown when the plan uses foods that aren't on the Shopping list or At home: what they
/// are, and one tap to put them on the list, each with the meal it's for (the plan is rebuilt).
private struct MissingFoodsBanner: View {
    @State private var appState = AppState.shared
    @State private var added = 0

    /// Each missing food once, with the first meal that needs it (the reason the list shows, N10).
    private var missing: [(id: String, name: String, reason: String)] {
        guard let plan = appState.weeklyMealPlan else { return [] }
        var seen = Set<String>(), out: [(String, String, String)] = []
        for (label, day) in plan.allDays {
            let meals: [(MealSlot, MealItem?)] = [(.breakfast, day.pusryciai), (.lunch, day.pietus), (.dinner, day.vakariene), (.snack, day.uzkandziai)]
            for (slot, meal) in meals {
                guard let meal else { continue }
                for (i, id) in (meal.missingCatalogIds ?? []).enumerated() where seen.insert(id).inserted {
                    out.append((id, meal.missing?.indices.contains(i) == true ? meal.missing![i] : id,
                                Self.reason(day: label, slot: slot)))
                }
            }
        }
        return out
    }

    /// "For Tuesday's dinner", as whole sentences so every language can say them.
    static func reason(day: String, slot: MealSlot) -> String {
        let name = day.localizedForApp
        switch slot {
        case .breakfast: return String(localized: "For \(name)'s breakfast", bundle: .app)
        case .lunch: return String(localized: "For \(name)'s lunch", bundle: .app)
        case .dinner: return String(localized: "For \(name)'s dinner", bundle: .app)
        default: return String(localized: "For \(name)'s snack", bundle: .app)
        }
    }

    var body: some View {
        let missing = missing
        if !missing.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Label("Some meals use food you don't have yet", systemImage: "cart.badge.plus")
                    .font(.headline)
                    .foregroundStyle(Color.labelPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(String(localized: "Not on your shopping list or At home: \(missing.map { $0.name.localizedForApp }.joined(separator: ", ")). Add them so the plan is made from your own kitchen.", bundle: .app))
                    .font(.footnote).foregroundStyle(Color.labelSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    for m in missing {
                        // Combined with what's already on the list; tapping again adds nothing twice.
                        if let item = CatalogItem.byID[m.id] { ShoppingCartService.shared.ensure(item, reason: m.reason) }
                    }
                    AgentLoop.rebuildPlanNow()
                    added &+= 1
                } label: {
                    // A dark button (DESIGN.md: strong secondary action), so the open meal's
                    // "Review recipe and log" stays the one accent button in view.
                    Label(String(localized: "Add \(missing.count) to shopping list", bundle: .app), systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, Spacing.lg).frame(minHeight: 44)
                        .background(Color.labelPrimary, in: Capsule())
                        .foregroundStyle(Color.surfaceGrouped)
                        .contentShape(Capsule())
                }
                .padding(.top, Spacing.xs)
                .buttonStyle(ScalePressStyle())
                .accessibilityIdentifier("meals.addMissing")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.lg)
            .premiumCard(radius: Radius.tile)
            .sensoryFeedback(.success, trigger: added)
            .accessibilityElement(children: .contain)
        }
    }
}

/// The first meal of the day is the one the tour points at.
private struct FirstMealTarget: ViewModifier {
    let isFirst: Bool
    func body(content: Content) -> some View {
        if isFirst { content.id(TourTarget.mealCard).tourTarget(.mealCard) } else { content }
    }
}
