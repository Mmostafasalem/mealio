import SwiftUI
import UIKit

// MARK: - Exercise pictures (RepDB)
//
// RepDB's flat-style pictures, two per exercise (start and peak) or one for a hold. The backdrop
// has been made transparent and the clothes turned into grey shading with a mask beside them
// (`scripts/build-repdb-pictures.py`, plain image processing only, as RepDB's licence asks), so
// the clothes are tinted here with the appearance's accent: the top in the accent, the shorts a
// darker shade of it. All of them live in one file, `Resources/ExercisePictures.pack`.

/// Which picture of an exercise.
enum ExercisePictureFrame: String, CaseIterable, Sendable {
    case start, peak, main
}

/// Reads the pack once (memory-mapped) and decodes pictures on demand, keeping recent ones.
nonisolated final class ExercisePictures: @unchecked Sendable {
    static let shared = ExercisePictures()

    struct Picture: @unchecked Sendable {
        let base: UIImage
        let clothes: UIImage
    }

    private let data: Data?
    /// Exercise id -> frame -> (offset, length, mask offset, mask length) from the start of the blobs.
    private let index: [String: [String: [Int]]]
    private let blobStart: Int
    private let cache = NSCache<NSString, Box>()

    private final class Box { let picture: Picture; init(_ p: Picture) { picture = p } }

    init(url: URL? = Bundle.main.url(forResource: "ExercisePictures", withExtension: "pack")) {
        cache.countLimit = 80
        guard let url, let data = try? Data(contentsOf: url, options: .alwaysMapped), data.count > 8,
              data.prefix(4) == Data("NXP1".utf8) else {
            self.data = nil; index = [:]; blobStart = 0; return
        }
        let length = data.subdata(in: 4..<8).withUnsafeBytes { Int($0.loadUnaligned(as: UInt32.self).littleEndian) }
        let head = data.subdata(in: 8..<(8 + length))
        self.data = data
        index = (try? JSONDecoder().decode([String: [String: [Int]]].self, from: head)) ?? [:]
        blobStart = 8 + length
    }

    /// The frames this RepDB exercise has, in showing order: start then peak, or just main.
    func frames(for picture: String) -> [ExercisePictureFrame] {
        guard let frames = index[picture] else { return [] }
        return ExercisePictureFrame.allCases.filter { frames[$0.rawValue] != nil }
    }

    func has(_ picture: String) -> Bool { index[picture] != nil }

    /// The decoded picture, or nil when it isn't in the pack.
    func picture(_ picture: String, frame: ExercisePictureFrame) -> Picture? {
        let key = "\(picture)#\(frame.rawValue)" as NSString
        if let hit = cache.object(forKey: key) { return hit.picture }
        guard let data, let span = index[picture]?[frame.rawValue], span.count == 4 else { return nil }
        func image(_ offset: Int, _ length: Int) -> UIImage? {
            let start = blobStart + offset
            guard start >= 0, start + length <= data.count else { return nil }
            return UIImage(data: data.subdata(in: start..<(start + length)))
        }
        guard let base = image(span[0], span[1]), let clothes = image(span[2], span[3]) else { return nil }
        let made = Picture(base: base, clothes: clothes)
        cache.setObject(Box(made), forKey: key)
        return made
    }
}

/// The light card the pictures sit on (option B), in light and dark mode alike: the pictures
/// are drawn for a light ground, and a pale tile reads as a picture card on the dark sheet.
enum ExercisePictureColor {
    static let tile = Color(hex: "#F7F3F2")
}

/// One picture: the drawing with its clothes in the theme's accent.
struct ExercisePictureView: View {
    let picture: String
    let frame: ExercisePictureFrame

    var body: some View {
        if let p = ExercisePictures.shared.picture(picture, frame: frame) {
            ZStack {
                Image(uiImage: p.base).resizable().scaledToFit()
                // Multiplied over the grey shading: the top comes out in the accent, the
                // darker-shaded shorts in a darker version of it.
                Color.progress
                    .blendMode(.multiply)
                    .mask(Image(uiImage: p.clothes).resizable().scaledToFit())
            }
            .compositingGroup()
            .accessibilityHidden(true)
        } else {
            Color.clear
        }
    }
}

