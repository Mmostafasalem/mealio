import SwiftUI

struct HomeView: View {

    /// Profile opens from the avatar in the header (and from quick actions).
    @State private var showProfile = false
    @State private var reminders = ReminderStore.shared
    @State private var loop = DailyLoopStore.shared
    /// Daily quests are optional and off for new people (UX review N15).
    @State private var quests = DailyQuestsSetting.shared
    @State private var showStock = false
    /// Nourlo's one-line hello, once for new people (UX review N06, instead of the tour).
    @State private var showWelcome = NourloWelcome.shouldShow()
    @State private var quickActions = QuickActionsCenter.shared

    @State private var vm = HomeViewModel()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Shown for a moment after the connection comes back.
    @State private var showBackOnline = false

    /// Today's reminders whose time has come, as a pile of cards. Tap to fan
    /// them out, tap one to act on it, swipe one away to dismiss it. Meals
    /// already logged today have nothing left to remind about.
    @ViewBuilder
    private var dueReminders: some View {
        let loggedSlots = vm.loggedSlots
        // Only reminders for features the person uses: workouts, or meals to log.
        let due = reminders.due(now: vm.now, loggedSlots: loggedSlots)
            .filter { FeatureLayout.offersReminder($0.kind, AppState.shared.enabledFeatures) }
        if !due.isEmpty {
            NotificationStack(
                notices: due.map { StackNotice(id: $0.id, symbol: $0.symbol, title: $0.title, body: $0.message, detail: $0.timeText) },
                title: "Reminders",
                onOpen: { notice in
                    guard let reminder = due.first(where: { $0.id == notice.id }) else { return }
                    reminders.dismiss(reminder)
                    if reminder.kind == .workout {
                        NotificationCenter.default.post(name: .openTrain, object: nil)
                    } else {
                        vm.openLog(slot: reminder.mealSlot)
                    }
                },
                onDismiss: { notice in
                    if let reminder = due.first(where: { $0.id == notice.id }) { reminders.dismiss(reminder) }
                },
                onClearAll: { reminders.dismissAllDue(now: vm.now, loggedSlots: loggedSlots) })
            .accessibilityIdentifier("home.dueReminders")
        }
    }

    private func closeWelcome() {
        NourloWelcome.dismiss()
        NourloTips.welcomeDone()   // Home's own tip may show now
        withAnimation(reduceMotion ? .reducedFade : .snappyValue) { showWelcome = false }
    }

    /// What the person uses Nourlo for (onboarding, Profile › Features).
    private func has(_ feature: AppFeature) -> Bool { AppState.shared.isEnabled(feature) }
    private var showsStock: Bool { FeatureLayout.showsStock(AppState.shared.enabledFeatures) }
    /// The microphone sits beside Log food on the calorie card.
    private var showsVoice: Bool { FeatureLayout.showsVoice(AppState.shared.enabledFeatures) }

    private var rows: [FeatureLayout.HomeRow] {
        FeatureLayout.homeRows(AppState.shared.enabledFeatures, questsOn: quests.isOn)
    }

    @ViewBuilder private func row(_ row: FeatureLayout.HomeRow) -> some View {
        switch row {
        case .calories:
            CalorieSummaryCard(vm: vm, showsVoice: showsVoice, onLog: { vm.openLog() })
                .id(TourTarget.calories)
            PendingMealsCard()
        case .nextMeal:
            NextMealCard(vm: vm, tracking: has(.tracking), leads: rows.first == .nextMeal)
                .id(TourTarget.todaysMeals).tourTarget(.todaysMeals)
        case .groceryLine:
            GroceryLine().id(TourTarget.groceries).tourTarget(.groceries)
        case .groceryCard:
            GrocerySummaryCard(showsStock: showsStock).id(TourTarget.groceries).tourTarget(.groceries)
        case .workoutLine:
            WorkoutLine().id(TourTarget.training).tourTarget(.training)
        case .workoutCard:
            WorkoutSummaryCard().id(TourTarget.training).tourTarget(.training)
        case .quests:
            if !loop.state.quests.isEmpty {
                DailyQuestCard(state: loop.state, onOpen: openQuest)
                    .id(TourTarget.quests)
                    .tourTarget(.quests)
            }
        case .activity:
            // Only while Apple Health is on; refreshes itself when shown.
            ActivityCard()
        case .todaysLog:
            // Last: what was eaten today, to check it or take a food off.
            TodaysLogCard(vm: vm).zIndex(1)
        }
    }

