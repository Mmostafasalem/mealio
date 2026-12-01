import XCTest
@testable import smartmarket

/// The RepDB library: every exercise is complete and pictured, ours keep their ids and names,
/// and names written with RepDB's wording find our exercises.
@MainActor
final class ExerciseLibraryTests: XCTestCase {
    func testLibraryIsAddedAfterOurExercises() {
        // Ours that RepDB draws exactly (the rest are retired and replaced: `RetiredExercises`).
        let ours = Exercise.curated.filter { RetiredExercises.replacement[$0.id] == nil }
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
            // RepDB pictures only: no drawn or posed demos.
            let pictured = exercise.picture.map { ExercisePictures.shared.has($0) } ?? false
            XCTAssertTrue(pictured, "\(exercise.id) has no RepDB picture")
        }
        // The library fills the muscle groups, not just one.
        let groups = Dictionary(grouping: Exercise.catalog.filter(\.fromLibrary), by: \.muscleGroup)
        XCTAssertGreaterThanOrEqual(groups.count, 12)
    }

    func testOurIdsAndNamesStillResolve() {
        // Saved workouts, history and programmes refer to ours by name and id.
        for (id, name) in [("back-squat", "Back squat"), ("push-up", "Push-up"), ("plank", "Plank"),
                           ("bicep-curl", "Biceps curl"), ("sled-push", "Sled push")] {
            XCTAssertEqual(Exercise.named(name)?.id, id, name)
            XCTAssertNotNil(Exercise.catalog.first { $0.id == id }, id)
        }
        // A retired one (no RepDB picture) finds the RepDB exercise that replaced it, by name and by id.
        XCTAssertEqual(Exercise.named("The hundred")?.id, "hollow-body-hold")
        XCTAssertEqual(Exercise.withID("pilates-hundred")?.id, "hollow-body-hold")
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

// MARK: - RepDB only

/// Train shows RepDB's exercises and pictures only (owner, 29 Nov 2026): every catalogue entry
/// has pictures, and every retired exercise of ours points at one that does.
final class RepDBOnlyTests: XCTestCase {
    func testEveryCatalogueExerciseHasRepDBPictures() {
        let missing = Exercise.catalog.filter { exercise in
            guard let picture = exercise.picture else { return true }
            return !ExercisePictures.shared.has(picture)
        }
        XCTAssertEqual(missing.map(\.id), [], "exercises without a RepDB picture")
    }

    func testEveryRetiredExerciseHasAPicturedReplacement() {
        let pictured = Set(Exercise.catalog.map(\.id))
        for old in Exercise.curated where !pictured.contains(old.id) {
            let replacement = Exercise.withID(old.id)
            XCTAssertNotNil(replacement?.picture, "\(old.id) has no RepDB replacement")
            XCTAssertEqual(Exercise.named(old.name)?.id, replacement?.id, old.name)
        }
    }

    func testProgrammesAndBuiltWorkoutsUsePicturedExercisesOnly() {
        for program in WorkoutProgram.all {
            for index in program.days.indices {
                for step in program.workout(day: index).exercises {
                    XCTAssertNotNil(Exercise.named(step.name)?.picture, "\(program.name): \(step.name)")
                }
            }
        }
    }

    func testARetiredStepInASavedWorkoutShowsItsReplacement() {
        let step = WorkoutExercise(name: "The hundred", sets: 1, reps: "100 arm beats", minutes: 0, restSeconds: 0, note: "")
        let guide = ExerciseGuide(step: step)
        XCTAssertEqual(guide.name, Exercise.withID("pilates-hundred")?.name)
        XCTAssertNotNil(guide.picture)
    }
}
