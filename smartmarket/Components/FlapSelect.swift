import SwiftUI

// MARK: - Flap board select
//
// Owner, 28 Nov 2026, with the "Flap Board Select" component: "replace whatever in
// our app with this, make it all use this". Every dropdown in Nourlo is this one.
// The trigger is a flat plate: a round dot, the value in spaced capitals, a chevron
// that turns over. Opening it drops the choices under it one after another like the
// flaps of a departure board: each hangs from its top edge, turned 90° away, and
// swings down with a small overshoot (the original's cubic-bezier(.3,1.4,.4,1) over
// 0.4 s), 70 ms apart. The row under the finger is inked (text colour behind, page
// colour in front); the chosen row is heavier and carries a tick in the accent.
// Picking a row closes the board.
//
// The list opens in place and pushes what is below it down, so it works inside
// lists and sheets without being clipped. Colours are the app's theme tokens.
//
// Accessibility: the plate is one button ("Meal, Lunch"; swipe up or down to change
// it), and each open flap is a button marked selected when chosen; flaps are
// "<identifier>.option.<n>" for UI tests. Reduce Motion: the rows fade in together.

struct FlapSelect<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [Value]
    let label: (Value) -> String
    /// Shows the title above the plate; off when the row already names it.
    var showsTitle = true
    var accessibilityIdentifier: String? = nil
    /// Off for values that are already in their own language (each language's own name).
    var translatesLabels = true

    /// The rows take up their space.
    @State private var open = false
    /// The flaps are down.
    @State private var down = false
    @State private var pressed: Int?
    @State private var closing: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Seventy milliseconds between flaps, as in the original.
    private static var stagger: Double { 0.07 }
    private static var corner: CGFloat { 5 }
    private var selectedIndex: Int { options.firstIndex(of: selection) ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if showsTitle {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.labelSecondary)
            }
            plate
            if open {
                VStack(spacing: 3) {
                    ForEach(Array(options.enumerated()), id: \.offset) { index, value in
                        flap(value, index: index)
                    }
                }
                .transition(.identity)
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
        .onDisappear { closing?.cancel(); open = false; down = false }
        .accessibilityElement(children: .contain)
    }

    // MARK: Plate

    private var plate: some View {
        Button { setOpen(!open || !down) } label: {
            HStack(spacing: 10) {
                dot(selectedIndex)
                Text(verbatim: shown(selection).uppercased())
                    .font(Self.font(.semibold))
                    .tracking(Self.tracking(shown(selection)))
                    .foregroundStyle(Color.labelPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .contentTransition(.opacity)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.labelSecondary)
                    .rotationEffect(.degrees(down ? 180 : 0))
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Color.surfaceSecondary, in: RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Self.corner, style: .continuous).strokeBorder(Color.hairline, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: down)
        // One button: "Meal, Lunch". Swiping up or down changes it without opening.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(Text(verbatim: shown(selection)))
        .accessibilityHint(down ? "Closes the choices" : "Shows the choices")
        .accessibilityAddTraits(.isButton)
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 1 : -1
            let next = min(max(selectedIndex + step, 0), options.count - 1)
            if options.indices.contains(next) { selection = options[next] }
        }
        .accessibilityIdentifier(accessibilityIdentifier ?? "flapSelect")
    }

    // MARK: Flaps

    private func flap(_ value: Value, index: Int) -> some View {
        let chosen = value == selection
        let inked = pressed == index
        return HStack(spacing: 10) {
            dot(index)
            Text(verbatim: shown(value).uppercased())
                .font(Self.font(chosen ? .heavy : .medium))
                .tracking(Self.tracking(shown(value)))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if chosen {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(inked ? Color.surface : Color.progress)
            }
        }
        .foregroundStyle(inked ? Color.surface : Color.labelPrimary)
        .padding(.horizontal, 12)
        .frame(minHeight: 40)
        .background(inked ? Color.labelPrimary : Color.surfaceSecondary,
                    in: RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
        .contentShape(Rectangle())
        // Hangs from its top edge; turned away until the board opens.
        .rotation3DEffect(.degrees(down || reduceMotion ? 0 : -90), axis: (x: 1, y: 0, z: 0),
                          anchor: .top, perspective: 0.45)
        .opacity(down ? 1 : (reduceMotion ? 0 : 1))
        .animation(reduceMotion ? .easeOut(duration: 0.18)
                   : .spring(response: 0.4, dampingFraction: 0.58).delay(Double(index) * Self.stagger),
                   value: down)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in if pressed != index { pressed = index } }
                .onEnded { drag in
                    pressed = nil
                    // A scroll that started on a flap is not a pick.
                    guard abs(drag.translation.height) < 12, abs(drag.translation.width) < 24 else { return }
                    pick(value)
                }
        )
        .allowsHitTesting(down)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: shown(value)))
        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { pick(value) }
        .accessibilityHidden(!down)
        .accessibilityIdentifier((accessibilityIdentifier ?? "flapSelect") + ".option.\(index)")
    }

    /// The round swatch: the accent, a little fainter for each later choice.
    private func dot(_ index: Int) -> some View {
        Circle()
            .fill(Color.progress.opacity(max(0.3, 1 - Double(index % 4) * 0.22)))
            .frame(width: 10, height: 10)
            .accessibilityHidden(true)
    }

    /// The value in the app's language. Translated before it is put in capitals: the table has
    /// "Breakfast", not "BREAKFAST", so capitals first left every language showing English.
    private func shown(_ value: Value) -> String {
        translatesLabels ? AppLocalization.translate(label(value)) : label(value)
    }

    /// The board's spaced capitals. Arabic letters join to their neighbours, so Arabic is
    /// drawn whole, without tracking (DESIGN.md › Layout, right-to-left).
    private static func tracking(_ text: String) -> CGFloat {
        text.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) || (0x0750...0x077F).contains($0.value) } ? 0 : 1.4
    }

    private static func font(_ weight: Font.Weight) -> Font {
        .system(.footnote, design: .monospaced).weight(weight)
    }

    // MARK: Opening and closing

    private func setOpen(_ wanted: Bool) {
        closing?.cancel()
        if wanted {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { open = true }
            // The rows are laid out turned away first, then swing down.
            DispatchQueue.main.async { down = true }
        } else {
            down = false
            let wait = reduceMotion ? 0.18 : 0.26
            closing = Task { @MainActor in
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { open = false }
            }
        }
    }

    private func pick(_ value: Value) {
        guard down else { return }
        if value != selection { selection = value }
        setOpen(false)
    }
}

#Preview("Flap board select") {
    @Previewable @State var slot: MealSlot = .lunch
    VStack(alignment: .leading, spacing: Spacing.lg) {
        FlapSelect(title: "Meal", selection: $slot, options: MealSlot.allCases, label: \.title)
        Text(String(localized: "Logged to \(slot.title.localizedForApp)", bundle: .app)).font(.footnote).foregroundStyle(Color.labelSecondary)
        Spacer()
    }
    .padding(Spacing.lg)
    .background(Color.surfaceGrouped)
}
