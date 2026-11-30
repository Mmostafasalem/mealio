import Foundation

// MARK: - Words for the newer commands
//
// Removing things, My Stock, undo and corrections, questions answered on the
// phone, water, weight, reminders, named training days, recipes, and several
// commands in one sentence. Like the rest of a `VoiceLexicon`, these are plain
// regular expressions over the cleaned, lowercased text; the first capture
// group is what the command is about. For Chinese and Japanese they are written
// over the text without spaces ("还剩多少蛋白质"), and whatever they capture is
// cut into words again before it is read.

struct VoiceIntentWords {

    struct Focus {
        let focus: VoiceWorkoutFocus
        /// Words that name it when a workout is being asked for ("legs"; stems end in `*`).
        var words: Set<String> = []
        /// Phrases that ask for it by themselves ("leg day").
        var phrases: [String] = []
    }

    /// Said to start talking ("um", "no", "well").
    var interjections: Set<String> = []

    var undo: [String] = []
    /// "make that (3)", "it was (200 grams)".
    var amend: [String] = []

    var questions: [(question: VoiceQuestion, patterns: [String])] = []
    /// "what's for dinner": the meal is read from the phrase.
    var planned: [String] = []

    /// "i weigh (82 kilos)".
    var weight: [String] = []
    var poundWords = "lbs|lb|pounds|pound"
    /// Other body-weight units, as a regex and what one is in kilograms ("斤": 0.5).
    var weightUnits: [(pattern: String, kilograms: Double)] = []
    /// English food names that are plain water.
    var waterNames: Set<String> = ["water", "tap water", "mineral water", "still water", "sparkling water", "bottled water"]

    var removeFromCart: [String] = []
    var removeFromChecklist: [String] = []
    var removeFromStock: [String] = []
    var stockAdd: [String] = []

    var regenerate: [String] = []
    var recipe: [String] = []

    /// Marks a reminder ("remind me"); the time is read by `clock`.
    var reminder: [String] = []
    /// A time of day: capture 1 is the hour, 2 the minutes (optional).
    var clock: [String] = []
    /// "half past (7)" (offset 0), "halb (8)" (offset -1): capture 1 is the hour named.
    var halfClock: [(pattern: String, offset: Int)] = []
    /// Whole words that are a time: minutes after midnight ("noon": 720).
    var clockWords: [String: Int] = [:]
    var pm = ""
    var am = ""

    var focus: [Focus] = []
    /// "start a run": an activity word and a workout verb are enough.
    var activityAlone = true

    /// Screens added since the hand lexicons were written.
    var screens: [(screen: VoiceScreen, names: Set<String>)] = []
    /// Whole phrases that mean a screen ("what can i cook").
    var phraseScreens: [(screen: VoiceScreen, patterns: [String])] = []

    /// A question or small talk: handed to Ask Nourlo.
    var chat: [String] = []
    /// What joins two commands: " and ", " then ", a comma.
    var joiners = ""

    /// Dishes whose names hold a separator word ("mac and cheese").
    var compounds: [String] = []
    /// Words that tie two food words into one name ("de" in "sopa de pollo").
    var connectors: Set<String> = []
    /// Describing words come before the food ("grilled chicken"); false for "pollo asado".
    var describersLead = true
    /// "big", "small", "large" before a unit.
    var sizeWords: Set<String> = []
    /// Times of day that name the meal.
    var timeSlots: [(slot: MealSlot, phrases: [String])] = []
    /// Times that say nothing about the meal ("yesterday", "just now").
    var timeNoise: [String] = []
    /// A unit said as two of it ("كوبين").
    var dualUnits: [String: VoiceUnit] = [:]
    /// Words the segmenter must know (Chinese, Japanese): the ones the food rules meet.
    var vocabulary: [String] = []

