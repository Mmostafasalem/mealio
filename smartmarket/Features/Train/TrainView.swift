import SwiftUI
import Observation
import TipKit

// MARK: - Train tab
//
// Build a workout around your stats and what you ask for, keep the ones you
// like, tick them off, and browse the exercise library. Online AI writes the
// session when it's on and available; otherwise it's built on the phone.

@MainActor
@Observable
final class TrainViewModel {
    var kind: ExerciseKind = .home
    var level: ExerciseLevel = .beginner
    var focus: ExerciseFocus = .fullBody
    var minutes: Double = 30
    var wishes = ""

    private(set) var isGenerating = false
    /// Why the last session was built on the phone instead of by AI.
    private(set) var localReason: String?
    var generated: Workout?

    func generate() async {
        guard !isGenerating else { return }
        isGenerating = true
        defer { isGenerating = false }
        BuildWorkoutTip().invalidate(reason: .actionPerformed)
        // Built on the phone from the catalogue (online AI is only for chat and recipes).
        localReason = nil
        generated = WorkoutBuilder.build(kind: kind, level: level, minutes: Int(minutes),
                                         focus: focus, goal: AppState.shared.userProfile.weightGoal)
    }
}

struct TrainView: View {

    @State private var vm = TrainViewModel()
    @State private var store = WorkoutStore.shared
    @State private var showLibrary = false
    @State private var guide: ExerciseGuide?
    @State private var building = false
    @State private var editingWorkout: Workout?
    /// Workout mode reopened for a workout still running (after the app was closed).
    @State private var resumed: WorkoutModeModel?
    /// A programme day opened from the Programmes section.
    @State private var programDay: Workout?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: Spacing.xl) {
                    if let running = WorkoutSession.shared.workout, WorkoutSession.shared.state != nil {
                        Button { resumed = WorkoutModeModel(workout: running) } label: {
                            TrainLinkRow(symbol: "figure.run", title: "Workout in progress",
                                         detail: String(localized: "\(running.title.localizedForApp) · tap to continue", bundle: .app))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("train.resume")
                    }
                    weekCard
                    ProgramsSection { programDay = $0 }
                        .id(TourTarget.programmes).tourTarget(.programmes)
                    // Once, right above the builder, until the first workout is built.
                    TipView(BuildWorkoutTip(), arrowEdge: .bottom)
                    builderCard
                        .id(TourTarget.buildWorkout).tourTarget(.buildWorkout)
                    savedSection
                    exerciseBrowser
                        .id(TourTarget.exercises).tourTarget(.exercises)
                    NavigationLink { TrainingProgressView() } label: {
                        TrainLinkRow(symbol: "chart.line.uptrend.xyaxis", title: "Progress",
                                     detail: progressDetail)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("train.progress")
                    if !store.completed.isEmpty {
                        NavigationLink { WorkoutHistoryView() } label: {
                            TrainLinkRow(symbol: "clock.fill", title: "History",
                                         detail: store.completed.count == 1
                                            ? String(localized: "1 completed session", bundle: .app)
                                            : String(localized: "\(store.completed.count) completed sessions", bundle: .app))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.top, Spacing.sm)
                .padding(.bottom, Spacing.xxl)
            }
            .scrollDismissesKeyboard(.interactively)
            .tourScrolling([.train], proxy: proxy)
            }
            .background { GrainyGradient().ignoresSafeArea() }
            .navigationTitle("Train")
            .navigationBarTitleDisplayMode(.large)
            .toolbar { NourloToolbarItem() }
            .navigationDestination(isPresented: $showLibrary) { ExerciseLibraryView() }
            .sheet(item: $guide) { ExerciseGuideSheet(guide: $0) }
            .sheet(isPresented: $building) { WorkoutBuilderView() }
            .sheet(item: $editingWorkout) { WorkoutBuilderView(editing: $0) }
            .fullScreenCover(isPresented: Binding(get: { resumed != nil }, set: { if !$0 { resumed = nil } })) {
                if let resumed { WorkoutModeView(model: resumed) { self.resumed = nil } }
            }
            .navigationDestination(item: $vm.generated) { workout in
                WorkoutDetailView(workout: workout, localReason: vm.localReason)
            }
            .navigationDestination(item: $programDay) { WorkoutDetailView(workout: $0, localReason: nil) }
        }
        // "Start a cardio workout" from Siri or Shortcuts preselects that kind.
        .onAppear { applyRequestedKind() }
        .onChange(of: AppRouter.shared.workoutKind) { _, _ in applyRequestedKind() }
        .onChange(of: AppRouter.shared.workoutRequests) { _, _ in applyRequestedKind() }
    }

    /// "12 workouts · 3 records", or what Progress will show once there's something.
    private var progressDetail: String {
        let log = TrainingLogStore.shared
        guard !log.workouts.isEmpty else { return "Sets, weights and records from workout mode" }
        let records = log.workouts.reduce(0) { $0 + $1.records.count }
        let workouts = log.workouts.count == 1
            ? String(localized: "1 workout logged", bundle: .app)
            : String(localized: "\(log.workouts.count) workouts logged", bundle: .app)
        guard records > 0 else { return workouts }
        let recordText = records == 1
            ? String(localized: "1 record", bundle: .app)
            : String(localized: "\(records) records", bundle: .app)
        return workouts + " · " + recordText
    }

    /// Applies a workout kind Siri or Shortcuts asked for (once).
    private func applyRequestedKind() {
        if let kind = AppRouter.shared.consumeWorkoutKind() { vm.kind = kind }
        if let minutes = AppRouter.shared.consumeWorkoutMinutes() { vm.minutes = Double(minutes) }
        if let focus = AppRouter.shared.consumeWorkoutFocus() { vm.focus = focus }
        // "Leg day": that day of the programme, ready to start.
        if let day = AppRouter.shared.consumeProgramDay() { programDay = day }
    }

    // MARK: Exercise browser

    /// The exercise library as a card you drill into in place. Its own view, built
    /// once, so the builder's controls (e.g. every ruler tick) don't rebuild 300+ pages.
    private var exerciseBrowser: some View {
        ExerciseBrowserCard(showLibrary: $showLibrary, guide: $guide)
    }

    // MARK: This week

    /// This week, from the person's own week start: the same week Progress counts.
    private var weekCard: some View {
        let week = store.thisWeek
        // At accessibility text sizes three columns break their words ("ses-sions"): one line each.
        let large = dynamicTypeSize.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.md)) : AnyLayout(HStackLayout(spacing: Spacing.lg))
        return layout {
            weekStat("\(week.count)", week.count == 1 ? "session" : "sessions", inline: large)
            Divider()
            weekStat("\(week.reduce(0) { $0 + $1.minutes })", "minutes", inline: large)
            Divider()
            weekStat("~\(week.reduce(0) { $0 + $1.calories })", "kcal", inline: large)
        }
        // The dividers run the height of the numbers at every text size.
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(Spacing.lg)
        .premiumCard()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "This week: \(week.count) sessions, \(week.reduce(0) { $0 + $1.minutes }) minutes, about \(week.reduce(0) { $0 + $1.calories }) kilocalories", bundle: .app))
    }

    private func weekStat(_ value: String, _ label: String, inline: Bool = false) -> some View {
        let layout = inline ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.sm))
                            : AnyLayout(VStackLayout(spacing: Spacing.xs))
        return layout {
            Text(value)
                .font(.system(.title2, design: .rounded).weight(.bold))
                .monospacedDigit()
                .foregroundStyle(Color.labelPrimary)
                .contentTransition(.numericText())
            Text(label).font(.caption).foregroundStyle(Color.labelSecondary)
        }
        .frame(maxWidth: .infinity, alignment: inline ? .leading : .center)
    }

    // MARK: Builder

    private var builderCard: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            Text("Build a workout").font(.sectionTitle)
                .accessibilityAddTraits(.isHeader)

            // One column at accessibility text sizes, so "Gym" and "Cardio" aren't broken mid-word.
            LazyVGrid(columns: dynamicTypeSize.isAccessibilitySize ? [GridItem(.flexible())]
                      : [GridItem(.flexible(), spacing: Spacing.sm), GridItem(.flexible())], spacing: Spacing.sm) {
                ForEach(ExerciseKind.allCases) { kind in
                    KindTile(kind: kind, isSelected: vm.kind == kind) { vm.kind = kind }
                }
            }

            VStack(spacing: Spacing.xs) {
                caption("Length")
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                    Text("\(Int(vm.minutes))" as String)
                        .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text("min").font(.headline).foregroundStyle(Color.labelSecondary)
                }
                .animation(reduceMotion ? .reducedFade : .snappyValue, value: vm.minutes)
                .accessibilityHidden(true)
                TypeNumberButton(title: "Workout length", unit: "minutes", current: "\(Int(vm.minutes))",
                                 hint: "From 10 to 90 minutes.", keyboard: .numberPad, identifier: "train.minutes.type") { text in
                    if let m = TypedNumber.parse(text) { vm.minutes = TypedNumber.fitted(m, range: 10...90, step: 5) }
                }
                RulerPicker(value: $vm.minutes, range: 10...90, step: 5, majorEvery: 2, midEvery: 1, spacing: 22,
                            accessibilityName: "Duration", spokenValue: { String(localized: "\(Int($0)) minutes", bundle: .app) })
                    .frame(height: 96)
            }

            VStack(alignment: .leading, spacing: Spacing.sm) {
                caption("Level")
                FlowLayout(spacing: Spacing.sm) {
                    ForEach(ExerciseLevel.allCases) { level in
                        ChoiceChip(label: level.title, isSelected: vm.level == level) { vm.level = level }
                            .accessibilityIdentifier("train.level." + level.rawValue)
                    }
                }
            }

            if vm.kind == .gym || vm.kind == .home {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    caption("Focus")
                    FlowLayout(spacing: Spacing.sm) {
                        ForEach(ExerciseFocus.allCases) { focus in
                            ChoiceChip(label: focus.title, isSelected: vm.focus == focus) { vm.focus = focus }
                        }
                    }
                }
                .transition(.opacity)
            }

            // One solid button per screen: while a programme is followed, its next day is
            // the main action and building a workout is the tinted alternative.
            Group {
                if ProgramStore.shared.program != nil {
                    SecondaryButton(title: vm.isGenerating ? "Building…" : "Generate workout",
                                    systemImage: "wand.and.stars", isLoading: vm.isGenerating) {
                        Task { await vm.generate() }
                    }
                } else {
                    PrimaryButton(title: vm.isGenerating ? "Building…" : "Generate workout",
                                  systemImage: "wand.and.stars", isLoading: vm.isGenerating) {
                        Task { await vm.generate() }
                    }
                }
            }
            .accessibilityIdentifier("train.generate")
        }
        .padding(Spacing.lg)
        .premiumCard()
        .animation(reduceMotion ? .reducedFade : .snappyValue, value: vm.kind)
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.medium))
            .foregroundStyle(Color.labelSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Saved

    private var savedSection: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("My workouts").font(.sectionTitle)
                .accessibilityAddTraits(.isHeader)
            Button { building = true } label: {
                TrainLinkRow(symbol: "plus.square.on.square", title: "Create your own workout",
                             detail: "Pick exercises from the library or add your own")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("train.createWorkout")
            ForEach(store.saved) { workout in
                NavigationLink { WorkoutDetailView(workout: workout, localReason: nil) } label: {
                    TrainLinkRow(symbol: workout.source == "custom" ? "person.crop.circle.fill" : workout.kind.symbol, title: workout.title,
                                 detail: workout.source == "custom"
                                    ? String(localized: "\(workout.durationMinutes) min · \(workout.exercises.count) exercises · built by you", bundle: .app)
                                    : String(localized: "\(workout.durationMinutes) min · \(workout.exercises.count) exercises · \(workout.level.title.localizedForApp)", bundle: .app))
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button { editingWorkout = workout } label: { Label("Edit", systemImage: "pencil") }
                    Button(role: .destructive) { store.remove(workout) } label: { Label("Delete", systemImage: "trash") }
                }
            }
        }
    }
}

