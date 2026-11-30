import SwiftUI

// MARK: - Home sections
//
// TestFlight B4: "everything here looks the same … it should clarify which part
// belongs to which, maybe more colors more icons, more charts, some call to action
// buttons". Each Home section has its own colour and icon badge, a tinted band
// behind its header, and one call-to-action button in that colour. The colours
// all follow the colour theme the person picked (see `HomeSection.color`).

enum HomeSection {
    case meals, groceries, training, activity

    /// Owner, 28 Nov 2026: the sections "should match the colour of the appearance
    /// picked". Every section uses the chosen theme's accent; icons, titles and each
    /// section's own button keep them apart.
    /// Each section is a shade of that accent, so they still read apart: meals the
    /// accent itself, groceries a step away, training two steps. The steps go lighter
    /// when the text on the accent is dark and darker when it is light, so the
    /// button text stays readable in every theme.
    var color: Color {
        switch self {
        case .meals: return .progress
        case .groceries: return Color.progress.sectionShade(0.22)
        case .training, .activity: return Color.progress.sectionShade(0.42)
        }
    }
}

/// A section's header: a filled icon badge in the section's colour, the title, and an optional line under it.
struct HomeSectionHeader<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    let symbol: String
    let section: HomeSection
    @ViewBuilder var trailing: () -> Trailing
    /// The badge grows with the text, so its glyph never spills out at large sizes.
    @ScaledMetric(relativeTo: .body) private var badge: CGFloat = 40

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.md) {
            Image(systemName: symbol)
                .font(.body.weight(.bold))
                .foregroundStyle(Color.onAccent)
                .frame(width: badge, height: badge)
                .background(section.color, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Color.labelPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle {
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(Color.labelSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spacing.sm)
            trailing()
        }
    }
}

extension HomeSectionHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil, symbol: String, section: HomeSection) {
        self.init(title: title, subtitle: subtitle, symbol: symbol, section: section) { EmptyView() }
    }
}

/// The section's call to action: a full-width button filled with the section's colour.
struct HomeSectionButton: View {
    let title: String
    let symbol: String
    let section: HomeSection
    /// Tinted by default: Log food is Home's one solid (primary) button, so it stands out
    /// (DESIGN.md: one primary per screen; Von Restorff effect).
    var prominent = false
    let action: () -> Void

    var body: some View {
        Button(action: action) { HomeSectionButtonLabel(title: title, symbol: symbol, section: section, prominent: prominent) }
            .buttonStyle(ScalePressStyle())
    }
}

struct HomeSectionButtonLabel: View {
    let title: String
    let symbol: String
    let section: HomeSection
    var prominent = true

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: symbol).accessibilityHidden(true)
            Text(title).lineLimit(1).minimumScaleFactor(0.8)
        }
        .font(.subheadline.weight(.bold))
        .foregroundStyle(prominent ? Color.onAccent : Color.labelPrimary)
        // 44 pt at the default size; grows with the text instead of shrinking it.
        .padding(.vertical, Spacing.sm)
        .padding(.horizontal, Spacing.md)
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(prominent ? section.color : section.color.opacity(0.18),
                    in: RoundedRectangle(cornerRadius: Radius.pill, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Radius.pill, style: .continuous))
    }
}

extension View {
    /// A Home section card: the shared card surface washed with the section's
    /// colour (a flat tint, no gradient), so each section reads as its own.
    func homeSectionCard(_ section: HomeSection) -> some View {
        self
            .padding(Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(section.color.opacity(0.13),
                        in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .premiumCard()
    }
}

extension Color {
    /// This colour mixed toward white (when the ink on the accent is dark) or toward
    /// black (when it is light), by `amount` (0…1). Follows light and dark mode.
    func sectionShade(_ amount: Double) -> Color {
        let base = UIColor(self), ink = UIColor(Color.onAccent)
        return Color(UIColor { traits in
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            base.resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a)
            var ir: CGFloat = 0, ig: CGFloat = 0, ib: CGFloat = 0, ia: CGFloat = 0
            ink.resolvedColor(with: traits).getRed(&ir, green: &ig, blue: &ib, alpha: &ia)
            let inkIsLight = 0.2126 * ir + 0.7152 * ig + 0.0722 * ib > 0.5
            let target: CGFloat = inkIsLight ? 0 : 1
            let t = CGFloat(min(max(amount, 0), 1))
            return UIColor(red: r + (target - r) * t, green: g + (target - g) * t, blue: b + (target - b) * t, alpha: a)
        })
    }
}
