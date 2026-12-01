import Foundation

// MARK: - Exercise library (RepDB)
//
// The catalogue is the app's own exercises (`Exercise.curated`) plus the rest of RepDB's free
// exercise library, read from `Resources/ExerciseLibrary.json` (built by
// `scripts/build-exercise-library.py`). Our exercises keep their ids, names and text, so saved
// workouts, history, programmes, voice commands and Siri keep finding them; the ones RepDB draws
// exactly get its pictures (`picture`). RepDB's licence asks for the credit "Exercise data by
// RepDB (repdb.co)" wherever its data or pictures are shown (`RepDBCredit`).

enum ExerciseLibrary {
    private struct File: Decodable {
        let pictures: [String: String]
        /// RepDB's names (lowercased) for our pictured exercises -> our id.
        let aliases: [String: String]
        let exercises: [Entry]
    }

    private struct Entry: Decodable {
        let id, name, kind: String
        let focus: String?
        let muscles, equipment, level, prescription, howTo, picture: String
    }

    /// The credit RepDB's licence asks for, and where it links.
    static let credit = "Exercise data by RepDB (repdb.co)"
    static let link = URL(string: "https://repdb.co")!

    /// The library file, read once.
    private static let file: File? = Bundle.main.url(forResource: "ExerciseLibrary", withExtension: "json")
        .flatMap { try? Data(contentsOf: $0) }
        .flatMap { try? JSONDecoder().decode(File.self, from: $0) }

    /// Our exercise RepDB calls by this name ("push-up", "burpees"), by id; nil when none.
    static func ourID(forRepDBName name: String) -> String? {
        file?.aliases[name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()]
    }

    /// Our exercises that RepDB draws (with its pictures) followed by the rest of the library: every entry has pictures.
    static func catalog(curated: [Exercise]) -> [Exercise] {
        guard let file else { return curated }
        // Only the ones RepDB draws exactly; the rest are retired (`RetiredExercises`).
        let ours = curated.compactMap { exercise -> Exercise? in
            guard let picture = file.pictures[exercise.id] else { return nil }
            var pictured = exercise
            pictured.picture = picture
            return pictured
        }
        let taken = Set(curated.map(\.id))
        let added = file.exercises.compactMap { entry -> Exercise? in
            guard !taken.contains(entry.id), let kind = ExerciseKind(rawValue: entry.kind),
                  let level = ExerciseLevel(rawValue: entry.level) else { return nil }
            return Exercise(id: entry.id, name: entry.name, kind: kind, focus: entry.focus.flatMap(ExerciseFocus.init(rawValue:)),
                            muscles: entry.muscles, equipment: entry.equipment, level: level,
                            prescription: entry.prescription, howTo: entry.howTo,
                            picture: entry.picture, fromLibrary: true)
        }
        return ours + added
    }
}