// MARK: - Pieces

/// The exercise library as a card you drill into in place: muscle group (or type) →
/// exercises → one exercise. Depends only on the catalogue, so its pages are built
/// the first time it is drawn and kept.
private struct ExerciseBrowserCard: View {
    @Binding var showLibrary: Bool
    @Binding var guide: ExerciseGuide?
    @State private var cache = PageCache()
    /// Grouped by muscle (the default) or by type of training; remembered.
    @AppStorage("trainExercisesByMuscle_v1") private var byMuscle = true

    /// Holds the built pages; a plain reference so filling it doesn't redraw anything.
    private final class PageCache {
        var pages: [String: StackPanelPage]?
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            // A heading like the page's other sections, so the switch below doesn't read as
            // part of My workouts.
            Text("Exercises").font(.sectionTitle)
                .accessibilityAddTraits(.isHeader)
            Picker("Group exercises", selection: $byMuscle) {
                Text("By muscle").tag(true)
                Text("By type").tag(false)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("train.exercises.grouping")
            // A new root starts the panel afresh, on its top page.
            StackPanel(pages: pages(), root: byMuscle ? "muscles" : "root")
                .id(byMuscle)
        }
    }

    private func pages() -> [String: StackPanelPage] {
        if let built = cache.pages { return built }
        // The rows' actions write through the bindings, which keep pointing at TrainView's state.
        let showLibrary = $showLibrary, guide = $guide
        let built = Self.makePages(search: { showLibrary.wrappedValue = true },
                                   open: { guide.wrappedValue = ExerciseGuide(exercise: $0) })
        cache.pages = built
        return built
    }

