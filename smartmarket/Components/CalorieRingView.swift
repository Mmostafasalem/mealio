import SwiftUI

struct CalorieRingView: View {

    let consumed: Int
    let goal: Int
    var size: CGFloat = 160
    /// Compact form: a thinner ring that fills its frame, with the percentage inside.
    var showsPercent = false

    private var lineWidth: CGFloat { showsPercent ? (size < 70 ? 6 : 10) : 12 }
    private var diameter: CGFloat { showsPercent ? size - lineWidth : size - 18 }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animatedProgress: Double = 0

    private var rawFraction: Double {
        guard goal > 0 else { return 0 }
        return Double(consumed) / Double(goal)
    }

    var body: some View {
        ZStack {
            // Background track
            Circle()
                .stroke(Color.surfaceSecondary, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .frame(width: diameter, height: diameter)

            ProgressArc(progress: animatedProgress)
                .stroke(Color.dullPink, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .frame(width: diameter, height: diameter)

            if showsPercent {
                Text(String(localized: "\(Int((rawFraction * 100).rounded()))%", bundle: .app))
                    .font(.system(size: size * 0.24, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.labelPrimary)
                    .monospacedDigit()
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .padding(.horizontal, lineWidth + 3)
                    .contentTransition(.numericText())
            } else {
            // Center text
            VStack(spacing: 2) {
                Text("\(consumed)" as String)
                    .font(.system(size: size * 0.21, weight: .bold, design: .default))
                    .foregroundStyle(Color.labelPrimary)
                    .monospacedDigit()
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .contentTransition(.numericText())
                Text(String(localized: "/ \((goal).formatted()) kcal", bundle: .app))
                    .monospacedDigit()
                    .font(.system(size: size * 0.085, weight: .medium, design: .default))
                    .foregroundStyle(Color.labelSecondary)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
            }
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            withAnimation(reduceMotion ? .none : .smoothCard) {
                animatedProgress = rawFraction
            }
        }
        .onChange(of: consumed) { _, _ in
            withAnimation(reduceMotion ? .none : .snappyValue) { animatedProgress = rawFraction }
        }
        .onChange(of: goal) { _, _ in
            withAnimation(reduceMotion ? .none : .snappyValue) { animatedProgress = rawFraction }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Consumed \(consumed) of \(goal) calories", bundle: .app))
        .accessibilityValue(String(localized: "\(Int(rawFraction * 100)) percent", bundle: .app))
    }
}

// MARK: - Animatable arc shape

private struct ProgressArc: Shape {

    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addArc(
            center:     CGPoint(x: rect.midX, y: rect.midY),
            radius:     rect.width / 2,
            startAngle: .degrees(-90),
            endAngle:   .degrees(-90 + 360 * min(max(progress, 0), 1.0)),
            clockwise:  false
        )
        return path
    }
}

#Preview {
    HStack(spacing: 24) {
        CalorieRingView(consumed: 1200, goal: 2000)
        CalorieRingView(consumed: 1850, goal: 2000)
        CalorieRingView(consumed: 2300, goal: 2000)
    }
    .padding()
}
