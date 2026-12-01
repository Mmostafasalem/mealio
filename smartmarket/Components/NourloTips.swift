import SwiftUI
import TipKit

/// TipKit setup and the app's few tips (UX review N06: one-time tips where a feature
/// is first used, instead of a tour before real use). Each tip shows once, on the
/// screen where the feature is, and is invalidated as soon as the person does the
/// thing it teaches; its × dismisses it for good. TipKit's views read with VoiceOver.
///
/// Placement rule: tips are inline (`TipView`), so they never cover controls, and
/// a screen holds one tip at most (Home's waits for Nourlo's hello to go).
enum NourloTips {

    /// The launch argument UI tests pass (`-NourloUITesting YES`) to keep tips away.
    static let uiTestingKey = "NourloUITesting"
    /// UI tests that check the tips pass this (with `-NourloUITesting YES`) to see them.
    static let showArgument = "-NourloShowTips"

    /// True when the app was launched by the UI tests. Reads the argument domain
    /// (`-NourloUITesting YES`) as well as plain arguments.
    static func isUITesting(arguments: [String] = ProcessInfo.processInfo.arguments,
                            defaults: UserDefaults = .standard) -> Bool {
        #if !DEBUG
        return false   // test switches never reach App Store builds
        #else
        if let index = arguments.firstIndex(of: "-" + uiTestingKey) {
            let next = arguments.index(after: index)
            guard next < arguments.endIndex else { return true }
            return ["yes", "true", "1"].contains(arguments[next].lowercased())
        }
        return defaults.bool(forKey: uiTestingKey)
        #endif
    }

    /// Call once at launch, before any view with a tip appears.
    static func configure() {
        // Must run before `Tips.configure`. UI tests hide tips, except the ones about
        // tips (`-NourloShowTips YES`), which start from a fresh tip store.
        if isUITesting() {
            if ProcessInfo.processInfo.arguments.contains(showArgument) {
                try? Tips.resetDatastore()
            } else {
                Tips.hideAllTipsForTesting()
            }
        }
        do {
            try Tips.configure([
                // Each screen has one tip, so a tip can show the first time its screen
                // is opened, not a day later.
                .displayFrequency(.immediate),
                .datastoreLocation(.applicationDefault),
            ])
        } catch {
            // Already configured (or the store couldn't open): tips just don't show.
        }
        // People who won't see Nourlo's hello (it was closed, or they had the tour)
        // get Home's tip straight away.
        // People still to get the first-time tour wait for it to end (`GuidedTour.finish`).
        let tourPending = !UserDefaults.standard.bool(forKey: GuidedTour.seenKey)
            && !(isUITesting() && !ProcessInfo.processInfo.arguments.contains(GuidedTour.showArgument))
        if !NourloWelcome.shouldShow(), !tourPending { welcomeDone() }
    }

    /// Nourlo's hello on Home has gone: Home's own tip may show now.
    static func welcomeDone() {
        if !LogFoodTip.welcomeDone { LogFoodTip.welcomeDone = true }
    }

    /// Food was logged (in the app or through Siri / Shortcuts): the "Log food"
    /// tip has done its job. (Intent files can't import TipKit, whose `@Parameter`
    /// clashes with App Intents', so they call this.)
    static func foodLogged() {
        LogFoodTip().invalidate(reason: .actionPerformed)
    }

    /// Whether the logger should offer the scanner at all, given the device and
    /// camera permission. Denied permission still offers it, so the person gets
    /// an honest explanation and a way to Settings; a restricted camera (Screen
    /// Time, MDM) cannot be changed by them, so the button stays hidden.
    static func shouldOfferScan(isSupported: Bool, cameraRestricted: Bool) -> Bool {
        isSupported && !cameraRestricted
    }
}

// MARK: - Tips

/// On Home's "Log food" button, once Nourlo's hello has gone (one tip on Home at a time).
nonisolated struct LogFoodTip: Tip {
    /// Set when Nourlo's hello is closed, or at launch for people who won't see it.
    @Parameter static var welcomeDone: Bool = false

    var id: String { "nourlo.logFood" }
    var title: Text { Text("Log food in two taps") }
    var message: Text? { Text("Tap Log food, then the plus next to any food to add a standard portion.") }
    var image: Image? { Image(systemName: "fork.knife") }
    var rules: [Rule] {
        #Rule(Self.$welcomeDone) { $0 == true }
    }
}

/// On Meals, above today's meals, until a meal's review is first opened.
nonisolated struct MealReviewTip: Tip {
    var id: String { "nourlo.mealReview" }
    var title: Text { Text("Review and log a meal") }
    var message: Text? { Text("Open a meal and tap Review recipe and log to check the portions. Logging takes the food from At home.") }
    var image: Image? { Image(systemName: "checklist.checked") }
}

/// On Train, above the workout builder, until the first workout is built.
nonisolated struct BuildWorkoutTip: Tip {
    var id: String { "nourlo.buildWorkout" }
    var title: Text { Text("Build a workout") }
    var message: Text? { Text("Pick a type, a length and a level, then tap Generate workout and follow along set by set.") }
    var image: Image? { Image(systemName: "figure.strengthtraining.traditional") }
}

/// In the food logger, only on devices that can scan.
nonisolated struct ScanBarcodeTip: Tip {
    var id: String { "nourlo.scanBarcode" }
    var title: Text { Text("Scan a barcode") }
    var message: Text? { Text("Point the camera at a package to fill in its nutrition.") }
    var image: Image? { Image(systemName: "barcode.viewfinder") }
}

/// In Shop, while the weekly budget is still the default.
nonisolated struct WeeklyBudgetTip: Tip {
    /// Set by Shop from the cart: true once the person has changed the budget.
    @Parameter static var hasCustomBudget: Bool = false

    var id: String { "nourlo.weeklyBudget" }
    var title: Text { Text("Set a weekly budget") }
    var message: Text? { Text("Tap Edit to set what you spend on groceries each week. Meal plans stay within it.") }
    var image: Image? { Image(systemName: "banknote") }
    var rules: [Rule] {
        #Rule(Self.$hasCustomBudget) { $0 == false }
    }
}
