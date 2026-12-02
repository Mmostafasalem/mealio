import SwiftUI

/// Reminders for meals, training and logging: one bell to switch them all on,
/// then a time (and, for training, days) for each.
struct RemindersView: View {

    @State private var store = ReminderStore.shared
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    private var bell: Binding<Bool> {
        Binding(get: { store.isEnabled }, set: { on in Task { await store.setEnabled(on) } })
    }

    var body: some View {
        List {
            Section {
                // A standard switch (UX review N20): the bell-shaped button read as an action.
                Toggle(isOn: bell) {
                    Label("Reminders", systemImage: "bell.badge")
                        .foregroundStyle(Color.labelPrimary)
                }
                .toggleStyle(.spring)
                .accessibilityIdentifier("reminders.bell")
                if store.permissionDenied {
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        Label("Notifications are switched off for Nourlo in iOS Settings.", systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(Color.labelPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                        .font(.footnote.weight(.semibold))
                        .frame(minHeight: 44)
                    }
                    .padding(.vertical, Spacing.xs)
                }
            } footer: {
                Text("Gentle nudges for meals, training and logging. They are scheduled on this iPhone only; nothing is sent to a server.")
            }

            Section {
                ForEach(store.reminders.filter { $0.mealSlot != nil }) { ReminderRow(reminder: $0, store: store) }
            } header: {
                Text("Meals")
            } footer: {
                // The switches below keep their own state; the bell above decides whether any arrive.
                if !store.isEnabled { Text("Turn on reminders above to get the ones switched on here.") }
            }
            Section("Training and logging") {
                ForEach(store.reminders.filter { $0.mealSlot == nil }) { ReminderRow(reminder: $0, store: store) }
            }
            // The evening nudge is about quests: only while daily quests are on.
            if DailyQuestsSetting.shared.isOn {
                Section {
                    HStack(spacing: Spacing.sm) {
                        Label {
                            VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                                Text("Quest nudge")
                                Text("One evening note if today doesn't count yet")
                                    .font(.footnote)
                                    .foregroundStyle(Color.labelSecondary)
                            }
                        } icon: {
                            Image(systemName: "bolt.heart")
                                .foregroundStyle(Color.labelPrimary)
                                .accessibilityHidden(true)
                        }
                        Spacer(minLength: Spacing.sm)
                        Toggle(isOn: Binding(get: { store.streakNudgeOn },
                                             set: { on in Task { await store.setStreakNudge(on) } })) { EmptyView() }
                            .toggleStyle(.spring)
                            .fixedSize()
                            .accessibilityLabel("Quest nudge")
                            .accessibilityIdentifier("reminders.toggle.streak")
                    }
                    .disabled(!store.isEnabled)
                } header: {
                    Text("Daily quests")
                }
            }
        }
        .listStyle(.insetGrouped)
        .profileCanvas()
        .navigationTitle("Reminders")
        .navigationBarTitleDisplayMode(.inline)
        .task { await store.refreshPermission() }
        // Back from Settings: the permission may have changed there.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await store.refreshPermission() } }
        }
    }
}

