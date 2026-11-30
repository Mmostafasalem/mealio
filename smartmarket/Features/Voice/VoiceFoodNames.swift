import Foundation

// MARK: - The bundled food dictionary
//
// The hand-written lexicons hold each language's grammar and its commonest
// foods. This is the long tail: a few thousand food and dish names per
// language, each mapped to the English name the catalogue is searched with.
// It is built by `scripts/build-voice-food-names.py` from Open Food Facts
// taxonomies (ODbL, credited in Profile › Acknowledgements) and Wikidata labels
// (CC0); nothing in it is typed by hand. Stored as `Resources/VoiceFoodNames.json.zlib`
// (raw deflate) and read once, the first time a language needs it.
//
// Words are looked up three ways, in this order: as said (lowercased, accents
// folded the way the language's lexicon folds them), by stem (case endings,
// plurals, the Arabic article), and, in the tolerant reading only, by a stem a
// letter or two away (a misheard word).

nonisolated final class VoiceFoodNames: @unchecked Sendable {

    private struct File: Decodable {
        let en: [String]
        let names: [String: [String: String]]
    }

    /// One language's names, ready to look up.
    struct Table {
        let exact: [String: String]
        let stemmed: [String: String]
        /// One-word stems of five letters or more, by first letter, for misheard words.
        let fuzzy: [Character: [(stem: String, english: String)]]
        /// The longest name, in words (or in characters, for text written without spaces).
        let longest: Int
        /// Every name, for the segmenter (Chinese, Japanese).
        let words: Set<String>

        static let empty = Table(exact: [:], stemmed: [:], fuzzy: [:], longest: 0, words: [])
    }

    static let shared = VoiceFoodNames()

    private let lock = NSLock()
    private var file: File?
    private var loaded = false
    private var tables: [String: Table] = [:]
    private var english: Set<String>?

    /// Tests hand in their own small dictionary.
    init(names: [String: [String: String]]? = nil, english: [String] = []) {
        if let names {
            file = File(en: english, names: names)
            loaded = true
        }
    }

    private func read() -> File? {
        if loaded { return file }
        loaded = true
        guard let url = Bundle.main.url(forResource: "VoiceFoodNames.json", withExtension: "zlib"),
              let packed = try? Data(contentsOf: url),
              let data = try? (packed as NSData).decompressed(using: .zlib) as Data else { return nil }
        file = try? JSONDecoder().decode(File.self, from: data)
        return file
    }

    /// How many names the bundled file holds for a language (shown in Profile › Voice).
    func count(for language: VoiceLanguage) -> Int {
        lock.lock(); defer { lock.unlock() }
        if language == .english { return read()?.en.count ?? 0 }
        return read()?.names[language.rawValue]?.count ?? 0
    }

    /// English food names the catalogue answers to, as singular words ("chicken breast", "rice").
    var englishNames: Set<String> {
        lock.lock(); defer { lock.unlock() }
        if let english { return english }
        var names = Set<String>()
        for name in read()?.en ?? [] { names.insert(VoiceStemmer.stemPhrase(name, .english)) }
        english = names
        return names
    }

    func table(for language: VoiceLanguage, clean: (String) -> String) -> Table {
        lock.lock(); defer { lock.unlock() }
        if let table = tables[language.rawValue] { return table }
        guard let names = read()?.names[language.rawValue] else {
            tables[language.rawValue] = .empty
            return .empty
        }
        let spaceless = language == .chinese || language == .japanese
        var exact: [String: String] = [:]
        var stemmed: [String: String] = [:]
        var fuzzy: [Character: [(stem: String, english: String)]] = [:]
        var longest = 1
        // Sorted, so two names that fold to the same key always resolve the same way.
        for (name, english) in names.sorted(by: { $0.key < $1.key }) {
            let key = VoiceFoodNames.fold(name, clean: clean)
            guard !key.isEmpty else { continue }
            if exact[key] == nil { exact[key] = english }
            longest = max(longest, spaceless ? key.count : key.split(separator: " ").count)
            guard !spaceless else { continue }
            let stem = VoiceStemmer.stemPhrase(key, language)
            if stemmed[stem] == nil { stemmed[stem] = english }
            if !stem.contains(" "), stem.count >= 5, let first = stem.first {
                fuzzy[first, default: []].append((stem, english))
            }
        }
        let table = Table(exact: exact, stemmed: stemmed, fuzzy: fuzzy, longest: spaceless ? 1 : min(longest, 4),
                          words: spaceless ? Set(exact.keys) : [])
        tables[language.rawValue] = table
        return table
    }

    /// A dictionary name as the rule book's cleaned text would hold it.
    static func fold(_ name: String, clean: (String) -> String) -> String {
        clean(name.lowercased())
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: #"[^\p{L}\p{M}\p{Nd}' ]"#, with: " ", options: .regularExpression)
            .split(separator: " ").joined(separator: " ")
    }
}

