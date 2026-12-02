import SwiftUI

// MARK: - Programmes on the Train tab
//
// A "Programmes" section: the programme you follow (with its next day ready to
// start) and cards for every programme. A programme's page lists its days; each
// day opens as an ordinary workout, so it runs in workout mode and logs as usual.

struct ProgramsSection: View {
    /// Opens a programme day's workout.
    let open: (Workout) -> Void
    @State private var programs = ProgramStore.shared
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            // See all goes under the title at accessibility text sizes ("Pro-gramme-s" otherwise).
            (dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                                                 : AnyLayout(HStackLayout(alignment: .firstTextBaseline))) {
                Text("Programmes").font(.sectionTitle)
                    .accessibilityAddTraits(.isHeader)
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Spacing.sm) }
                NavigationLink { ProgramListView() } label: {
                    Text("See all")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.labelPrimary)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("See all programmes")
                .accessibilityIdentifier("train.programmes.all")
            }

            if let program = programs.program, let index = programs.nextDayIndex {
                CurrentProgramCard(program: program, dayIndex: index, week: programs.week) {
                    open(program.workout(day: index))
                }
            } else {
                Text("Plans to follow week after week. Start one and Nourlo keeps track of the next day.")
                    .font(.footnote)
                    .foregroundStyle(Color.labelSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: Spacing.sm) {
                    // One card per kind (gym, dumbbells, home, cardio …); See all lists every programme.
                    ForEach(WorkoutProgram.featured) { program in
                        NavigationLink { ProgramDetailView(program: program) } label: {
                            ProgramCard(program: program, isCurrent: programs.isCurrent(program))
                        }
                        .buttonStyle(ScalePressStyle())
                        .accessibilityIdentifier("program." + program.id)
                    }
                }
                // Every card as tall as the tallest one.
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, Spacing.xs)
            }
            .scrollClipDisabled()
        }
    }
}

/// The programme being followed: where you are and a button for the next day.
private struct CurrentProgramCard: View {
    let program: WorkoutProgram
    let dayIndex: Int
    let week: Int
    let onStart: () -> Void

    var body: some View {
        let workout = program.workout(day: dayIndex)
        VStack(alignment: .leading, spacing: Spacing.md) {
            NavigationLink { ProgramDetailView(program: program) } label: {
                HStack(spacing: Spacing.md) {
                    ProgramSymbol(symbol: program.symbol)
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text(String(localized: "Your programme · week \(week)", bundle: .app))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.labelSecondary)
                        Text(program.name)
                            .font(.headline)
                            .foregroundStyle(Color.labelPrimary)
                            .multilineTextAlignment(.leading)
                        Text(String(localized: "Next: \(program.dayLabel(dayIndex))", bundle: .app))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color.labelPrimary)
                        Text(String(localized: "\(workout.exercises.count) exercises · about \(workout.durationMinutes) min", bundle: .app))
                            .font(.footnote)
                            .foregroundStyle(Color.labelSecondary)
                    }
                    Spacer(minLength: Spacing.sm)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.labelTertiary)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(String(localized: "Your programme, \(program.name), week \(week). Next: \(program.dayLabel(dayIndex))", bundle: .app))
            .accessibilityHint("Shows the programme's days")
            .accessibilityIdentifier("train.program.current")

            PrimaryButton(title: String(localized: "Start day \(dayIndex + 1)", bundle: .app), systemImage: "play.fill", action: onStart)
                .accessibilityLabel(String(localized: "Start \(program.dayLabel(dayIndex))", bundle: .app))
                .accessibilityIdentifier("train.program.next")
        }
        .padding(Spacing.lg)
        .premiumCard()
    }
}

