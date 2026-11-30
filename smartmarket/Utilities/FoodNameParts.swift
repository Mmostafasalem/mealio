import Foundation

// MARK: - Food names in the app's language
//
// The food list (USDA and Nourlo recipe estimates, about 13,600 foods) has names made of parts
// joined by commas: "Chicken, broilers or fryers, breast, meat only, raw". Each part is translated
// once per language in `Resources/FoodNameParts.json` ({language: {part: translation}}, built by
// `scripts/localization/build_food_parts.py`), and a name is shown as its translated parts joined
// the way the language writes a list. A name with a part that has no translation stays English.
// Stored names never change: logs, stock and plans keep the English name.

nonisolated enum FoodNameParts {
    nonisolated(unsafe) private static var tables: [String: [String: String]] = [:]
    private static let lock = NSLock()

    private static func table(for language: VoiceLanguage) -> [String: String]? {
        let code = AppLocalization.localization(for: language)
        lock.lock(); defer { lock.unlock() }
        if let cached = tables[code] { return cached }
        guard let url = Bundle.main.url(forResource: "FoodNameParts", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let all = try? JSONDecoder().decode([String: [String: String]].self, from: data) else { return nil }
        tables = all
        return all[code]
    }

    nonisolated(unsafe) private static var reverse: (language: VoiceLanguage, words: [String: [String]])?

    /// English words for a word typed in the app's language ("vistiena" -> "chicken"), so the food
    /// list can be searched in it. Built once per language from the parts table: whole parts and
    /// single words, accents folded like the search index.
    static func englishOptions(for word: String, language: VoiceLanguage) -> [String] {
        guard language != .english, word.count >= 2 else { return [] }
        lock.lock()
        let cached = reverse?.language == language ? reverse?.words : nil
        lock.unlock()
        let map = cached ?? buildReverse(language)
        if let exact = map[word] { return exact }
        // An inflected form ("vistienos") finds the word it starts like.
        guard word.count >= 5 else { return [] }
        let stem = String(word.prefix(word.count - 2))
        return Array(map.filter { $0.key.hasPrefix(stem) }.flatMap(\.value).prefix(6))
    }

    private static func buildReverse(_ language: VoiceLanguage) -> [String: [String]] {
        var map: [String: [String]] = [:]
        func add(_ translated: String, _ english: String) {
            let t = NutritionSearchIndex.normalize(translated)
            let e = NutritionSearchIndex.normalize(english)
            guard !t.isEmpty, !e.isEmpty, t != e else { return }
            map[t, default: []].append(e)
            let words = t.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            if words.count > 1 { for w in words where w.count >= 3 { map[w, default: []].append(e) } }
        }
        for (english, translated) in table(for: language) ?? [:] { add(translated, english) }
        for key in Array(map.keys) { map[key] = Array(Set(map[key]!)).sorted() }
        lock.lock(); reverse = (language, map); lock.unlock()
        return map
    }

    /// How the language joins the parts of a name.
    static func separator(for language: VoiceLanguage) -> String {
        switch language {
        case .arabic: return "، "
        case .chinese: return "，"
        case .japanese: return "、"
        default: return ", "
        }
    }

    /// `name` in `language`, or nil when it isn't a food name every part of which is known.
    static func translate(_ name: String, language: VoiceLanguage) -> String? {
        guard language != .english, let table = table(for: language) else { return nil }
        if let whole = table[name] { return whole }
        guard name.contains(",") else { return nil }
        var out: [String] = []
        for part in name.split(separator: ",") {
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            guard let translated = table[trimmed] else { return nil }
            out.append(translated)
        }
        return out.joined(separator: separator(for: language))
    }
}

// MARK: - Meal names and ingredient lines

/// The plan's own text built from food names: "Chicken breast with brown rice & veg",
/// "Oats, banana & greek yogurt" and the ingredient line "Oats, raw · 78 g, Banana, raw · 156 g".
/// Shown in the app's language when every food in it is known; otherwise left as it is.
nonisolated enum MealText {
    /// One food name in the language: the table first (Shop foods), then the food list's parts.
    /// "brown rice" (lower case inside a meal name) is looked up as "Brown rice".
    static func food(_ name: String, language: VoiceLanguage) -> String? {
        let bundle = AppLocalization.bundle
        func table(_ key: String) -> String? {
            guard let bundle else { return nil }
            let found = bundle.localizedString(forKey: key, value: key, table: "Localizable")
            return found == key ? nil : found
        }
        if let found = table(name) ?? FoodNameParts.translate(name, language: language) { return found }
        guard let first = name.first, first.isLowercase else { return nil }
        let capitalised = first.uppercased() + name.dropFirst()
        guard let found = table(capitalised) ?? FoodNameParts.translate(capitalised, language: language) else { return nil }
        // Keep it lower case inside a sentence, except in German (nouns are capitalised).
        guard language != .german, let head = found.first else { return found }
        return head.lowercased() + found.dropFirst()
    }

    static func translate(_ text: String, language: VoiceLanguage) -> String? {
        guard language != .english else { return nil }
        if text.contains(" · ") { return ingredientLine(text, language: language) }
        if text.contains(" with ") || text.contains(" & ") { return mealName(text, language: language) }
        return nil
    }

    /// "Name · 78 g, Name · 156 g": names translated, amounts kept.
    private static func ingredientLine(_ text: String, language: VoiceLanguage) -> String? {
        let pieces = text.components(separatedBy: " · ")
        guard pieces.count >= 2 else { return nil }
        var items: [(String, String)] = []
        var name = pieces[0]
        for piece in pieces.dropFirst() {
            // "78 g, Next food name" or just "195 g" for the last.
            if let comma = piece.range(of: ", ") {
                items.append((name, String(piece[..<comma.lowerBound])))
                name = String(piece[comma.upperBound...])
            } else {
                items.append((name, piece))
                name = ""
            }
        }
        guard name.isEmpty else { return nil }
        var out: [String] = []
        for (food, amount) in items {
            guard let translated = self.food(food, language: language) else { return nil }
            out.append("\(translated) · \(amount)")
        }
        return out.joined(separator: FoodNameParts.separator(for: language))
    }

    /// "First with second & third" or "First, second & third".
    private static func mealName(_ text: String, language: VoiceLanguage) -> String? {
        let withWord = AppLocalization.translate(" with ", context: "meal")
        let andWord = AppLocalization.translate(" & ", context: "meal")
        let listComma = FoodNameParts.separator(for: language)
        var head = text
        var tail: String?
        if let range = text.range(of: " with ") {
            head = String(text[..<range.lowerBound])
            tail = String(text[range.upperBound...])
        }
        func list(_ part: String) -> String? {
            var names: [String] = []
            for chunk in part.components(separatedBy: " & ") {
                for name in chunk.components(separatedBy: ", ") {
                    guard let translated = food(name, language: language) else { return nil }
                    names.append(translated)
                }
            }
            guard names.count > 1, let last = names.last else { return names.first }
            return names.dropLast().joined(separator: listComma) + andWord + last
        }
        guard let first = list(head) else { return nil }
        guard let tail else { return first }
        guard let rest = list(tail) else { return nil }
        return first + withWord + rest
    }
}