extension VoiceFoodNames.Table {

    /// The English name for a run of words as said, or by stem.
    func english(for run: String, language: VoiceLanguage) -> String? {
        if let found = exact[run] { return found }
        guard !stemmed.isEmpty else { return nil }
        return stemmed[VoiceStemmer.stemPhrase(run, language)]
    }

    /// The name whose stem is a letter or two from a misheard word's.
    func nearest(to word: String, language: VoiceLanguage) -> String? {
        let stem = VoiceStemmer.stem(word, language)
        guard stem.count >= 5, let first = stem.first, let candidates = fuzzy[first] else { return nil }
        var best: (english: String, distance: Int)?
        for candidate in candidates where abs(candidate.stem.count - stem.count) <= 2 {
            // Another ending on the same stem is the nearest there can be.
            if candidate.stem == stem { return candidate.english }
            if let distance = VoiceSpelling.near(stem, candidate.stem), distance < best?.distance ?? .max {
                best = (candidate.english, distance)
            }
        }
        return best?.english
    }
}

// MARK: - Stems

/// Light stemming, enough for a word and a dictionary name to meet whatever
/// case, number or gender the word was said in. Not linguistics: it only has to
/// be the same for both sides. Text is already lowercased and folded.
nonisolated enum VoiceStemmer {

    static func stemPhrase(_ phrase: String, _ language: VoiceLanguage) -> String {
        phrase.split(separator: " ").map { stem(String($0), language) }.joined(separator: " ")
    }

    static func stem(_ word: String, _ language: VoiceLanguage) -> String {
        switch language {
        case .english: return english(word)
        case .german: return strip(word, ["ern", "en", "em", "er", "es", "e", "n", "s"], keep: 4)
        case .spanish: return strip(strip(word, ["es", "s"], keep: 3), ["o", "a", "e"], keep: 3)
        case .french: return strip(strip(word, ["aux", "s", "x"], keep: 3), ["e"], keep: 3)
        case .russian:
            return strip(word, ["иями", "ями", "ами", "ого", "его", "ому", "ему", "ыми", "ими", "ией", "ию", "ия", "ие", "ий",
                                "ах", "ях", "ов", "ев", "ей", "ой", "ый", "ая", "яя", "ое", "ее", "ые", "ую", "юю", "ам", "ям",
                                "ом", "ем", "ок", "а", "я", "о", "е", "ы", "и", "у", "ю", "ь", "й"], keep: 3)
        case .lithuanian:
            // Definite adjectives first ("saldžioji", "saldžiosios", "saldžiųjų"), then nouns.
            let definite = strip(word, ["iosiomis", "uosiuose", "aisiais", "iosioms", "iosiose", "iuosius", "iesiems", "iosios",
                                        "osiomis", "osioms", "osiose", "uosius", "ajame", "ojoje", "iuoju", "osios",
                                        "ajam", "ajai", "asis", "iuju", "ieji", "ioji", "iojo", "uoju", "oji", "ojo", "uju", "aji",
                                        "aja"], keep: 4)
            if definite != word { return definite }
            return strip(word, ["iuose", "iais", "iams", "uose", "omis", "emis", "imis", "umis", "ams", "oms", "ems", "ims",
                                "ais", "ose", "yse", "ese", "iai", "iui", "ius", "iu", "io", "ia", "ie", "as", "is", "ys",
                                "us", "os", "es", "ai", "ui", "a", "e", "i", "o", "u", "y"], keep: 3)
        case .arabic:
            var stem = word
            for prefix in ["وال", "بال", "لل", "ال", "و"] where stem.hasPrefix(prefix) && stem.count >= prefix.count + 3 {
                stem = String(stem.dropFirst(prefix.count))
                break
            }
            return strip(stem, ["تين", "ات", "ين", "ان", "ه", "ي", "ا"], keep: 3)
        case .chinese, .japanese: return word
        }
    }

    /// Plurals, as `IntentSearch.singular` reads them.
    private static func english(_ word: String) -> String {
        guard word.count >= 3, word.allSatisfy(\.isLetter) else { return word }
        if word.hasSuffix("ies"), word.count > 4 { return String(word.dropLast(3)) + "y" }
        if word.hasSuffix("oes"), word.count > 4 { return String(word.dropLast(2)) }
        if word.hasSuffix("es") {
            let stem = word.dropLast(2)
            if ["s", "x", "z", "ch", "sh"].contains(where: { stem.hasSuffix($0) }) { return String(stem) }
        }
        if word.hasSuffix("s"), !word.hasSuffix("ss"), !word.hasSuffix("us") { return String(word.dropLast()) }
        return word
    }

    /// Drops the first ending that leaves at least `keep` letters.
    private static func strip(_ word: String, _ endings: [String], keep: Int) -> String {
        for ending in endings where word.count >= ending.count + keep && word.hasSuffix(ending) {
            return String(word.dropLast(ending.count))
        }
        return word
    }
}
