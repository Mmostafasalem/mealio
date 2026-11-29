import XCTest
@testable import smartmarket

/// The RepDB library: every exercise is complete and pictured, ours keep their ids and names,
/// and names written with RepDB's wording find our exercises.
@MainActor
final class ExerciseLibraryTests: XCTestCase {
    func testLibraryIsAddedAfterOurExercises() {
        let ours = Exercise.curated
        XCTAssertGreaterThan(Exercise.catalog.count, ours.count + 400, "the RepDB library should be in the catalogue")
        // Ours come first, unchanged apart from the picture.
        for (a, b) in zip(ours, Exercise.catalog.prefix(ours.count)) {
            XCTAssertEqual(a.id, b.id); XCTAssertEqual(a.name, b.name); XCTAssertEqual(a.howTo, b.howTo)
            XCTAssertFalse(b.fromLibrary)
        }
        XCTAssertTrue(Exercise.catalog.dropFirst(ours.count).allSatisfy(\.fromLibrary))
    }

    func testIdsAndNamesAreUnique() {
        XCTAssertEqual(Set(Exercise.catalog.map(\.id)).count, Exercise.catalog.count)
        XCTAssertEqual(Set(Exercise.catalog.map { $0.name.lowercased() }).count, Exercise.catalog.count)
    }

    func testEveryLibraryExerciseIsComplete() {
        for exercise in Exercise.catalog where exercise.fromLibrary {
            XCTAssertFalse(exercise.name.isEmpty, exercise.id)
            XCTAssertFalse(exercise.muscles.isEmpty, exercise.id)
            XCTAssertFalse(exercise.equipment.isEmpty, exercise.id)
            XCTAssertFalse(exercise.howTo.isEmpty, exercise.id)
            XCTAssertFalse(exercise.prescription.isEmpty, exercise.id)
            XCTAssertNotNil(exercise.picture, exercise.id)
        }
    }

    func testEveryPictureIsInThePackWithStartAndPeakOrOneHold() throws {
        let pictures = ExercisePictures.shared
        let pictured = Exercise.catalog.compactMap(\.picture)
        XCTAssertGreaterThan(pictured.count, 650)
        for picture in Set(pictured) {
            let frames = pictures.frames(for: picture)
            XCTAssertTrue(frames == [.start, .peak] || frames == [.main], "\(picture): \(frames)")
        }
        // A few decode, with their clothes mask.
        for picture in ["squat", "push-up", "plank", "bicep-curl"] {
            for frame in pictures.frames(for: picture) {
                let p = try XCTUnwrap(pictures.picture(picture, frame: frame), "\(picture) \(frame)")
                XCTAssertGreaterThan(p.base.size.width, 300)
                XCTAssertEqual(p.base.size, p.clothes.size)
            }
        }
    }

    func testEveryExerciseIsFiledInAGroupAndHasADemo() {
        for exercise in Exercise.catalog {
            _ = exercise.muscleGroup
            let drawn = ExerciseDrawings.shared.drawing(forExercise: exercise.id) != nil
            let pictured = exercise.picture.map { ExercisePictures.shared.has($0) } ?? false
            XCTAssertTrue(pictured || drawn || exercise.motion != nil, "\(exercise.id) has no demo")
        }
        // The library fills the muscle groups, not just one.
        let groups = Dictionary(grouping: Exercise.catalog.filter(\.fromLibrary), by: \.muscleGroup)
        XCTAssertGreaterThanOrEqual(groups.count, 12)
    }

    func testOurIdsAndNamesStillResolve() {
        // Saved workouts, history and programmes refer to ours by name and id.
        for (id, name) in [("back-squat", "Back squat"), ("push-up", "Push-up"), ("plank", "Plank"),
                           ("bicep-curl", "Biceps curl"), ("pilates-hundred", "The hundred"), ("sled-push", "Sled push")] {
            XCTAssertEqual(Exercise.named(name)?.id, id, name)
            XCTAssertNotNil(Exercise.catalog.first { $0.id == id }, id)
        }
    }

    func testRepDBNamesFindOurExercises() {
        // A workout written with RepDB's wording finds our entry, not a duplicate.
        XCTAssertEqual(Exercise.named("Push-Up")?.id, "push-up")
        XCTAssertEqual(Exercise.named("Burpees")?.id, "burpee")
        XCTAssertEqual(Exercise.named("Barbell Back Squat")?.id, "back-squat")
        XCTAssertEqual(Exercise.named("dumbbell bicep curl")?.id, "bicep-curl")
        XCTAssertEqual(Exercise.named("Barbell Overhead Press")?.id, "overhead-press")
        XCTAssertEqual(Exercise.closestMatch(name: "mountain climbers")?.id, "mountain-climber")
    }

    func testPicturedExercisesShowTheirPictureInTheGuide() {
        let squat = Exercise.catalog.first { $0.id == "back-squat" }!
        XCTAssertEqual(ExerciseGuide(exercise: squat).picture, "squat")
        let step = WorkoutExercise(name: "Back squat", sets: 3, reps: "8", minutes: 0, restSeconds: 90, note: "")
        XCTAssertEqual(ExerciseGuide(step: step).picture, "squat")
    }

    func testTheBuilderUsesOnlyOurExercises() {
        for kind in ExerciseKind.allCases {
            for level in ExerciseLevel.allCases {
                XCTAssertFalse(WorkoutBuilder.pool(kind: kind, level: level).contains(where: \.fromLibrary))
            }
        }
    }

    /// Start and peak change quickly: two bodies are never both clearly visible for long.
    func testTheDemoChangesPicturesQuickly() {
        var mixed = 0.0
        let step = 0.005
        var t = 0.0
        let period = ExercisePictureDemo.holdStart + ExercisePictureDemo.holdPeak + 2 * ExercisePictureDemo.change
        while t < period {
            let share = ExercisePictureDemo.peakShare(t)
            if share > 0.2 && share < 0.8 { mixed += step }
            t += step
        }
        XCTAssertLessThan(mixed, 0.2, "both pictures were visible for \(mixed) s a round")
        XCTAssertEqual(ExercisePictureDemo.peakShare(0.5), 0)
        XCTAssertEqual(ExercisePictureDemo.peakShare(ExercisePictureDemo.holdStart + ExercisePictureDemo.change + 0.3), 1)
    }
}
