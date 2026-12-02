import SwiftUI

/// Profile › Features: the same choice as onboarding's "What do you want
/// Nourlo for?". Changes apply at once (tabs, Home cards, quests, quick
/// actions). The last feature that is on can't be turned off.
struct FeaturesSection: View {
    private var appState: AppState { AppState.shared }

    var body: some View {
        Section {
            ForEach(AppFeature.allCases) { feature in
                let isOn = appState.isEnabled(feature)
                let isLast = isOn && appState.enabledFeatures.count == 1
                Toggle(isOn: Binding(get: { appState.isEnabled(feature) },
                                     set: { appState.setFeature(feature, enabled: $0) })) {
                    Label {
                        VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                            Text(feature.name)
                            Text(feature.detail)
                                .font(.caption)
                                .foregroundStyle(Color.labelSecondary)
                        }
                    } icon: {
                        Image(systemName: feature.symbol)
                    }
                }
                .toggleStyle(.spring)
                .disabled(isLast)
                .accessibilityHint(isLast ? "At least one feature stays on." : "")
                .accessibilityIdentifier("profile.feature." + feature.rawValue)
            }
        } footer: {
            // No "Features" header: it only repeated the page's title.
            Text(footer)
        }

        // Quests come from food tracking and workouts; without either there are none to show.
        if !appState.enabledFeatures.isDisjoint(with: [.tracking, .workouts]) {
            Section {
                Toggle(isOn: Binding(get: { quests.isOn }, set: setQuests)) {
                    Label {
                        VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                            Text("Daily quests")
                            Text("Small goals for today on Home")
                                .font(.caption)
                                .foregroundStyle(Color.labelSecondary)
                        }
                    } icon: {
                        Image(systemName: "checkmark.seal.fill")
                    }
                }
                .toggleStyle(.spring)
                .accessibilityIdentifier("profile.dailyQuests")
            } footer: {
                Text("Like logging breakfast or a short workout. Turning them off keeps your progress.")
            }
        }
    }

    @State private var quests = DailyQuestsSetting.shared

    /// Off also clears tonight's quest nudge; on lines it up again.
    private func setQuests(_ on: Bool) {
        quests.set(on)
        DailyLoopStore.shared.refresh()
        ReminderStore.shared.scheduleStreakNudges(quests.nudgeState(DailyLoopStore.shared.state))
    }

    /// Each sentence is looked up on its own (a glued-together string has no translation).
    private var footer: String {
        let text = String(localized: "Choose what you use Nourlo for. Turned-off parts leave the tab bar, Home and quick actions; your data stays.", bundle: .app)
        // Groceries alone skips the body questions in onboarding.
        guard !FeatureLayout.asksBodyStats(appState.enabledFeatures) else { return text }
        return text + " " + String(localized: "Tracking, meals and workouts use your body stats: check them in Goals & targets › Body stats when you turn one on.", bundle: .app)
    }
}
