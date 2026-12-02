import SwiftUI

// MARK: - Drawn selection outline
//
// Owner, 28 Nov 2026, with the "Stroke-Draw Outline" button: "use this for all of
// the highlight selections and make sure to match appearance colour". Whatever is
// chosen (an option row, a chip, a card, a day) gets an outline in the theme's
// accent that draws itself around the shape (0.9 s, ease in-out, as in the
// original's stroke-dashoffset), over a faint wash of the same colour. Unchosen, the
// outline is undrawn and only a hairline shows. The colour is `Color.progress`, so
// it follows Profile › Appearance.
//
// Use `.selectionOutline(isSelected, cornerRadius:)` instead of filling or
// bordering a chosen item yourself; a capsule is `cornerRadius: .infinity`.
// Reduce Motion: the outline appears without drawing.

struct SelectionOutline: ViewModifier {
    let isSelected: Bool
    var cornerRadius: CGFloat
    var lineWidth: CGFloat = 2
    /// The faint hairline round an unchosen item; off where the item has its own edge.
    var showsResting = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// cubic-bezier(0.65, 0, 0.35, 1) over 0.9 s, the original's draw.
    static var draw: Animation { .timingCurve(0.65, 0, 0.35, 1, duration: 0.9) }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: min(cornerRadius, 9999), style: .continuous)
    }

    func body(content: Content) -> some View {
        content
            // Over the item, not behind it: every chosen item has an opaque fill of its own
            // (surface, tint), which hid a wash drawn behind it, leaving the 2.3:1 outline to
            // carry "chosen" alone (DESIGN.md, Selection outline).
            .overlay {
                shape.fill(Color.progress.opacity(isSelected ? 0.1 : 0))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .overlay {
                if showsResting {
                    shape.strokeBorder(Color.hairline, lineWidth: 1)
                        .opacity(isSelected ? 0 : 1)
                }
            }
            .overlay {
                shape.inset(by: lineWidth / 2)
                    .trim(from: 0, to: isSelected ? 1 : 0)
                    .stroke(Color.progress, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
                    .allowsHitTesting(false)
            }
            .animation(reduceMotion ? .easeOut(duration: 0.15) : Self.draw, value: isSelected)
    }
}

extension View {
    /// The app's one look for a chosen item: an accent outline that draws itself round it.
    func selectionOutline(_ isSelected: Bool, cornerRadius: CGFloat, lineWidth: CGFloat = 2,
                          showsResting: Bool = true) -> some View {
        modifier(SelectionOutline(isSelected: isSelected, cornerRadius: cornerRadius,
                                  lineWidth: lineWidth, showsResting: showsResting))
    }
}

#Preview("Selection outline") {
    @Previewable @State var chosen = 1
    VStack(spacing: Spacing.md) {
        ForEach(0..<3) { index in
            Button { chosen = index } label: {
                Text(String(localized: "Option \(index + 1)", bundle: .app))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.labelPrimary)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                    .selectionOutline(chosen == index, cornerRadius: Radius.card)
            }
            .buttonStyle(.plain)
        }
        HStack {
            ForEach(0..<3) { index in
                Button { chosen = index } label: {
                    Text(String(localized: "Chip \(index + 1)", bundle: .app))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.labelPrimary)
                        .padding(.horizontal, 14).frame(minHeight: 40)
                        .background(Color.surfaceSecondary, in: Capsule())
                        .selectionOutline(chosen == index, cornerRadius: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
    }
    .padding(Spacing.lg)
    .background(Color.surfaceGrouped)
}
