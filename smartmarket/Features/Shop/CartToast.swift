import SwiftUI

// MARK: - View list (UX review N12)
//
// The one control over the catalogue that goes to the Shopping list: "View list · N"
// with the estimated total, floating above the tab bar. The catalogue is opened from
// the list ("Add food"), so it goes back there. It rises when the list gets its first
// item, gives a small nod each time an item is added, and goes when the list is empty.
// Put it in the list's `safeAreaInset(edge: .bottom)` so the last rows can scroll clear
// of it. Reduce Motion: it fades in and out and doesn't bounce.

struct CartToast: View {
    @State private var cart = ShoppingCartService.shared
    /// Counts additions, to bounce the card.
    @State private var bumps = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Own container so the insert/remove animation is scoped to the card.
        VStack(spacing: 0) {
            if cart.lineCount > 0 {
                card
                    .padding(.horizontal, Spacing.lg)
                    .padding(.vertical, Spacing.sm)
                    .transition(reduceMotion ? .opacity
                                : .move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.94, anchor: .bottom)))
            }
        }
        // The card motion token (DESIGN.md › Motion): settles without a wobble.
        .animation(reduceMotion ? .reducedFade : .smoothCard, value: cart.lineCount > 0)
        .onChange(of: cart.itemCount) { old, new in
            if new > old, old > 0, !reduceMotion { bumps &+= 1 }
        }
    }

    private var card: some View {
        Button { dismiss() } label: {
            HStack(spacing: Spacing.md) {
                Text(String(localized: "View list · \(cart.lineCount)", bundle: .app))
                    .font(.headline)
                    .contentTransition(.numericText(value: Double(cart.lineCount)))
                    .lineLimit(2)
                Spacer(minLength: Spacing.sm)
                Text(Money.format(eur: cart.total))
                    .font(.headline.monospacedDigit())
                    .contentTransition(.numericText(value: cart.total))
                    .lineLimit(1)
                    .fixedSize()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .opacity(0.85)
                    .flipsForRightToLeftLayoutDirection(true)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Color.onAccent)
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)
            .frame(minHeight: 52)
            .background {
                // Card radius and the floating-overlay shadow (DESIGN.md › Shapes, Elevation).
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .fill(Color.dullPink)
                    .elevation(Elevation.high)
            }
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .animation(reduceMotion ? nil : .snappyValue, value: cart.itemCount)
        }
        .buttonStyle(ScalePressStyle())
        .keyframeAnimator(initialValue: 1.0, trigger: bumps) { content, scale in
            content.scaleEffect(scale, anchor: .bottom)
        } keyframes: { _ in
            // A small nod for each item added: frequent, so short and without a wobble.
            SpringKeyframe(1.03, duration: 0.1, spring: .snappy)
            SpringKeyframe(1.0, duration: 0.25, spring: .smooth)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("View list")
        .accessibilityValue((cart.lineCount == 1 ? String(localized: "1 item", bundle: .app)
                                                 : String(localized: "\(cart.lineCount) items", bundle: .app))
                            + ", " + Money.format(eur: cart.total))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("shop.viewCart")
    }
}