    // Additions to the hand-written lexicon (merged in `VoiceLexicon.all`), so each
    // language's newer words sit in one file.
    var fillers: [String] = []
    var foodVerbs: [String] = []
    /// Verbs that close a food phrase or stand inside it ("gegessen", "食べた").
    var closingVerbs: [String] = []
    /// A regex alternation of more words that separate foods ("mit|dazu").
    var separators = ""
    var amountRewrites: [(String, String)] = []
    var units: [String: VoiceUnit] = [:]
    var oneArticles: Set<String> = []
    var leadingNoise: Set<String> = []
    var trailingNoise: Set<String> = []
    /// Foods the hand lexicon lacks; looked up before it.
    var foods: [VoiceTranslation] = []
    var exercises: [VoiceTranslation] = []
    var exercisePatterns: [String] = []
    var meals: [(slot: MealSlot, names: [String])] = []
    var workoutNouns: Set<String> = []
    var workoutVerbs: Set<String> = []
    var workoutKinds: [(kind: ExerciseKind, words: Set<String>)] = []
    var cartPatterns: [String] = []
    var checklistPatterns: [String] = []
    var openPatterns: [String] = []
    var screenNoise: Set<String> = []
    var halfHourPhrases: [String] = []
    /// "a quarter of an hour": phrases worth 15 minutes.
    var quarterHourPhrases: [String] = []
    var calorieCues: [String] = []
    var exerciseNoise: Set<String> = []
    /// Words are run together ("Thunfischsandwich"): an unknown word is tried as two known ones.
    var joinsWords = false
    /// The verb closes the sentence (Japanese), so a closing verb makes a clause a command of its own.
    var verbLast = false
    /// A unit worth a fixed amount of another ("斤": 500 g).
    var scaledUnits: [String: (unit: VoiceUnit, count: Double)] = [:]
    /// The word for "with" between a dish and what is in it ("sumuštinis su sūriu"):
    /// a sandwich, soup or stew said that way is one food ("cheese sandwich").
    var withWords: Set<String> = []
    /// The word for a piece is the one said for a slice of pizza or cake ("кусок", "块", "切れ").
    var piecesAreSlices = false
    /// Words that make an amount count once for each of the foods counted before
    /// it: "two burgers, each with a tablespoon of mayo" is two tablespoons.
    /// Regexes over whole words (Chinese and Japanese: over the cut words, with
    /// their own edges), tried in order, so a longer phrase goes before a shorter one.
    var eachWords: [String] = []
    /// Words that say an amount is for all of them together ("in total"):
    /// dropped, and the amount stays as said. Regexes, as `eachWords`.
    var totalWords: [String] = []
    /// Words besides `withWords` that tie what follows to the food before it
    /// ("topped with", "加"), so "… with a tablespoon of mayo each" is per food.
    var attachWords: Set<String> = []

    static func words(for language: VoiceLanguage) -> VoiceIntentWords {
        switch language {
        case .english: return .english
        case .german: return .german
        case .spanish: return .spanish
        case .french: return .french
        case .russian: return .russian
        case .lithuanian: return .lithuanian
        case .arabic: return .arabic
        case .chinese: return .chinese
        case .japanese: return .japanese
        }
    }
}

// MARK: - Reading them

extension VoiceRuleBook {

    /// The text a pattern is matched against: as cleaned, or without spaces for
    /// languages written that way.
    private static func surface(_ text: String, _ lexicon: VoiceLexicon) -> String {
        guard lexicon.segmenter != nil else { return text }
        // The whole sentence is read as it was written; a part of it, from its words.
        if text == lexicon.spokenWords, let whole = lexicon.spokenWhole { return whole }
        return text.replacingOccurrences(of: " ", with: "")
    }

    private static func found(_ patterns: [String], in text: String, _ lexicon: VoiceLexicon) -> Bool {
        let text = surface(text, lexicon)
        return patterns.contains { text.range(of: $0, options: .regularExpression) != nil }
    }

