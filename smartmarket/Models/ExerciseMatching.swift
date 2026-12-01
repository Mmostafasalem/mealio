import Foundation

// MARK: - Matching a written name to the catalogue

extension Exercise {
    /// The catalogue exercise a free-text name refers to: the same name ignoring case,
    /// or the same words ignoring hyphens and plurals ("Push ups" → "Push-up").
    static func closestMatch(name: String) -> Exercise? {
        if let exact = named(name) { return exact }
        let words = ExerciseText.matchWords(name)
        guard !words.isEmpty else { return nil }
        return byMatchWords[words.joined(separator: " ")]
    }

    private static let byMatchWords: [String: Exercise] = Dictionary(
        (catalog.map { ($0.name, $0) } + retiredByName).map { (ExerciseText.matchWords($0.0).joined(separator: " "), $0.1) },
        uniquingKeysWith: { first, _ in first })
}

extension ExerciseText {
    /// Words for matching: lowercased, apostrophes dropped ("Child's" → "childs"), hyphens
    /// split, plurals folded ("Lunges" → "lunge", "Push ups" → "push up", "childs" → "child");
    /// two-letter words and "-ss" words are kept.
    static func matchWords(_ text: String) -> [String] {
        let plain = text.replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "\u{2019}", with: "")
        return words(plain).map { word in
            guard word.count >= 3, word.hasSuffix("s"), !word.hasSuffix("ss") else { return word }
            return String(word.dropLast())
        }
    }

    /// `contains` for a phrase, folding the phrase's plurals the same way.
    static func containsFolded(_ words: [String], _ phrase: String) -> Bool {
        contains(words, matchWords(phrase).joined(separator: " "))
    }
}

