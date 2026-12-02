import SwiftUI

/// Today's quests and this week's days. Quests tick themselves as the person
/// logs food or trains; a row takes them to where it gets done. Optional and off
/// for new people (Profile › Features › Daily quests). No streak: the card counts
/// the days this week, and a missed day says nothing at all (UX review N15).
struct DailyQuestCard: View {
    let state: LoopState
    var onOpen: (QuestDestination) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var headerDynamicType

    private var doneCount: Int { state.quests.filter(\.isDone).count }

    private var subtitle: String {
        if state.perfectToday { return "All done. Nourlo is thrilled." }
        if state.todayKept { return "Today counts. Nice work." }
        return "Any one quest makes today count."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            // The week badge goes under the title at accessibility text sizes ("Today'…" otherwise).
            (headerDynamicType.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
                                                   : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.md))) {
                VStack(alignment: .leading, spacing: 2) {
                    HomeCardTitle(title: "Today's quests", symbol: "checkmark.seal.fill")
                    Text(subtitle)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Color.labelSecondary)
                        .padding(.leading, HomeGrid.textInset)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !headerDynamicType.isAccessibilitySize { Spacer(minLength: Spacing.sm) }
                weekBadge
                    .padding(.leading, headerDynamicType.isAccessibilitySize ? HomeGrid.textInset : 0)
            }

            VStack(spacing: Spacing.sm) {
                ForEach(state.quests) { quest in
                    Button { onOpen(quest.destination) } label: { QuestRow(quest: quest) }
                        .buttonStyle(ScalePressStyle())
                        .accessibilityIdentifier("quest.\(quest.id.rawValue)")
                }
            }

            // Across the whole card, so the week sits centred under the quests.
            WeekDots(days: state.week)
                .padding(.top, Spacing.xs)
        }
        .padding(Spacing.lg)
        .premiumCard()
        .animation(reduceMotion ? nil : .snappyValue, value: doneCount)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.quests")
    }

    /// "2 days this week", only once a day has counted: nothing to start, nothing to lose.
    @ViewBuilder private var weekBadge: some View {
        let days = state.daysThisWeek
        if days > 0 {
            Text(Self.daysThisWeekText(days))
                .font(.footnote.weight(.semibold).monospacedDigit())
                .foregroundStyle(Color.labelPrimary)
                .multilineTextAlignment(.trailing)
                .contentTransition(.numericText())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("quests.daysThisWeek")
        }
    }

    /// One sentence for one day and one for many, so each language can say it its own way.
    static func daysThisWeekText(_ days: Int) -> String {
        days == 1 ? "1 day this week".localizedForApp
            : String(localized: "\(days) days this week", bundle: .app)
    }
}

private struct QuestRow: View {
    let quest: Quest
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var progressText: String {
        if quest.isDone { return "Done" }
        if quest.goal <= 1 { return "To do" }
        let unit = quest.unit.isEmpty ? "" : " \(quest.unit.localizedForApp)"
        return "\(Int(quest.current).formatted()) / \(Int(quest.goal).formatted())\(unit)"
    }

    var body: some View {
        HStack(spacing: HomeGrid.gap) {
            ZStack {
                Circle().fill(quest.isDone ? Color.progress : Color.surface)
                Circle().strokeBorder(quest.isDone ? Color.clear : Color.hairline, lineWidth: 1)
                Image(systemName: quest.isDone ? "checkmark" : quest.symbol)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(quest.isDone ? Color.onAccent : Color.labelPrimary)
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(width: HomeGrid.icon, height: HomeGrid.icon)

            VStack(alignment: .leading, spacing: Spacing.xs) {
                // At accessibility text sizes the progress goes under the title, which keeps its words.
                (dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
                                                     : AnyLayout(HStackLayout())) {
                    Text(quest.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(quest.isDone ? Color.labelSecondary : Color.labelPrimary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                        .fixedSize(horizontal: false, vertical: dynamicTypeSize.isAccessibilitySize)
                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Spacing.sm) }
                    Text(progressText)
                        .font(.footnote.weight(.semibold).monospacedDigit())
                        .foregroundStyle(quest.isDone ? Color.labelPrimary : Color.labelSecondary)
                        .contentTransition(.numericText())
                    // On the title's line in every row, with or without a progress bar under it.
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.labelTertiary)
                        .accessibilityHidden(true)
                }
                if quest.goal > 1 {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.progressTrack)
                            Capsule().fill(Color.progress).frame(width: geo.size.width * quest.fraction)
                        }
                    }
                    .frame(height: 5)
                }
            }
        }
        // Each row is a button: at least 44 pt tall (HIG Accessibility › Mobility).
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Quest, \(quest.title.localizedForApp), ", bundle: .app) + (quest.goal > 1 ? progressText + ", " : "") + (quest.isDone ? "done" : "not done").localizedForApp)
        .accessibilityAddTraits(.isButton)
    }
}

private struct WeekDots: View {
    let days: [WeekDot]
    @Environment(\.locale) private var locale

    /// Monday to Sunday, one letter each, in the app's language.
    private var letters: [String] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let sundayFirst = calendar.veryShortStandaloneWeekdaySymbols
        return Array(sundayFirst.dropFirst()) + [sundayFirst[0]]
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.offset) { index, dot in
                VStack(spacing: Spacing.xs) {
                    marker(dot).frame(width: 20, height: 20)
                    Text(verbatim: letters[index % 7])
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.labelSecondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "This week: \(days.filter { $0 == .kept || $0 == .today(kept: true) }.count) days counted", bundle: .app))
    }

    @ViewBuilder private func marker(_ dot: WeekDot) -> some View {
        switch dot {
        case .kept, .today(kept: true):
            Circle().fill(Color.progress)
                .overlay(Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(Color.onAccent))
        case .saved:
            Circle().fill(Color.progress.opacity(0.25))
                .overlay(Image(systemName: "shield.fill").font(.system(size: 9, weight: .bold)).foregroundStyle(Color.labelPrimary))
        case .today(kept: false):
            Circle().strokeBorder(Color.progress, style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
        case .open:
            Circle().strokeBorder(Color.labelTertiary, lineWidth: 1.5)
        case .future:
            Circle().fill(Color.hairline.opacity(0.5)).frame(width: 6, height: 6)
        }
    }
}
