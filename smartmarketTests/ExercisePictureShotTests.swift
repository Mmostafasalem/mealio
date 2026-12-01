import XCTest
import SwiftUI
@testable import smartmarket

/// Writes the How to sheet's picture block (demo, start and finish, credit) for a few exercises,
/// in light and dark, to `NOURLO_PICTURE_SHOTS` (opt-in), for checking by eye.
@MainActor
final class ExercisePictureShotTests: XCTestCase {
    func testRenderPictureBlocks() throws {
        guard let path = ProcessInfo.processInfo.environment["NOURLO_PICTURE_SHOTS"] else { return }
        let folder = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let ids = (ProcessInfo.processInfo.environment["NOURLO_PICTURE_IDS"] ?? "back-squat,push-up,bench-press,bicep-curl,plank,kettlebell-swing")
            .split(separator: ",").map(String.init)
        for id in ids {
            let exercise = try XCTUnwrap(Exercise.catalog.first { $0.id == id }, id)
            let picture = try XCTUnwrap(exercise.picture, id)
            for dark in [false, true] {
                for theme in [AppTheme.pink, .ocean] {
                    ThemeStore.shared.theme = theme
                    let block = VStack(alignment: .leading, spacing: 12) {
                        Text(exercise.name).font(.title2.weight(.bold)).foregroundStyle(Color.labelPrimary)
                        ExercisePictureView(picture: picture, frame: ExercisePictures.shared.frames(for: picture).first ?? .main)
                            .padding(16)
                            .frame(maxWidth: .infinity).frame(height: 300)
                            .background(ExercisePictureColor.tile, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        if ExercisePictures.shared.frames(for: picture).count > 1 {
                            HStack(spacing: 8) {
                                ForEach([ExercisePictureFrame.start, .peak], id: \.self) { frame in
                                    VStack(spacing: 4) {
                                        ExercisePictureView(picture: picture, frame: frame).aspectRatio(1, contentMode: .fit)
                                            .padding(8).frame(maxWidth: .infinity)
                                            .background(ExercisePictureColor.tile, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                        Text(frame == .start ? "1. Start" : "2. Finish").font(.footnote.weight(.semibold)).foregroundStyle(Color.labelPrimary)
                                    }
                                }
                            }
                        }
                        RepDBCredit()
                        Text(exercise.muscles).font(.footnote).foregroundStyle(Color.labelSecondary)
                    }
                    .padding(20)
                    .frame(width: 390)
                    .background(Color.surfaceGrouped)
                    .environment(\.colorScheme, dark ? .dark : .light)
                    let renderer = ImageRenderer(content: block)
                    renderer.scale = 2
                    let data = try XCTUnwrap(renderer.uiImage?.pngData())
                    try data.write(to: folder.appendingPathComponent("\(id)-\(theme.rawValue)-\(dark ? "dark" : "light").png"))
                }
            }
        }
        ThemeStore.shared.theme = .pink
    }
}