    private func openQuest(_ destination: QuestDestination) {
        switch destination {
        case .logFood: vm.openLog()
        case .train: NotificationCenter.default.post(name: .openTrain, object: nil)
        case .shop: NotificationCenter.default.post(name: .openShop, object: nil)
        case .stock: showStock = true
        }
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                GrainyGradient().ignoresSafeArea()

                // Custom goo pull-to-refresh (replaces the system `.refreshable`);
                // the island floats above the list for Home's transient notices.
                ScrollViewReader { proxy in
                GooPullRefresh(action: { await vm.refresh() }) {
                    MorphIsland(item: notice, style: \.islandStyle) { notice in
                        noticeView(notice)
                    }
                } content: {
                    VStack(spacing: Spacing.md) {
                        HomeHeaderView(vm: vm, onProfile: { showProfile = true })
                            .id(TourTarget.nourlo)
                        if showWelcome {
                            NourloWelcomeBubble(dismiss: closeWelcome)
                                .padding(.horizontal, Spacing.lg)
                                .padding(.top, -Spacing.md)
                                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.9, anchor: .topTrailing)))
                        }
                        // What to do next (UX review N07, N21): the calorie card, the next meal,
                        // one grocery line, one optional line. `FeatureLayout.homeRows` decides
                        // which, for every mix of features.
                        VStack(spacing: Spacing.lg) {
                            dueReminders
                            ForEach(rows, id: \.self) { row($0) }
                        }
                        .padding(.horizontal, Spacing.lg)
                        .padding(.bottom, Spacing.xxl)
                    }
                }
                .tourScrolling([.home, .quickActions], proxy: proxy)
                }
            }
            // Content scrolling up no longer shows through the clock and battery.
            .overlay(alignment: .top) {
                Color.clear.frame(height: 0)
                    // Opaque: at 94 % a card's "Log food" still read through the clock.
                    .background(Color.surfaceGrouped, ignoresSafeAreaEdges: .top)
                    .allowsHitTesting(false)
            }
            // A food taken off today's log can be put back for a few seconds.
            .overlay(alignment: .bottom) {
                if let removed = vm.lastRemoved {
                    UndoToast(message: String(localized: "\(removed.name.localizedForApp) removed", bundle: .app)) {
                        withAnimation(reduceMotion ? .reducedFade : .snappyValue) { vm.undoRemove() }
                    }
                    .padding(.bottom, Spacing.sm)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    .accessibilityIdentifier("home.undoRemove")
                }
            }
            .animation(reduceMotion ? .reducedFade : .snappyValue, value: vm.lastRemoved?.id)
            .task(id: vm.lastRemoved?.id) {
                guard let removed = vm.lastRemoved else { return }
                AccessibilityNotification.Announcement(String(localized: "\(removed.name.localizedForApp) removed", bundle: .app)).post()
                // Long enough to notice and reach (5 s), then the removal stands.
                try? await Task.sleep(for: .seconds(5))
                if !Task.isCancelled, vm.lastRemoved?.id == removed.id { vm.lastRemoved = nil }
            }
            .navigationBarHidden(true)
            .navigationDestination(isPresented: $showProfile) {
                ProfileView().navigationBarHidden(false)
            }
            .navigationDestination(isPresented: $showStock) { StockView() }
            .onReceive(NotificationCenter.default.publisher(for: .openProfile)) { _ in showProfile = true }
            // Tapping Nourlo is what the hello asks for: it has done its job.
            .onChange(of: quickActions.opens) { _, _ in if showWelcome { closeWelcome() } }
            // The guided tour shows Profile itself, and starts on Home's first screen.
            .onChange(of: GuidedTour.shared.current?.page) { _, page in
                guard let page else { return }
                showStock = false
                showProfile = page == .profile
            }
        }
        .sheet(isPresented: $vm.showLogSheet) { LogFoodSheet(vm: vm) }
        .sheet(isPresented: $vm.showAgentChat) { AgentChatSheet(vm: vm) }
        .task { await vm.load() }
        // Keeps the date, today's log and due reminders current while Home is
        // on screen: one cheap tick at each minute boundary.
        .task {
            while !Task.isCancelled {
                let seconds = 60 - Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 60)
                try? await Task.sleep(for: .seconds(seconds + 0.05))
                guard !Task.isCancelled else { return }
                vm.tick()
            }
        }
        .onAppear {
            vm.activate()
            loop.refresh()
        }
        // A new day: today's quest starts over.
        .onChange(of: Calendar.current.startOfDay(for: vm.now)) { _, _ in loop.refresh() }
        .onChange(of: FoodLogStore.shared.revision) { _, _ in loop.refresh() }
        .onChange(of: StockStore.shared.logs.count) { _, _ in loop.refresh() }
        // The newest session's id changes even once the history is capped at 200.
        .onChange(of: WorkoutStore.shared.completed.first?.id) { _, _ in loop.refresh() }
        .onChange(of: WorkoutStore.shared.completed.count) { _, _ in loop.refresh() }
        .onChange(of: AppState.shared.userProfile.dailyCalorieGoal) { _, _ in loop.refresh() }
        // Turning a feature on or off changes which quests make sense.
        .onChange(of: AppState.shared.enabledFeatures) { _, _ in loop.refresh() }
        // No streak celebrations on Home (UX review N15): a milestone is simply let go.
        .onChange(of: loop.pendingMilestone) { _, days in if days != nil { loop.consumeMilestone() } }
        .onChange(of: NetworkMonitor.shared.isOnline) { _, online in
            showBackOnline = online
            AccessibilityNotification.Announcement(online ? "Back online" : "Offline, using saved data").post()
        }
        .task(id: showBackOnline) {
            guard showBackOnline else { return }
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled { showBackOnline = false }
        }
    }

    // MARK: Island notices

    /// The deal the person tapped wins over connection status.
    private var notice: HomeNotice? {
        if let deal = vm.activeDealBanner { return .deal(deal) }
        if !NetworkMonitor.shared.isOnline { return .offline }
        if showBackOnline { return .backOnline }
        return nil
    }

    @ViewBuilder private func noticeView(_ notice: HomeNotice) -> some View {
        switch notice {
        case .offline:
            statusPill("Offline · using saved data", systemImage: "wifi.slash")
                .accessibilityLabel("Offline, using saved data")
        case .backOnline:
            statusPill("Back online", systemImage: "wifi")
        case .deal(let deal):
            DealNotificationBanner(
                deal: deal,
                onBuy:  { Task { await vm.respondToDeal(deal, bought: true) } },
                onSkip: { Task { await vm.respondToDeal(deal, bought: false) } }
            )
        }
    }

    private func statusPill(_ text: String, systemImage: String) -> some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: systemImage).accessibilityHidden(true)
            Text(text)
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(Color.labelPrimary)
        // The status sentence needs room at larger text sizes.
        .lineLimit(2)
        .minimumScaleFactor(0.85)
        .multilineTextAlignment(.leading)
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm)
        .accessibilityElement(children: .combine)
    }
}

/// What Home's MorphIsland can show.
enum HomeNotice: Identifiable, Equatable {
    case offline
    case backOnline
    case deal(MarketDeal)

    var id: String {
        switch self {
        case .offline: return "offline"
        case .backOnline: return "backOnline"
        case .deal(let deal): return "deal-\(deal.id)"
        }
    }

    var islandStyle: MorphIslandStyle {
        if case .deal = self { return .expanded }
        return .compact
    }
}

#Preview { HomeView().environment(AppState.shared) }
