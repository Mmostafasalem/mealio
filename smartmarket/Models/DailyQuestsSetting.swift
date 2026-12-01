import Foundation

// MARK: - Daily quests switch (UX review N15)
//
// Quests are optional and off for new people: progress you can see can motivate,
// but a streak can also make a missed day feel like failure. People who already
// had quest progress when this switch arrived keep them on, so nothing they
// built disappears. Turned on and off in Profile › Features.

@MainActor
@Observable
final class DailyQuestsSetting {
    static let shared = DailyQuestsSetting()
    /// Bool. Missing until `migrate` has decided once.
    static let key = "dailyQuests_v1"

    private(set) var isOn: Bool
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        Self.migrate(defaults: defaults)
        isOn = defaults.bool(forKey: Self.key)
    }

    func set(_ on: Bool) {
        isOn = on
        defaults.set(on, forKey: Self.key)
    }

    /// Decides once, at launch, before anything new is written to the progress
    /// ledger: on when the ledger already holds a finished quest, off otherwise
    /// (a new install). Does nothing once decided, so it is safe to run twice.
    static func migrate(defaults: UserDefaults = .standard) {
        guard defaults.object(forKey: key) == nil else { return }
        let ledger = ResilientStorage.loadArray(LoopEvent.self, key: DailyLoopStore.key, defaults: defaults)
        let hadProgress = ledger.contains { if case .questDone = $0 { return true } else { return false } }
        defaults.set(hadProgress, forKey: key)
    }

    /// The loop state the evening nudge may use: an empty one (no nudge) while quests are off.
    func nudgeState(_ state: LoopState) -> LoopState { isOn ? state : LoopState() }
}
