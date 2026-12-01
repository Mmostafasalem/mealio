import SwiftUI

// MARK: - Nourlo's hello (UX review N06)
//
// The 23-step tour no longer starts after onboarding: people start using the app
// first. Instead Nourlo says hello once, in one line, in a small speech bubble
// hanging from it at the top of Home, and says where help is. It goes when the
// person closes it or taps Nourlo, and never comes back. Tips for single features
// (`NourloTips`) wait until it has gone, so Home never shows two at once.

/// When Nourlo's hello shows.
enum NourloWelcome {
    static let seenKey = "nourloWelcomeSeen_v1"
    /// UI tests (which hide it) pass `-NourloShowWelcome YES` to see it.
    static let showArgument = "-NourloShowWelcome"

    /// Once, for people who haven't met Nourlo: not after it was closed, and not for
    /// people who already had the tour (`guidedTourSeen_v1`, everyone from before).
    static func shouldShow(defaults: UserDefaults = .standard,
                           arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        if defaults.bool(forKey: seenKey) || defaults.bool(forKey: GuidedTour.seenKey) { return false }
        // Since 2 Dec 2026 the short tour greets new people instead (`GuidedTour.startIfNeeded`),
        // so the hello only shows where it is asked for: the UI tests that check it.
        return arguments.contains(showArgument)
    }

    /// Closed (or Nourlo was tapped): never again. Safe to call twice.
    static func dismiss(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: seenKey)
    }
}

/// The one-line hello under Nourlo, with a tail pointing up at it and a close button.
struct NourloWelcomeBubble: View {
    let dismiss: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    /// From the bubble's trailing edge to the middle of Nourlo, which sits left of the
    /// 44 pt avatar in the header (mirrors with the header in right-to-left languages).
    private static let tailInset: CGFloat = 44 + Spacing.sm + 18

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Tail()
                .fill(Color.surfaceElevated)
                .frame(width: 20, height: 9)
                .padding(.trailing, Self.tailInset)
                .accessibilityHidden(true)
            HStack(alignment: .center, spacing: Spacing.sm) {
                Text("Hi, I'm Nourlo! Tap me any time for shortcuts and help with a page.")
                    .font(.subheadline)
                    .foregroundStyle(Color.labelPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("home.welcome")
                Button(action: dismiss) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Color.labelSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss")
                .accessibilityHint("Closes Nourlo's hello")
                .accessibilityIdentifier("home.welcome.dismiss")
            }
            .padding(.leading, Spacing.lg)
            .padding(.trailing, Spacing.xs)
            .padding(.vertical, Spacing.xs)
            .background(Color.surfaceElevated, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .compositingGroup()
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.1), radius: 10, x: 0, y: 4)
        .accessibilityElement(children: .contain)
    }

    /// A small rounded triangle pointing up.
    private struct Tail: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY), control: CGPoint(x: rect.midX - 3, y: rect.maxY - 2))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.midX + 3, y: rect.maxY - 2))
            path.closeSubpath()
            return path
        }
    }
}
