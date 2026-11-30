import SwiftUI

/// The trailing number of a list row: the value on one line with its basis under it
/// ("448 kcal" over "per serving"), right-aligned and never wrapped, so every row's
/// figure ends on the same edge and the row's name gets the rest of the width.
struct TrailingFigure: View {
    let value: String
    var caption: String? = nil
    var emphasized = true

    var body: some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(value)
                .font(emphasized ? .subheadline.weight(.semibold) : .subheadline)
                .monospacedDigit()
                .foregroundStyle(Color.labelPrimary)
            if let caption {
                Text(caption)
                    .font(.caption2)
                    .foregroundStyle(Color.labelSecondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .multilineTextAlignment(.trailing)
        .fixedSize(horizontal: true, vertical: false)
        .layoutPriority(2)
    }
}

extension View {
    /// The leading text of a list row that has a figure at its end: up to two lines,
    /// then truncated, and it gives way to the figure rather than pushing it.
    func rowTitle(lines: Int = 2) -> some View {
        self.lineLimit(lines)
            .truncationMode(.tail)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension View {
    /// For a button pinned over scrolling content (`safeAreaInset(edge: .bottom)`):
    /// a short fade into the page colour behind it, so whatever scrolls under the button
    /// fades out instead of showing cut in half right against it.
    func pinnedActionBackdrop(_ color: Color = Color.surfaceGrouped) -> some View {
        padding(.top, 20)
            .background(alignment: .top) {
                LinearGradient(stops: [.init(color: color.opacity(0), location: 0),
                                       .init(color: color, location: 0.45)],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea(edges: .bottom)
                    .allowsHitTesting(false)
            }
    }
}