private struct ProgramSymbol: View {
    let symbol: String
    var body: some View {
        Image(systemName: symbol)
            .font(.title3)
            .foregroundStyle(Color.almond)
            .frame(width: 44, height: 44)
            .background(Color.rhino, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// A programme in the horizontal row of cards.
private struct ProgramCard: View {
    let program: WorkoutProgram
    let isCurrent: Bool
    @ScaledMetric(relativeTo: .headline) private var width: CGFloat = 196

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(alignment: .top) {
                ProgramSymbol(symbol: program.symbol)
                Spacer(minLength: Spacing.xs)
                if isCurrent {
                    Text("Following")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, Spacing.sm).padding(.vertical, Spacing.xs)
                        .background(Color.brandLight, in: Capsule())
                        .foregroundStyle(Color.labelPrimary)
                }
            }
            Text(program.name)
                .font(.headline)
                .foregroundStyle(Color.labelPrimary)
                .multilineTextAlignment(.leading)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            // The facts sit at the foot of every card, so a one-line name leaves no hole
            // and the cards in the row end on one line.
            Spacer(minLength: 0)
            Text(program.facts)
                .font(.footnote)
                .foregroundStyle(Color.labelSecondary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Spacing.md)
        .frame(width: min(width, 280), alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .premiumCard(radius: Radius.tile)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(isCurrent
                            ? String(localized: "\(program.name.localizedForApp), \(program.facts), following", bundle: .app)
                            : "\(program.name.localizedForApp), \(program.facts)")
        .accessibilityHint("Shows the programme's days")
    }
}

// MARK: - All programmes

extension WorkoutProgram {
    /// One programme of each kind for the Train page's row of cards. The one being followed has
    /// its own card above the row, so the row shows the next of its kind instead.
    static var featured: [WorkoutProgram] {
        var seen = Set<ProgramCategory>()
        let current = ProgramStore.shared.program
        return all.filter { $0 != current && seen.insert($0.category).inserted }
    }
}

struct ProgramListView: View {
    @State private var programs = ProgramStore.shared

    var body: some View {
        List {
            ForEach(ProgramCategory.allCases) { category in
                let items = WorkoutProgram.all.filter { $0.category == category }
                if !items.isEmpty {
                    // The group's symbol sits once in its header, not on every row: rows of the
                    // same tile repeated eight times only added noise.
                    Section {
                        ForEach(items) { program in
                            NavigationLink { ProgramDetailView(program: program) } label: {
                                VStack(alignment: .leading, spacing: Spacing.xs) {
                                    Text(program.name).font(.headline)
                                        .foregroundStyle(Color.labelPrimary)
                                    Text(program.facts)
                                        .font(.subheadline)
                                        .foregroundStyle(Color.labelSecondary)
                                    Text(program.summary)
                                        .font(.footnote)
                                        .foregroundStyle(Color.labelSecondary)
                                        .lineLimit(2)
                                    if programs.isCurrent(program) {
                                        Label("Following", systemImage: "checkmark.circle.fill")
                                            .font(.footnote.weight(.semibold))
                                            .foregroundStyle(Color.labelPrimary)
                                            .padding(.top, Spacing.xs)
                                    }
                                }
                                .padding(.vertical, Spacing.xs)
                                .accessibilityElement(children: .combine)
                            }
                            .accessibilityIdentifier("programList." + program.id)
                        }
                    } header: {
                        Label(category.title, systemImage: category.symbol)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.surfaceGrouped.ignoresSafeArea())
        .navigationTitle("Programmes")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarHidden(false)
    }
}

// MARK: - One programme

struct ProgramDetailView: View {
    let program: WorkoutProgram
    @State private var programs = ProgramStore.shared
    @State private var openDay: Workout?
    @State private var confirmSwitch = false
    @State private var confirmStop = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isCurrent: Bool { programs.isCurrent(program) }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    Text(program.name)
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    Text(program.summary)
                        .font(.subheadline)
                        .foregroundStyle(Color.labelSecondary)
                    FlowLayout(spacing: Spacing.sm) {
                        fact("calendar", String(localized: "\(program.daysPerWeek) days a week", bundle: .app))
                        fact("chart.bar.fill", program.level.title)
                        fact("list.number", String(localized: "\(program.days.count) different days", bundle: .app))
                    }
                    Label(program.equipment, systemImage: "wrench.and.screwdriver")
                        .font(.footnote)
                        .foregroundStyle(Color.labelSecondary)
                    if program.days.count < program.daysPerWeek {
                        Text(String(localized: "Go through the days in order and start again from day 1: about \(program.daysPerWeek) sessions a week.", bundle: .app))
                            .font(.footnote)
                            .foregroundStyle(Color.labelSecondary)
                    }
                    if isCurrent, let label = programs.nextDayLabel {
                        Label(String(localized: "You're following this programme · week \(programs.week) · next: \(label)", bundle: .app),
                              systemImage: "checkmark.circle.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.labelPrimary)
                            .accessibilityIdentifier("program.following")
                    }
                }
                .padding(.vertical, Spacing.xs)
            }

            Section {
                ForEach(Array(program.days.enumerated()), id: \.element.id) { index, day in
                    let workout = program.workout(day: index)
                    let isNext = isCurrent && programs.nextDayIndex == index
                    Button { openDay = workout } label: {
                        HStack(alignment: .top, spacing: Spacing.md) {
                            VStack(alignment: .leading, spacing: Spacing.xs) {
                                HStack(spacing: Spacing.sm) {
                                    Text(program.dayLabel(index))
                                        .font(.headline)
                                        .foregroundStyle(Color.labelPrimary)
                                    if isNext {
                                        Text(verbatim: AppLocalization.translate("Next", context: "badge"))
                                            .font(.footnote.weight(.semibold))
                                            .padding(.horizontal, Spacing.sm).padding(.vertical, Spacing.xs)
                                            .background(Color.brandLight, in: Capsule())
                                            .foregroundStyle(Color.labelPrimary)
                                    }
                                }
                                Text(String(localized: "\(workout.exercises.count) exercises · about \(workout.durationMinutes) min", bundle: .app))
                                    .font(.subheadline.weight(.medium))
                                    .monospacedDigit()
                                    .foregroundStyle(Color.labelPrimary)
                                Text(workout.exercises.map { "\($0.name) \($0.minutes > 0 ? String(localized: "\($0.minutes) min", bundle: .app) : $0.prescription)" }.joined(separator: "\n"))
                                    .font(.footnote)
                                    .foregroundStyle(Color.labelSecondary)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: Spacing.sm)
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Color.labelTertiary)
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, Spacing.xs)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityHint("Opens the day's workout")
                    .accessibilityIdentifier("program.day.\(index + 1)")
                    .contextMenu {
                        if isCurrent && !isNext {
                            Button { programs.setNextDay(index) } label: {
                                Label("Make this the next day", systemImage: "arrow.uturn.right")
                            }
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        if isCurrent && !isNext {
                            Button("Do next") { programs.setNextDay(index) }
                        }
                    }
                }
            } header: {
                Text("Days")
            } footer: {
                Text(isCurrent
                     ? "Finish a day, or mark it as done, and the next one comes up. Swipe a day to do it next instead."
                     : "Tap a day to see its exercises and try it. Start the programme to keep track of the next day.")
            }

            Section {
                Label(WorkoutBuilder.safetyNote, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(Color.labelSecondary)
            }

            if isCurrent {
                Section {
                    Button("Skip to the next day") { programs.advance() }
                        .accessibilityIdentifier("program.skip")
                    Button("Stop following", role: .destructive) { confirmStop = true }
                        .accessibilityIdentifier("program.stop")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.surfaceGrouped.ignoresSafeArea())
        .navigationTitle("Programme")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarHidden(false)
        .navigationDestination(item: $openDay) { WorkoutDetailView(workout: $0, localReason: nil) }
        .safeAreaInset(edge: .bottom) {
            Group {
                if isCurrent, let index = programs.nextDayIndex {
                    PrimaryButton(title: String(localized: "Start day \(index + 1)", bundle: .app), systemImage: "play.fill") {
                        openDay = program.workout(day: index)
                    }
                    .accessibilityLabel(String(localized: "Start \(program.dayLabel(index))", bundle: .app))
                    .accessibilityIdentifier("program.startNext")
                } else {
                    PrimaryButton(title: "Start this programme", systemImage: "flag.fill") {
                        if programs.program != nil { confirmSwitch = true } else { start() }
                    }
                    .accessibilityHint("Keeps track of which day comes next")
                    .accessibilityIdentifier("program.start")
                }
            }
            .padding(.horizontal, Spacing.xl)
            .padding(.vertical, Spacing.sm)
            .background(.ultraThinMaterial)
        }
        // A success tap when the programme starts, not when it stops.
        .sensoryFeedback(.success, trigger: isCurrent) { _, following in following }
        .confirmationDialog("Switch programme?", isPresented: $confirmSwitch, titleVisibility: .visible) {
            Button(String(localized: "Follow \(program.name) instead", bundle: .app)) { start() }
            Button("Keep the current one", role: .cancel) {}
        } message: {
            if let current = programs.program {
                Text(String(localized: "You're following \(current.name.localizedForApp). Your logged workouts stay.", bundle: .app))
            } else {
                Text("Your logged workouts stay.")
            }
        }
        .confirmationDialog("Stop following this programme?", isPresented: $confirmStop, titleVisibility: .visible) {
            Button("Stop following", role: .destructive) {
                withAnimation(reduceMotion ? .reducedFade : .snappyValue) { programs.stop() }
            }
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("Your logged workouts stay.")
        }
    }

    private func start() {
        withAnimation(reduceMotion ? .reducedFade : .snappyValue) { programs.start(program) }
    }

    /// "4 × 8", "20 min", "1 × 100 arm beats" written plainly.
    private func fact(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: symbol)
            Text(text)
        }
        .font(.footnote.weight(.medium))
        .fixedSize()
        .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm)
        .background(Color.surfaceSecondary, in: Capsule())
        .foregroundStyle(Color.labelPrimary)
        .accessibilityElement(children: .combine)
    }
}
