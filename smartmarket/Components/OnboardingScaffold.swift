import SwiftUI

// MARK: - Onboarding scaffold
//
// The one frame every onboarding screen sits in: a round back button, a thin
// progress line with "3 / 11", one big question, the answer in the middle and
// the action pinned to the bottom. One question per screen, nothing to scroll.

struct OnboardingScaffold<Content: View, Footer: View>: View {

    @Bindable var vm: OnboardingViewModel
    let step: OnboardingStep
    let title: String
    var subtitle: String? = nil
    /// Side padding for the answer area; lists that run edge to edge pass 0.
    var contentPadding: CGFloat = Spacing.xl
    @ViewBuilder var content: () -> Content
    @ViewBuilder var footer: () -> Footer
    @State private var counterWidth: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            // Keep the last action a thumb's width clear of the screen edge on
            // phones with and without a home indicator.
            page(bottomPadding: max(Spacing.lg, 40 - geo.safeAreaInsets.bottom))
        }
        .background(Color.surfaceGrouped.ignoresSafeArea())
        .navigationBarHidden(true)
        // Screens are built to fit without scrolling, so very large text is capped here.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func page(bottomPadding: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            topBar
                .padding(.horizontal, Spacing.xl)
                .padding(.top, Spacing.sm)

            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text(title)
                    .font(.system(.largeTitle, design: .rounded).weight(.bold))
                    .foregroundStyle(Color.labelPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Color.labelSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, Spacing.xl)
            .padding(.top, Spacing.xl)
            .padding(.bottom, Spacing.lg)

            // Laid out as an overlay so tall content can never push the
            // pinned actions off the screen.
            Color.clear
                .overlay(alignment: .top) {
                    content()
                        .padding(.horizontal, contentPadding)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
                .clipped()

            VStack(spacing: Spacing.sm) { footer() }
                .padding(.horizontal, Spacing.xl)
                .padding(.top, Spacing.md)
                .padding(.bottom, bottomPadding)
        }
    }

    private var topBar: some View {
        HStack(spacing: Spacing.lg) {
            Button {
                if !vm.path.isEmpty { vm.path.removeLast() }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    // Points back toward the leading edge in Arabic too (it pointed left on the right).
                    .flipsForRightToLeftLayoutDirection(true)
                    .foregroundStyle(Color.labelPrimary)
                    .frame(width: 44, height: 44)
                    .background(Color.surface, in: Circle())
                    .overlay(Circle().strokeBorder(Color.hairline, lineWidth: 1))
            }
            .buttonStyle(ScalePressStyle())
            .accessibilityLabel("Back")
            .opacity(vm.path.isEmpty ? 0 : 1)
            .disabled(vm.path.isEmpty)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.surfaceSecondary)
                    Capsule().fill(Color.labelPrimary)
                        .frame(width: geo.size.width * vm.progress(of: step))
                }
            }
            .frame(height: 4)

            Text("\(vm.number(of: step).formatted()) / \(vm.totalSteps.formatted())" as String)
                .font(.footnote.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(Color.labelSecondary)
                // As wide as the widest count, so the bar keeps one length from "1 / 12" to
                // "12 / 12" instead of shortening on the later screens.
                .frame(minWidth: counterWidth, alignment: .trailing)
                .background {
                    Text("\(vm.totalSteps.formatted()) / \(vm.totalSteps.formatted())" as String)
                        .font(.footnote.weight(.medium))
                        .monospacedDigit()
                        .fixedSize()
                        .hidden()
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { counterWidth = $0 }
                }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Setup progress")
        .accessibilityValue(String(localized: "Step \(vm.number(of: step)) of \(vm.totalSteps)", bundle: .app))
    }
}

// MARK: - Next button

/// The pinned primary action. Pushes the screen after `from` onto the onboarding
/// path, or finishes onboarding ("Get started") when `from` is the last screen
/// the chosen features need.
struct OnboardingNextButton: View {
    @Bindable var vm: OnboardingViewModel
    let from: OnboardingStep
    let identifier: String

    var body: some View {
        Button { vm.continueFrom(from) } label: {
            Text(vm.step(after: from) == nil ? "Get started" : "Next").primaryButtonLabel()
        }
        .buttonStyle(ScalePressStyle())
        .accessibilityIdentifier(identifier)
    }
}

// MARK: - Option row

/// A choice card: icon tile, title and optional detail. For a single choice the
/// outline alone shows it; `multiSelect` rows (several can be on) look the same: highlighted, no tick.
struct OnboardingOptionRow: View {
    let symbol: String
    let title: String
    var subtitle: String? = nil
    var trailing: String? = nil
    var multiSelect = false
    let isSelected: Bool
    let onTap: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// At accessibility sizes the figure ("1,996 kcal") goes under the words, so the title
    /// and its line get the row's width instead of breaking word by word.
    private var stacked: Bool { typeSize.isAccessibilitySize }

    private var trailingText: some View {
        Text(trailing ?? "")
            .font(.footnote.weight(.medium))
            .monospacedDigit()
            .foregroundStyle(Color.labelSecondary)
            .lineLimit(1)
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: Spacing.md) {
                // The shared icon tile; onboarding caps text at accessibility 1, so it stays near 44 pt.
                IconTile(symbol: symbol, size: 44, font: .body.weight(.medium), maxScale: 1.25)

                VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.labelPrimary)
                    if let subtitle {
                        Text(subtitle)
                            .font(.footnote)
                            .foregroundStyle(Color.labelSecondary)
                            // Lines rather than shrinking: German and Russian run long.
                            .lineLimit(stacked ? 4 : 2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if trailing != nil, stacked { trailingText }
                }
                .multilineTextAlignment(.leading)

                Spacer(minLength: Spacing.sm)

                if trailing != nil, !stacked {
                    trailingText.layoutPriority(1)
                }

            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)
            .frame(minHeight: 68)
            // No tick: a chosen row is the one whose accent outline draws itself round it.
            .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .selectionOutline(isSelected, cornerRadius: Radius.card)
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(ScalePressStyle())
        .animation(reduceMotion ? .reducedFade : .snappyValue, value: isSelected)
        .sensoryFeedback(.selection, trigger: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Stacks option rows, and only falls back to scrolling if they truly can't fit
/// (small phone with enlarged text).
struct OnboardingOptionList<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: Spacing.md) { content() }
            // Scrolling only as a fallback; the faded edge says there is more below.
            ScrollView { VStack(spacing: Spacing.md) { content() }.padding(.bottom, Spacing.lg) }
                .scrollIndicators(.hidden)
                .bottomScrollFade()
        }
    }
}

/// Big number with a small unit beside it, shown above a ruler.
struct OnboardingReadout: View {
    let number: String
    var unit: String = ""
    /// 56 pt at the default text size, growing and shrinking with Dynamic Type.
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize: CGFloat = 56
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs + 2) {
            Text(number)
                .font(.system(size: numberSize, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Color.labelPrimary)
                .contentTransition(.numericText())
            if !unit.isEmpty {
                Text(unit)
                    .font(.title3)
                    .foregroundStyle(Color.labelSecondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .animation(reduceMotion ? nil : .snappyValue, value: number)
        .accessibilityHidden(true)
    }
}