    /// The first capture of the first pattern that matches, cut into words again where needed.
    private static func captured(_ patterns: [String], in text: String, _ lexicon: VoiceLexicon) -> String? {
        let whole = surface(text, lexicon)
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: whole, range: NSRange(whole.startIndex..., in: whole)),
                  match.numberOfRanges > 1, let range = Range(match.range(at: 1), in: whole) else { continue }
            let value = whole[range].trimmingCharacters(in: .whitespaces)
            guard !value.isEmpty else { continue }
            return lexicon.segmenter == nil ? value : normalize(value, lexicon)
        }
        return nil
    }

    // MARK: Undo and corrections

    static func isUndo(_ text: String, _ lexicon: VoiceLexicon) -> Bool {
        found(lexicon.intents.undo, in: text, lexicon) || found(lexicon.intents.undo, in: withoutPauses(text, lexicon), lexicon)
    }

    /// "no, make that three" is said with a pause the speech model writes as a
    /// comma, which the cleaned text keeps as a word of its own; corrections and
    /// undo read the sentence without it.
    private static func withoutPauses(_ text: String, _ lexicon: VoiceLexicon) -> String {
        guard lexicon.segmenter == nil else { return text }
        return text.split(separator: " ").filter { !$0.allSatisfy { ",;:،؛".contains($0) } }.joined(separator: " ")
    }

    /// "no make that three" → 3; "actually it was 200 grams" → 200 g.
    static func amendment(_ text: String, _ lexicon: VoiceLexicon) -> VoiceCommand? {
        let text = withoutPauses(text, lexicon)
        guard let said = captured(lexicon.intents.amend, in: text, lexicon), let amount = amount(in: said, lexicon) else { return nil }
        return .changeLastAmount(quantity: amount.quantity, unit: amount.unit)
    }

    /// A bare amount: "3", "200 g", "a cup and a half".
    static func amount(in text: String, _ lexicon: VoiceLexicon) -> (quantity: Double, unit: VoiceUnit?)? {
        // Read as the amount of a nameless food, so every unit and number rule applies.
        guard let phrase = foodPhrases(text + " x", lexicon, translated: false).first, let quantity = phrase.quantity,
              phrase.name == "x" else {
            // "three", with nothing after it.
            let numbered = numberWordsToDigits(text, lexicon).split(separator: " ")
            guard numbered.count == 1, let value = Double(numbered[0]) else { return nil }
            return (value, nil)
        }
        return (quantity, phrase.unit)
    }

    // MARK: Questions

    static func question(_ text: String, _ lexicon: VoiceLexicon) -> VoiceQuestion? {
        for entry in lexicon.intents.questions where found(entry.patterns, in: text, lexicon) {
            return entry.question
        }
        if found(lexicon.intents.planned, in: text, lexicon) {
            // The meal, or a time of day that names it ("what are we eating tonight").
            let slot = lexicon.meals.first { meal in meal.names.contains { text.range(of: $0, options: .regularExpression) != nil } }?.slot
                ?? lexicon.intents.timeSlots.first { $0.phrases.contains { wholeWords($0, in: text) != nil } }?.slot
            return .planned(slot)
        }
        return nil
    }

    static func isChat(_ text: String, _ lexicon: VoiceLexicon) -> Bool {
        found(lexicon.intents.chat, in: text, lexicon)
    }

    // MARK: Weight and water

    /// "i weigh 82 kilos" → 82; "180 pounds" → 81.6.
    static func weight(_ text: String, _ lexicon: VoiceLexicon) -> VoiceCommand? {
        guard let said = captured(lexicon.intents.weight, in: text, lexicon) else { return nil }
        var numbered = numberWordsToDigits(said, lexicon)
        for (pattern, replacement) in lexicon.amountRewrites + VoiceLexicon.fractionRewrites {
            numbered = numbered.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        // "68 kilos 5", "68 5": the tenths said after the kilos.
        numbered = numbered.replacingOccurrences(of: #"^(\d{2,3}) (?:\p{L}+ )?(\d)$"#, with: "$1.$2", options: .regularExpression)
        guard let number = numbered.range(of: #"\d+(?:\.\d+)?"#, options: .regularExpression), var value = Double(numbered[number]) else { return nil }
        if numbered.range(of: #"(?:^| |\d)(?:"# + lexicon.intents.poundWords + #")(?= |$)"#, options: .regularExpression) != nil {
            value *= 0.45359237
        } else if let unit = lexicon.intents.weightUnits.first(where: { numbered.range(of: $0.pattern, options: .regularExpression) != nil }) {
            value *= unit.kilograms
        }
        guard value >= 20, value <= 400 else { return nil }
        return .logWeight(kilograms: (value * 10).rounded() / 10)
    }

    /// A food log that is nothing but water is water drunk, in millilitres.
    static func water(_ command: VoiceCommand, _ lexicon: VoiceLexicon) -> VoiceCommand? {
        guard case .logFood(let items, _) = command, !items.isEmpty,
              items.allSatisfy({ lexicon.intents.waterNames.contains($0.name) }) else { return nil }
        let total = items.reduce(0.0) { $0 + millilitres($1) }
        guard total > 0, total <= 10_000 else { return nil }
        return .logWater(millilitres: total)
    }

    static func millilitres(_ phrase: VoiceFoodPhrase) -> Double {
        let count = phrase.quantity ?? 1
        switch phrase.unit {
        case .millilitre?, .gram?: return count
        case .litre?, .kilogram?: return count * 1000
        case .cup?: return count * 240
        case .bottle?: return count * 500
        case .can?: return count * 330
        case .tablespoon?: return count * 15
        case .teaspoon?: return count * 5
        case .ounce?: return count * 29.6
        default: return count * 250        // a glass, or a plain count of them
        }
    }

    // MARK: Lists and stock

    static func removal(_ text: String, _ lexicon: VoiceLexicon) -> VoiceCommand? {
        func names(_ items: String, translated: Bool) -> [String]? {
            let names = foodPhrases(items, lexicon, translated: translated).map(\.name).filter { !$0.isEmpty }
            return names.isEmpty ? nil : names
        }
        if let items = captured(lexicon.intents.removeFromChecklist, in: text, lexicon) {
            // The checklist holds the person's own words.
            return names(items, translated: false).map(VoiceCommand.removeFromChecklist)
        }
        if let items = captured(lexicon.intents.removeFromStock, in: text, lexicon) {
            return names(items, translated: true).map(VoiceCommand.removeFromStock)
        }
        if let items = captured(lexicon.intents.removeFromCart, in: text, lexicon) {
            return names(items, translated: true).map(VoiceCommand.removeFromCart)
        }
        return nil
    }

    static func stockAdd(_ text: String, _ lexicon: VoiceLexicon) -> VoiceCommand? {
        // "Bought a milk tea and drank it" was eaten, not put away.
        if !lexicon.intents.verbLast, lexicon.intents.closingVerbs.contains(where: { wholeWords($0, in: text) != nil }) { return nil }
        guard let items = captured(lexicon.intents.stockAdd, in: text, lexicon) else { return nil }
        let phrases = foodPhrases(items, lexicon).filter { !$0.name.isEmpty }
        return phrases.isEmpty ? nil : .addToStock(phrases)
    }

    // MARK: Plan and recipes

    static func isRegenerate(_ text: String, _ lexicon: VoiceLexicon) -> Bool {
        found(lexicon.intents.regenerate, in: text, lexicon)
    }

    static func recipeSearch(_ text: String, _ lexicon: VoiceLexicon) -> VoiceCommand? {
        guard let words = captured(lexicon.intents.recipe, in: text, lexicon) else { return nil }
        let names = foodPhrases(words, lexicon).map(\.name).filter { !$0.isEmpty }
        // Recipes are found by a word in their title: "chicken", not the catalogue's "chicken breast".
        let query = names.joined(separator: " ").replacingOccurrences(of: " breast", with: "")
        return names.isEmpty ? nil : .findRecipe(query)
    }

    static func phraseScreen(_ text: String, _ lexicon: VoiceLexicon) -> VoiceScreen? {
        lexicon.intents.phraseScreens.first { found($0.patterns, in: text, lexicon) }?.screen
    }

    // MARK: Reminders

    /// "remind me to log dinner at 7" → the dinner reminder, 19:00.
    static func reminder(_ text: String, _ lexicon: VoiceLexicon) -> VoiceCommand? {
        guard found(lexicon.intents.reminder, in: text, lexicon) else { return nil }
        let slot = lexicon.meals.first { meal in meal.names.contains { text.range(of: $0, options: .regularExpression) != nil } }?.slot
        let words = text.split(separator: " ").map(String.init)
        // "Work out" is a phrase, not a noun, so it is looked for as one.
        let isWorkout = words.contains { lexicon.matches($0, lexicon.workoutNouns) } || lexicon.workoutPhrases.contains(where: text.contains)
        guard let time = clock(in: text, lexicon, slot: slot, evening: isWorkout) else { return nil }
        let kind: Reminder.Kind
        switch slot {
        case .breakfast?: kind = .breakfast
        case .lunch?: kind = .lunch
        case .dinner?: kind = .dinner
        case .snack?: kind = .snack
        case nil: kind = isWorkout ? .workout : .logDay
        }
        return .setReminder(kind: kind, hour: time.hour, minute: time.minute)
    }

    /// The time of day in a phrase. Without "am" or "pm", an hour said for
    /// dinner (or for a workout, or one before seven) is taken as the afternoon.
    static func clock(in text: String, _ lexicon: VoiceLexicon, slot: MealSlot? = nil, evening: Bool = false) -> (hour: Int, minute: Int)? {
        let intents = lexicon.intents
        let surfaceText = surface(text, lexicon)
        let numbered = lexicon.segmenter == nil ? numberWordsToDigits(text, lexicon) : surfaceText
        func has(_ alternation: String) -> Bool {
            !alternation.isEmpty && numbered.range(of: "(?:" + alternation + ")", options: .regularExpression) != nil
        }
        var hour: Int?
        var minute = 0
        do {
            for half in intents.halfClock {
                guard let regex = try? NSRegularExpression(pattern: half.pattern),
                      let match = regex.firstMatch(in: numbered, range: NSRange(numbered.startIndex..., in: numbered)),
                      let range = Range(match.range(at: 1), in: numbered), let named = Int(numbered[range]) else { continue }
                hour = named + half.offset
                minute = 30
                break
            }
        }
        if hour == nil {
            for pattern in intents.clock {
                guard let regex = try? NSRegularExpression(pattern: pattern),
                      let match = regex.firstMatch(in: numbered, range: NSRange(numbered.startIndex..., in: numbered)),
                      let range = Range(match.range(at: 1), in: numbered), let named = Int(numbered[range]) else { continue }
                hour = named
                if match.numberOfRanges > 2, let minutes = Range(match.range(at: 2), in: numbered) { minute = Int(numbered[minutes]) ?? 0 }
                break
            }
        }
        if hour == nil {
            for (word, minutes) in intents.clockWords where numbered.range(of: lexicon.segmenter == nil ? #"(?:^| )"# + word + #"(?= |$)"# : word, options: .regularExpression) != nil {
                hour = minutes / 60
                minute = minutes % 60
                break
            }
        }
        guard var hour, (0...24).contains(hour), (0..<60).contains(minute) else { return nil }
        if has(intents.pm) {
            if hour < 12 { hour += 12 }
        } else if has(intents.am) {
            if hour == 12 { hour = 0 }
        } else if hour >= 1, hour <= 11 {
            switch slot {
            case .dinner?: hour += 12
            case .lunch?, .snack?: if hour <= 6 { hour += 12 }
            case .breakfast?: break
            case nil: if hour < 7 || evening && hour <= 10 { hour += 12 }
            }
        }
        return (hour % 24, minute)
    }

    // MARK: Several commands in one sentence

    /// "log a banana and add milk to my cart": cut where the words after a
    /// joiner are a command of their own. "milk and eggs" stays one list,
    /// because "eggs" alone says nothing to do.
    static func several(_ text: String, _ lexicon: VoiceLexicon, asked: Bool, depth: Int = 0) -> VoiceCommand {
        let whole = single(text, lexicon, asked: asked)
        guard depth < 3, !lexicon.intents.joiners.isEmpty,
              let regex = try? NSRegularExpression(pattern: lexicon.intents.joiners) else { return whole.command }
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text) else { continue }
            let left = text[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
            let right = stripFillers(text[range.upperBound...].trimmingCharacters(in: .whitespaces), lexicon)
            guard !left.isEmpty, !right.isEmpty else { continue }
            let second = single(right.split(separator: " ").prefix(40).joined(separator: " "), lexicon)
            guard second.explicit else { continue }
            let first = single(left, lexicon)
            if case .unknown = first.command { continue }
            if case .chat = first.command { continue }
            let rest = several(right, lexicon, asked: false, depth: depth + 1)
            return combine(first.command, rest)
        }
        return whole.command
    }

    /// Two food logs for the same meal are one log; anything else is a list of commands.
    private static func combine(_ first: VoiceCommand, _ rest: VoiceCommand) -> VoiceCommand {
        var commands: [VoiceCommand] = [first]
        if case .multiple(let more) = rest { commands += more } else { commands.append(rest) }
        var merged: [VoiceCommand] = []
        for command in commands {
            if case .logFood(let items, let slot) = command, case .logFood(let before, let earlier)? = merged.last,
               slot == nil || earlier == nil || slot == earlier {
                merged[merged.count - 1] = .logFood(items: before + items, slot: earlier ?? slot)
            } else if case .logWater(let more) = command, case .logWater(let before)? = merged.last {
                merged[merged.count - 1] = .logWater(millilitres: before + more)
            } else {
                merged.append(command)
            }
        }
        return merged.count == 1 ? merged[0] : .multiple(merged)
    }
}
