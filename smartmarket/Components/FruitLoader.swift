import SwiftUI

// MARK: - Fruit loader
//
// Owner, 28 Nov 2026, with the "Fruit Orange" loader: "update all of our loaders
// with this loader and make it match the appearance colour". A slice of fruit seen
// from above: a peel ring, a small core, and eight wedges that light up one after
// another in a wave (each pulse 1.6 s, 0.2 s apart) while the whole slice turns
// once every 8 s. It is drawn in the theme's accent (`Color.progress`), so it is an
// orange in Sunset Orange, a lime in Forest Green, a berry in Berry Red.
//
// Every spinner in the app is this one: `FruitProgressStyle` is set once at the
// app's root, so a plain `ProgressView()` draws the fruit (bars with a value stay
// bars). Inside a filled button, pass the button's ink as `color`.
//
// Reduce Motion: the slice stands still with every wedge lit, as in the original.

struct FruitLoader: View {
    /// The peel and the wedges. `nil`: the theme's accent.
    var color: Color? = nil
    var size: CGFloat = 24

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, canvas in
                draw(in: &context, size: canvas, time: time)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel("Loading")
        .accessibilityAddTraits(.updatesFrequently)
    }

    private func draw(in context: inout GraphicsContext, size canvas: CGSize, time: Double) {
        let ink = color ?? Color.progress
        // The original is drawn in a 120 box: peel radius 50, wedges out to 43, core 5.
        let unit = min(canvas.width, canvas.height) / 120
        let centre = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
        let spin = reduceMotion ? 0 : (time.truncatingRemainder(dividingBy: 8) / 8) * 2 * Double.pi

        context.translateBy(x: centre.x, y: centre.y)
        context.rotate(by: .radians(spin))

        let peel = Path(ellipseIn: CGRect(x: -50 * unit, y: -50 * unit, width: 100 * unit, height: 100 * unit))
        context.stroke(peel, with: .color(ink), lineWidth: max(1.5, 4 * unit))

        for index in 0..<8 {
            var wedge = context
            wedge.rotate(by: .degrees(Double(index) * 45))
            wedge.opacity = reduceMotion ? 0.8 : Self.glow(time: time, index: index)
            wedge.fill(Self.wedge(unit: unit), with: .color(ink))
        }

        let core = Path(ellipseIn: CGRect(x: -5 * unit, y: -5 * unit, width: 10 * unit, height: 10 * unit))
        context.fill(core, with: .color(color == nil ? Color.labelPrimary : ink))
    }

    /// 0.15 at rest, 1 at the top of the pulse, eased in and out; each wedge 0.2 s after the last.
    private static func glow(time: Double, index: Int) -> Double {
        let phase = ((time - Double(index) * 0.2) / 1.6).truncatingRemainder(dividingBy: 1)
        let t = phase < 0 ? phase + 1 : phase
        let up = t < 0.5 ? t * 2 : (1 - t) * 2
        let eased = up * up * (3 - 2 * up)
        return 0.15 + 0.85 * eased
    }

    /// One eighth of the slice, pointing up and to the right, with a sliver of gap each side.
    private static func wedge(unit: CGFloat) -> Path {
        var path = Path()
        let outer = 43 * unit
        let inner = 7 * unit
        let from = Angle.degrees(-90 + 3)
        let to = Angle.degrees(-45 - 3)
        path.addArc(center: .zero, radius: outer, startAngle: from, endAngle: to, clockwise: false)
        path.addArc(center: .zero, radius: inner, startAngle: to, endAngle: from, clockwise: true)
        path.closeSubpath()
        return path
    }
}

/// Makes every `ProgressView()` without a value the fruit loader, with its label beside
/// it; a `ProgressView(value:)` stays the system bar. Set once at the app's root.
struct FruitProgressStyle: ProgressViewStyle {
    @Environment(\.controlSize) private var controlSize

    private var side: CGFloat {
        switch controlSize {
        case .mini: return 14
        case .small: return 18
        case .large, .extraLarge: return 36
        default: return 24
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        if configuration.fractionCompleted == nil {
            if let label = configuration.label {
                VStack(spacing: Spacing.sm) {
                    FruitLoader(size: side)
                    label
                        .font(.footnote)
                        .foregroundStyle(Color.labelSecondary)
                }
                .accessibilityElement(children: .combine)
            } else {
                FruitLoader(size: side)
            }
        } else {
            ProgressView(configuration).progressViewStyle(.linear)
        }
    }
}

#Preview("Fruit loader") {
    VStack(spacing: Spacing.xl) {
        FruitLoader(size: 120)
        HStack(spacing: Spacing.lg) {
            ProgressView().controlSize(.mini)
            ProgressView().controlSize(.small)
            ProgressView()
            ProgressView().controlSize(.large)
        }
        ProgressView("Reading the photo…")
        ProgressView(value: 0.4)
    }
    .progressViewStyle(FruitProgressStyle())
    .padding(Spacing.xl)
}