    private static func makePages(search: @escaping () -> Void,
                                  open: @escaping (Exercise) -> Void) -> [String: StackPanelPage] {
        let byKind = Dictionary(grouping: Exercise.catalog, by: \.kind)
        let byGroup = Dictionary(grouping: Exercise.catalog, by: \.muscleGroup)
        let searchRow = StackPanelRow(id: "search", label: "Search all exercises", symbol: "magnifyingglass", action: search)
        var pages: [String: StackPanelPage] = [:]

        // By muscle: each exercise under its main muscle group.
        pages["muscles"] = StackPanelPage(title: "Muscle groups", sections: [
            StackPanelSection(rows: MuscleGroup.allCases.compactMap { group in
                guard let count = byGroup[group]?.count, count > 0 else { return nil }
                return StackPanelRow(id: "muscle." + group.rawValue, label: group.title, symbol: group.symbol,
                                     detail: "\(count)", to: "muscle." + group.rawValue)
            }),
            StackPanelSection(rows: [searchRow]),
        ])
        for group in MuscleGroup.allCases {
            let exercises = byGroup[group] ?? []
            guard !exercises.isEmpty else { continue }
            // Split by type when the group mixes them (chest work in the gym and at home).
            let kinds = ExerciseKind.allCases.filter { kind in exercises.contains { $0.kind == kind } }
            let sections: [(String?, [Exercise])] = kinds.count > 1
                ? kinds.map { kind in (kind.title, exercises.filter { $0.kind == kind }) }
                : [(nil, exercises)]
            pages["muscle." + group.rawValue] = StackPanelPage(title: group.title, sections: sections.map { title, items in
                StackPanelSection(title: title, rows: items.map { exercise in
                    StackPanelRow(id: group.rawValue + "." + exercise.id, label: exercise.name,
                                  detail: exercise.level.title, to: "exercise." + exercise.id)
                })
            })
        }

        // By type.
        pages["root"] = StackPanelPage(title: "Types of training", sections: [
            StackPanelSection(rows: ExerciseKind.allCases.map { kind in
                StackPanelRow(id: kind.rawValue, label: kind.title, symbol: kind.symbol,
                              detail: "\(byKind[kind]?.count ?? 0)", to: "kind." + kind.rawValue)
            }),
            StackPanelSection(rows: [searchRow]),
        ])
        for kind in ExerciseKind.allCases {
            let exercises = byKind[kind] ?? []
            // Strength work is grouped by body area; cardio and mobility are one list.
            let byFocus = Dictionary(grouping: exercises.filter { $0.focus != nil }, by: { $0.focus! })
            let groups: [(String?, [Exercise])] = byFocus.isEmpty
                ? [(nil, exercises)]
                : ExerciseFocus.allCases.compactMap { focus in
                    guard let matching = byFocus[focus], !matching.isEmpty else { return nil }
                    return (focus.title, matching)
                }
            pages["kind." + kind.rawValue] = StackPanelPage(title: kind.title, sections: groups.map { title, items in
                StackPanelSection(title: title, rows: items.map { exercise in
                    StackPanelRow(id: exercise.id, label: exercise.name, detail: exercise.level.title, to: "exercise." + exercise.id)
                })
            })
            for exercise in exercises {
                pages["exercise." + exercise.id] = StackPanelPage(title: exercise.name, sections: [
                    StackPanelSection(rows: [
                        StackPanelRow(id: exercise.id + ".works", label: "Works", detail: exercise.muscles),
                        StackPanelRow(id: exercise.id + ".group", label: "Group",
                                      detail: "\(exercise.muscleGroup.title.localizedForApp) · \(exercise.kind.title.localizedForApp)"),
                        StackPanelRow(id: exercise.id + ".kit", label: "Equipment", detail: exercise.equipment),
                        StackPanelRow(id: exercise.id + ".typical", label: "Typical", detail: exercise.prescription),
                    ]),
                    StackPanelSection(rows: [
                        StackPanelRow(id: exercise.id + ".howto", label: "Show how to do it", symbol: "play.circle.fill",
                                      action: { open(exercise) }),
                    ]),
                ])
            }
        }
        return pages
    }
}

