import SwiftUI

/// "Take the tour" for Profile › Help: closes Profile, goes to Home and runs the
/// whole guided tour (`GuidedTour`); the quick actions only help with one page.
/// A plain list row, for a `List` section.
struct ReplayTourRow: View {
    var body: some View {
        Button { GuidedTour.shared.replay() } label: {
            Label("Take the tour", systemImage: "sparkles")
        }
        .accessibilityHint("Goes back to Home and shows you around every page")
        .accessibilityIdentifier("profile.replayTour")
    }
}
