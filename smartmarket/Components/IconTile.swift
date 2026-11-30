import SwiftUI

// MARK: - Icon tile
//
// The one icon tile (DESIGN.md › Shapes: icon tiles use the chip radius). A symbol at a text
// style on a filled square: the fill colour with ink by default (Shop rows, meal sections,
// onboarding options), or a section's colour with on-accent ink (Home's section badges). The
// tile grows with Dynamic Type up to `maxScale`, so the row's icon column stays steady and the
// glyph never spills out.

struct IconTile: View {
    let symbol: String
    /// The side at the default text size.
    var size: CGFloat = 40
    /// The symbol's text style; nil picks one from the size.
    var font: Font? = nil
    var fill: Color = .surfaceSecondary
    var ink: Color = .labelPrimary
    /// How far the tile may grow with the text (1.5 = half as big again).
    var maxScale: CGFloat = 1.5

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    private var side: CGFloat { size * min(scale, maxScale) }

    var body: some View {
        Image(systemName: symbol)
            .font(font ?? (size >= 44 ? .title3 : .subheadline.weight(.medium)))
            .foregroundStyle(ink)
            .frame(width: side, height: side)
            .background(fill, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
            .accessibilityHidden(true)
    }
}

#Preview {
    HStack(spacing: Spacing.md) {
        IconTile(symbol: "carrot.fill", size: 36)
        IconTile(symbol: "cart.fill")
        IconTile(symbol: "fork.knife", size: 44)
        IconTile(symbol: "flame.fill", font: .body.weight(.bold), fill: .dullPink, ink: .onAccent, maxScale: .infinity)
    }
    .padding()
}