private struct KindTile: View {
    let kind: ExerciseKind
    let isSelected: Bool
    let onTap: () -> Void

    /// Side of the square every kind's symbol sits in.
    static let iconBox: CGFloat = 28

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                // One fixed box for every symbol, so the titles of side-by-side tiles
                // start at the same height whatever the glyph's own size.
                Image(systemName: kind.symbol)
                    .font(.title3)
                    .foregroundStyle(Color.labelPrimary)
                    .frame(width: KindTile.iconBox, height: KindTile.iconBox, alignment: .leading)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(kind.title).font(.headline).foregroundStyle(Color.labelPrimary)
                    Text(kind.detail)
                        .font(.caption).foregroundStyle(Color.labelSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            .padding(Spacing.md)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
            .selectionOutline(isSelected, cornerRadius: Radius.tile)
            .contentShape(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
        }
        .buttonStyle(ScalePressStyle())
        .sensoryFeedback(.selection, trigger: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("train.kind." + kind.rawValue)
    }
}

struct ChoiceChip: View {
    let label: String
    let isSelected: Bool
    let onTap: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: onTap) {
            Text(label)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, Spacing.lg)
                .frame(minHeight: 44)
                .fontWeight(isSelected ? .semibold : .medium)
                .background(Color.surfaceSecondary, in: Capsule())
                .foregroundStyle(Color.labelPrimary)
                .selectionOutline(isSelected, cornerRadius: .infinity, showsResting: false)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct TrainLinkRow: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: Spacing.md) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(Color.almond)
                .frame(width: 44, height: 44)
                .background(Color.rhino, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(title).font(.headline).foregroundStyle(Color.labelPrimary)
                    .multilineTextAlignment(.leading)
                Text(detail).font(.footnote).foregroundStyle(Color.labelSecondary)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: Spacing.sm)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.labelTertiary)
                .accessibilityHidden(true)
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .premiumCard(radius: Radius.tile)
        .contentShape(Rectangle())
    }
}

#Preview { TrainView() }