private struct ReminderRow: View {
    let reminder: Reminder
    let store: ReminderStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .footnote) private var dayCircle: CGFloat = 36

    private static let weekdayOrder = [2, 3, 4, 5, 6, 7, 1]      // Monday first

    /// Day letters and names in the app's language (they were English letters in every language).
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        return calendar
    }
    private func letter(_ day: Int) -> String { calendar.veryShortStandaloneWeekdaySymbols[day - 1] }
    private func name(_ day: Int) -> String { calendar.standaloneWeekdaySymbols[day - 1] }

    private var time: Binding<Date> {
        Binding(
            get: {
                var c = DateComponents()
                c.hour = reminder.hour
                c.minute = reminder.minute
                return Calendar.current.date(from: c) ?? Date()
            },
            set: { date in
                var next = reminder
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                next.hour = c.hour ?? reminder.hour
                next.minute = c.minute ?? reminder.minute
                store.update(next)
            })
    }

    private var isOn: Binding<Bool> {
        Binding(get: { reminder.isOn }, set: { on in var next = reminder; next.isOn = on; store.update(next) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if dynamicTypeSize.isAccessibilitySize {
                // Large text: the title gets its own line, the controls sit under it.
                title
                HStack(spacing: Spacing.sm) {
                    if reminder.isOn { timePicker }
                    Spacer(minLength: Spacing.sm)
                    toggle
                }
            } else {
                HStack(spacing: Spacing.sm) {
                    title
                    Spacer(minLength: Spacing.sm)
                    // Off: the time is hidden, not lost; it comes back with the switch.
                    if reminder.isOn { timePicker }
                    toggle
                }
            }
            if reminder.kind == .workout && reminder.isOn {
                // No spacing: each day's tap area is a full seventh of the row (at least 44 pt).
                HStack(spacing: 0) {
                    ForEach(Self.weekdayOrder, id: \.self) { day in
                        dayButton(day)
                    }
                }
                Text(reminder.weekdays.isEmpty ? "No days picked, so it reminds you every day." : "Reminds you on the days picked.")
                    .font(.caption)
                    .foregroundStyle(Color.labelSecondary)
            }
        }
        .padding(.vertical, Spacing.xs / 2)
    }

    /// A training day: chosen days are filled and carry a tick, so they read without colour
    /// (UX review N20); open days keep a hairline ring. VoiceOver reads the full day name
    /// and whether it is selected.
    private func dayButton(_ day: Int) -> some View {
        let chosen = reminder.weekdays.contains(day)
        let size = min(dayCircle, 44)
        return Button {
            var next = reminder
            if chosen { next.weekdays.remove(day) } else { next.weekdays.insert(day) }
            store.update(next)
        } label: {
            Text(letter(day))
                .font(.footnote.weight(.semibold))
                .frame(width: size, height: size)
                .background(chosen ? Color.dullPink : Color.surfaceSecondary, in: Circle())
                .overlay { if !chosen { Circle().strokeBorder(Color.hairline, lineWidth: 1) } }
                .foregroundStyle(chosen ? Color.onAccent : Color.labelPrimary)
                .overlay(alignment: .bottomTrailing) {
                    if chosen {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption2.weight(.bold))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(Color.surfaceGrouped, Color.labelPrimary)
                            .offset(x: Spacing.xs / 2, y: Spacing.xs / 2)
                            .transition(.scale.combined(with: .opacity))
                            // The value says it; the symbol would add a second "Selected".
                            .accessibilityHidden(true)
                    }
                }
                // The circle stays small; the touch target is the full column, 44 pt tall.
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
                .animation(reduceMotion ? nil : .snappyValue, value: chosen)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name(day))
        .accessibilityValue(chosen ? Text("Selected") : Text("Not selected"))
        .accessibilityIdentifier("reminders.day.\(day)")
    }

    private var title: some View {
        // A Label, so the names start in the same column as "Reminders" at the top.
        Label {
            Text(reminder.title)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: reminder.symbol)
                .foregroundStyle(Color.labelPrimary)
                .accessibilityHidden(true)
        }
    }

    private var timePicker: some View {
        DatePicker(String(localized: "\(reminder.title.localizedForApp) time", bundle: .app), selection: time, displayedComponents: .hourAndMinute)
            .labelsHidden()
            .disabled(!reminder.isOn)
    }

    // The spring style draws its label, so the row's own title is the only text.
    private var toggle: some View {
        Toggle(isOn: isOn) { EmptyView() }
            .toggleStyle(.spring)
            .fixedSize()
            .accessibilityLabel(String(localized: "\(reminder.title.localizedForApp) reminder", bundle: .app))
            .accessibilityIdentifier("reminders.toggle." + reminder.id)
    }
}

#Preview { NavigationStack { RemindersView() } }