/// A picture on its light tile, for thumbnails and the start/finish panels.
struct ExercisePictureTile: View {
    let picture: String
    var frame: ExercisePictureFrame = .peak
    var cornerRadius: CGFloat = Radius.chip

    var body: some View {
        let frames = ExercisePictures.shared.frames(for: picture)
        let shown = frames.contains(frame) ? frame : (frames.last ?? frame)
        ExercisePictureView(picture: picture, frame: shown)
            .padding(4)
            .background(ExercisePictureColor.tile, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// The main demo: start and peak shown in turn, each held, with a quick change between them
/// (never long enough to see two bodies). Plays a few rounds when it appears and when Play is
/// tapped, then rests on the start. A hold has one picture and stays still.
struct ExercisePictureDemo: View {
    let picture: String
    var rounds: Int = 4
    var description: String = "Exercise demonstration"

    @State private var startedAt: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let holdStart = 1.1, holdPeak = 0.9, change = 0.12
    private var period: Double { Self.holdStart + Self.holdPeak + 2 * Self.change }
    private var frames: [ExercisePictureFrame] { ExercisePictures.shared.frames(for: picture) }
    private var moves: Bool { frames.count > 1 && !reduceMotion }
    private var isPlaying: Bool { startedAt != nil }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isPlaying)) { timeline in
                let elapsed = startedAt.map { timeline.date.timeIntervalSince($0) } ?? 0
                let done = elapsed >= period * Double(rounds)
                let peak = done || !moves ? 0 : Self.peakShare(elapsed.truncatingRemainder(dividingBy: period))
                ZStack {
                    ExercisePictureView(picture: picture, frame: frames.first ?? .main).opacity(1 - peak)
                    if moves, peak > 0.001 { ExercisePictureView(picture: picture, frame: .peak).opacity(peak) }
                }
                .padding(Spacing.md)
                .onChange(of: done) { _, finished in if finished { startedAt = nil } }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(description)
            .accessibilityAddTraits(.isImage)

            if moves {
                Button { play() } label: {
                    Label(isPlaying ? "Playing" : "Play", systemImage: isPlaying ? "waveform" : "play.fill")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(Color.white.opacity(0.9), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.black.opacity(0.08), lineWidth: 1))
                        .foregroundStyle(Color(hex: "#1C1C1E"))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(ScalePressStyle())
                .disabled(isPlaying)
                .opacity(isPlaying ? 0.6 : 1)
                .padding(.horizontal, Spacing.md)
                .padding(.bottom, Spacing.xs)
                .accessibilityLabel("Play the movement")
                .accessibilityIdentifier("exerciseDemo.play")
            }
        }
        .background(ExercisePictureColor.tile)
        .onAppear { play() }
        .animation(.snappyValue, value: isPlaying)
    }

    private func play() {
        guard moves else { return }
        startedAt = Date()
    }

    /// How much of the peak picture shows at this moment of a round: hold the start, change
    /// quickly, hold the peak, change back.
    static func peakShare(_ t: Double) -> Double {
        func ease(_ x: Double) -> Double { let x = min(max(x, 0), 1); return x * x * (3 - 2 * x) }
        if t < holdStart { return 0 }
        if t < holdStart + change { return ease((t - holdStart) / change) }
        if t < holdStart + change + holdPeak { return 1 }
        return 1 - ease((t - holdStart - change - holdPeak) / change)
    }
}

/// The credit RepDB's licence asks for, as a link, under every picture and in Acknowledgements.
struct RepDBCredit: View {
    var body: some View {
        Link(destination: ExerciseLibrary.link) {
            Label(ExerciseLibrary.credit, systemImage: "info.circle")
                .font(.caption2)
                .foregroundStyle(Color.labelSecondary)
                .multilineTextAlignment(.leading)
        }
        .accessibilityHint("Opens repdb.co")
        .accessibilityIdentifier("exercisePicture.credit")
    }
}
