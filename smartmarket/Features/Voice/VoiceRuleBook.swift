import Foundation

// MARK: - What a spoken phrase can mean

/// One food as it was said: "two eggs", "200 grams of chicken", "a cup of rice".
struct VoiceFoodPhrase: Equatable {
    var name: String
    /// nil when no amount was said ("some rice", "toast").
    var quantity: Double?
    var unit: VoiceUnit?
}

/// Units people say out loud. `piece` covers "2 eggs" said with a counting word.
enum VoiceUnit: String, Equatable, CaseIterable {
    case gram, kilogram, ounce, pound
    case millilitre, litre, cup, tablespoon, teaspoon, glass, bowl, can, bottle
    case slice, piece, handful, serving
}

/// Screens a phrase can ask for.
enum VoiceScreen: String, Equatable, CaseIterable {
    case home, meals, shop, train, cart, checklist, profile, logFood, chat, scan
    /// My Stock, calorie insights, "Cook with what I have", recipe import, reminders,
    /// training progress, workout history, Profile › Voice, workout programmes.
    case stock, insights, cook, recipes, reminders, progress, history, voiceSettings, programs
}

/// Questions Nourlo answers from its own data, on the phone.
enum VoiceQuestion: Equatable {
    case caloriesLeft, caloriesEaten, protein, carbs, fat, water, weight, streak, stock, cartTotal, budgetLeft
    /// "What's for dinner?": the plan's meal (today's next one when no meal is named).
    case planned(MealSlot?)
}

/// Named kinds of training day ("leg day", "a push workout", "Pilates").
enum VoiceWorkoutFocus: String, Equatable, CaseIterable {
    case push, pull, legs, upper, lower, fullBody, core, pilates, hyrox
}

/// What the rule book understood. `unknown` keeps the cleaned text, so a later
/// step (a food lookup, then AI) can still try.
enum VoiceCommand: Equatable {
    case logFood(items: [VoiceFoodPhrase], slot: MealSlot?)
    case addToCart([String])
    case addToChecklist([String])
    case startWorkout(kind: ExerciseKind?, minutes: Int?)
    case open(VoiceScreen)
    case showExercise(String)
    case caloriesLeft
    case unknown(String)
    // Added November 2026.
    case addToStock([VoiceFoodPhrase])
    case removeFromCart([String])
    case removeFromChecklist([String])
    case removeFromStock([String])
    /// "Delete the last thing I logged", "undo that".
    case undoLastLog
    /// "No, make that three", "actually it was 200 grams".
    case changeLastAmount(quantity: Double, unit: VoiceUnit?)
    case ask(VoiceQuestion)
    case startFocus(VoiceWorkoutFocus, minutes: Int?)
    case logWater(millilitres: Double)
    case logWeight(kilograms: Double)
    /// "Remind me to log dinner at 7": one of Nourlo's own reminders, set to that time.
    case setReminder(kind: Reminder.Kind, hour: Int, minute: Int)
    case regeneratePlan
    /// "Find a recipe with chicken".
    case findRecipe(String)
    /// A question or small talk the rules can't answer: handed to Ask Nourlo.
    case chat(String)
    /// Several commands said in one breath ("log a banana and add milk to my cart").
    case multiple([VoiceCommand])
}

// MARK: - The rule book
//
// Plain rules, no network and no model: the same phrase always gives the same
// answer, instantly and offline. The logic below is the same for every
// language; all the words and sentence patterns live in a `VoiceLexicon`
// (English, German, Spanish, French, Russian, Lithuanian, Arabic, Chinese,
// Japanese), so another language is another lexicon, not new logic. Chinese and
// Japanese are first cut into words by `VoiceSegmenter`.
//
// Order matters: the most specific meaning is tried first (a question about
// calories, a workout, a destination named in the phrase) and food logging
// last, because almost anything can be a food name.
//
// Foods, cart items and exercises come out with English names, because the
// food list, the catalogue and the exercise library are in English: each
// lexicon carries a small dictionary for that ("Eier" → "eggs").

enum VoiceRuleBook {

    /// `tolerant` also accepts a word that is a letter or two away from one the
    /// lexicon knows ("joutiana" for "jautiena"): speech models mishear, most of
    /// all in the smaller languages. The caller tries the exact reading first and
    /// shows a tolerant one for a tap instead of saving it by itself.
    static func parse(_ spoken: String, language: VoiceLanguage = .english, tolerant: Bool = false) -> VoiceCommand {
        var lexicon = language.lexicon
        lexicon.tolerant = tolerant
        let text = stripFillers(normalize(spoken, lexicon), lexicon)
        guard !text.isEmpty else { return .unknown("") }
        if lexicon.segmenter != nil {
            lexicon.spokenWords = text
            lexicon.spokenWhole = unsegmented(spoken, lexicon)
        }
        // A question mark the speech model wrote is the plainest sign of a question.
        let asked = spoken.contains("?") || spoken.contains("？") || spoken.contains("؟")
        return several(text, lexicon, asked: asked)
    }

    /// One command, with whether the phrase said what to do ("log…", "add … to my
    /// cart") or was only taken for a food because it could be one.
    struct Reading {
        var command: VoiceCommand
        var explicit: Bool
    }

    /// The meaning of one clause. Order matters: the most specific meaning is
    /// tried first and food logging last, because almost anything can be a food name.
    static func single(_ text: String, _ lexicon: VoiceLexicon, asked: Bool = false) -> Reading {
        func sure(_ command: VoiceCommand) -> Reading { Reading(command: command, explicit: true) }
        if isUndo(text, lexicon) { return sure(.undoLastLog) }
        if let change = amendment(text, lexicon) { return sure(change) }
        if let reminder = reminder(text, lexicon) { return sure(reminder) }
        let topic = question(text, lexicon)
        // "How many calories have I eaten" names calories too, but asks what was eaten.
        if topic == .caloriesEaten { return sure(.ask(.caloriesEaten)) }
        if isCaloriesQuestion(text, lexicon) { return sure(.caloriesLeft) }
        if let question = topic { return sure(question == .caloriesLeft ? .caloriesLeft : .ask(question)) }
        if let weight = weight(text, lexicon) { return sure(weight) }
        if let exercise = exerciseQuestion(text, lexicon) { return sure(.showExercise(exercise)) }
        if let removal = removal(text, lexicon) { return sure(removal) }
        if let stock = stockAdd(text, lexicon) { return sure(stock) }
        // Shopping first: "buy exercise bands" is a list item, not a workout.
        if let list = shopping(text, lexicon) { return sure(list) }
        if isRegenerate(text, lexicon) { return sure(.regeneratePlan) }
        if let screen = phraseScreen(text, lexicon) { return sure(.open(screen)) }
        if let recipe = recipeSearch(text, lexicon) { return sure(recipe) }
        // "Show my workout history" names a screen; "start a workout" asks for one.
        let screen = destination(text, lexicon)
        if let screen, screen.explicit, ![.train, .home].contains(screen.screen) { return sure(.open(screen.screen)) }
        if let workout = workout(text, lexicon) { return Reading(command: workout.command, explicit: workout.explicit) }
        if let screen { return Reading(command: .open(screen.screen), explicit: screen.explicit) }
        let question = asked || isChat(text, lexicon)
        if let food = foodLog(text, lexicon), food.explicit || !question {
            if let water = water(food.command, lexicon) { return Reading(command: water, explicit: food.explicit) }
            return food
        }
        if question { return Reading(command: .chat(text), explicit: false) }
        return Reading(command: .unknown(text), explicit: false)
    }

    // MARK: Cleaning

    /// Lowercased, with punctuation removed (decimal points, fraction slashes
    /// and apostrophes kept) and spaces collapsed. "200g" becomes "200 g".
    static func normalize(_ spoken: String, _ lexicon: VoiceLexicon = .english) -> String {
        var text = lexicon.clean(spoken.lowercased())
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "،", with: ",")
            // Chinese and Japanese punctuation: the list comma separates foods like a comma.
            .replacingOccurrences(of: "，", with: ",")
            .replacingOccurrences(of: "、", with: ",")
            .replacingOccurrences(of: "。", with: " ")
            .replacingOccurrences(of: "・", with: " ")
        // "1,5" said the continental way is one and a half, not two foods.
        text = text.replacingOccurrences(of: #"(\d),(\d)"#, with: "$1.$2", options: .regularExpression)
        // Commas separate foods; keep them as their own token.
        text = text.replacingOccurrences(of: ",", with: " , ")
        // A decimal point stays only between digits ("1.5"); other dots go.
        text = text.replacingOccurrences(of: #"(?<!\d)\.|\.(?!\d)"#, with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: #"[^\p{L}\p{M}\p{Nd}.,/' ]"#, with: " ", options: .regularExpression)
        // "200g", "250ml", "2kg": split the unit off the number.
        text = text.replacingOccurrences(of: #"(\d)(\p{L})"#, with: "$1 $2", options: .regularExpression)
        // Chinese and Japanese are written without spaces: cut them into the words the lexicon knows.
        if let segmenter = lexicon.segmenter {
            text = lexicon.vocabulary.isEmpty ? segmenter.segment(text, vocabulary: lexicon.handVocabulary)
                : segmenter.segment(text, vocabulary: lexicon.dictionaryWords, preferred: lexicon.vocabulary)
        }
        return text.split(separator: " ").joined(separator: " ")
    }

    /// Text written without spaces, cleaned but not cut into words: particles and
    /// counters stay, so a pattern can read "カートからバナナを消して" as written.
    /// Numerals before a counter or a unit become digits ("七時" → "7時").
    static func unsegmented(_ spoken: String, _ lexicon: VoiceLexicon) -> String {
        var text = lexicon.clean(spoken.lowercased())
        text = text.replacingOccurrences(of: #"[^\p{L}\p{M}\p{Nd}.]"#, with: "", options: .regularExpression)
        var changed = true
        while changed {
            changed = false
            for word in lexicon.intents.interjections.sorted(by: { $0.count > $1.count }) where text.hasPrefix(word) && text.count > word.count {
                text = String(text.dropFirst(word.count))
                changed = true
            }
            if text.hasPrefix("nourlo") { text = String(text.dropFirst(6)); changed = true }
        }
        let chars = Array(text)
        let after = Set("個つ本枚杯時分キグミリ皿膳切口缶食人日回倍点斤克升碗片块勺份瓶罐把公千毫半个只根条颗粒张串汤茶大小.")
        var output = ""
        var index = 0
        while index < chars.count {
            if VoiceSegmenter.digits[chars[index]] != nil || VoiceSegmenter.multipliers[chars[index]] != nil,
               let run = VoiceSegmenter.numeralRun(chars, from: index),
               index + run.length >= chars.count || after.contains(chars[index + run.length]) {
                output += run.value == run.value.rounded() ? String(Int(run.value)) : String(run.value)
                index += run.length
            } else {
                output.append(chars[index])
                index += 1
            }
        }
        return output
    }

    /// Politeness and the app's name carry no meaning.
    static func stripFillers(_ text: String, _ lexicon: VoiceLexicon) -> String {
        var text = text
        for _ in 0..<2 {
            for filler in lexicon.fillers + ["^, "] {
                text = text.replacingOccurrences(of: filler, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            }
        }
        return text.split(separator: " ").joined(separator: " ")
    }

    // MARK: Calories

    static func isCaloriesQuestion(_ text: String, _ lexicon: VoiceLexicon) -> Bool {
        // Languages written without spaces: a cue may have been cut in two ("还 能吃").
        let text = lexicon.segmenter == nil ? text : text.replacingOccurrences(of: " ", with: "")
        guard lexicon.calorieWords.contains(where: text.contains) else { return false }
        // "how many calories in a banana" asks about a food, not about today.
        let aboutAFood = lexicon.calorieExclusions.contains { text.range(of: $0, options: .regularExpression) != nil }
        guard !aboutAFood else { return false }
        return lexicon.calorieCues.contains(where: text.contains)
    }

    // MARK: Exercises

    /// "how do i do a push up", "show me how to do squats", "show the plank exercise".
    private static func exerciseQuestion(_ text: String, _ lexicon: VoiceLexicon) -> String? {
        for pattern in lexicon.exercisePatterns {
            guard let name = firstCapture(pattern, in: text) else { continue }
            var words = name.split(separator: " ").map(String.init).filter { !lexicon.exerciseNoise.contains($0) }
            while words.count > 1, let first = words.first, lexicon.oneArticles.contains(first) || lexicon.leadingNoise.contains(first) { words.removeFirst() }
            while words.count > 1, let last = words.last, lexicon.trailingNoise.contains(last) { words.removeLast() }
            let cleaned = words.joined(separator: " ")
            if !cleaned.isEmpty { return lexicon.translate(cleaned, with: lexicon.exercises) }
        }
        return nil
    }

    // MARK: Workouts

    private static func workout(_ text: String, _ lexicon: VoiceLexicon) -> Reading? {
        let words = text.split(separator: " ").map(String.init)
        let namesWorkout = words.contains { lexicon.matches($0, lexicon.workoutNouns) } || lexicon.workoutPhrases.contains(where: text.contains)
        let length = minutes(in: text, lexicon)
        // A short phrase is enough ("gym session"), unless a food or shopping verb leads it ("log my workout").
        let leadsElsewhere = (lexicon.foodVerbs + lexicon.shoppingVerbs).contains { text == $0 || text.hasPrefix($0 + " ") }
        let asksForOne = words.contains { lexicon.matches($0, lexicon.workoutVerbs) }
            || lexicon.workoutCues.contains(where: text.contains)
        // A named day: "leg day" says it all; "legs" needs a workout around it ("chicken legs" is food).
        for focus in lexicon.intents.focus {
            let alone = focus.phrases.contains { text.range(of: #"(?:^| )"# + $0 + #"(?= |$)"#, options: .regularExpression) != nil }
            let named = words.contains { lexicon.matches($0, focus.words) }
            if alone, !leadsElsewhere || namesWorkout || length != nil {
                return Reading(command: .startFocus(focus.focus, minutes: length), explicit: asksForOne || namesWorkout || length != nil)
            }
            if named, namesWorkout || (asksForOne && !leadsElsewhere) || (length != nil && !leadsElsewhere) {
                return Reading(command: .startFocus(focus.focus, minutes: length), explicit: true)
            }
        }
        // "log 30 minutes of running": an activity and a length is a workout, whatever the verb.
        if let length,
           let kind = lexicon.workoutKinds.first(where: { kind in kind.kind != .home && words.contains { lexicon.matches($0, kind.words) } })?.kind {
            return Reading(command: .startWorkout(kind: kind, minutes: length), explicit: true)
        }
        let kind = lexicon.workoutKinds.first { kind in words.contains { lexicon.matches($0, kind.words) } }?.kind
        // "start a run", "go for a jog": an activity asked for by a workout verb.
        if !namesWorkout {
            guard let kind, kind != .home, asksForOne, !leadsElsewhere,
                  lexicon.intents.activityAlone else { return nil }
            return Reading(command: .startWorkout(kind: kind, minutes: length), explicit: true)
        }
        // "log my workout" isn't a request to build one, and a food phrase can't hold these nouns.
        guard asksForOne || (!leadsElsewhere && (words.count <= 4 || kind != nil || length != nil)) else { return nil }
        return Reading(command: .startWorkout(kind: kind, minutes: length), explicit: asksForOne)
    }

    /// "30 minute", "45 mins", "half an hour", "an hour", "1 hour".
    static func minutes(in text: String, _ lexicon: VoiceLexicon = .english) -> Int? {
        let numbered = numberWordsToDigits(text, lexicon)
        if let value = firstCapture(#"(\d+(?:\.\d+)?) ?(?:"# + lexicon.minuteWords + #")(?= |$)"#, in: numbered), let n = Double(value) {
            return Int(n.rounded())
        }
        if lexicon.halfHourPhrases.contains(where: numbered.contains) { return 30 }
        if lexicon.intents.quarterHourPhrases.contains(where: numbered.contains) { return 15 }
        if let value = firstCapture(#"(\d+(?:\.\d+)?) ?(?:"# + lexicon.hourWords + #")(?= |$)"#, in: numbered), let n = Double(value) {
            return Int((n * 60).rounded())
        }
        if lexicon.oneHourPhrases.contains(where: numbered.contains) { return 60 }
        return nil
    }

    // MARK: Cart and checklist

    private static func shopping(_ text: String, _ lexicon: VoiceLexicon) -> VoiceCommand? {
        for pattern in lexicon.cartPatterns {
            if let items = firstCapture(pattern, in: text) {
                return named(items, lexicon, translated: true).map(VoiceCommand.addToCart)
            }
        }
        for pattern in lexicon.checklistPatterns {
            // The checklist is the person's own list: names stay as they said them.
            if let items = firstCapture(pattern, in: text) {
                return named(items, lexicon, translated: false).map(VoiceCommand.addToChecklist)
            }
        }
        return nil
    }

    /// Item names from "milk, eggs and two loaves of bread": amounts dropped, since the cart counts in whole products.
    private static func named(_ items: String, _ lexicon: VoiceLexicon, translated: Bool) -> [String]? {
        let names = foodPhrases(items, lexicon, translated: translated).map(\.name).filter { !$0.isEmpty }
        return names.isEmpty ? nil : names
    }

    // MARK: Destinations

    private static func destination(_ text: String, _ lexicon: VoiceLexicon) -> (screen: VoiceScreen, explicit: Bool)? {
        for pattern in lexicon.openPatterns {
            guard let target = firstCapture(pattern, in: text) else { continue }
            let cleaned = target.split(separator: " ").map(String.init).filter { !lexicon.screenNoise.contains($0) }.joined(separator: " ")
            if let screen = lexicon.screens.first(where: { $0.names.contains(cleaned) })?.screen { return (screen, true) }
            return nil
        }
        // A bare screen name ("cart", "meal plan") is enough.
        return lexicon.screens.first { $0.names.contains(text) }.map { ($0.screen, false) }
    }

    // MARK: Food

    private static func foodLog(_ text: String, _ lexicon: VoiceLexicon) -> Reading? {
        var rest = text
        var slot: MealSlot?
        // "No, …", "um …": said to start talking, not about food.
        while let first = rest.split(separator: " ").first.map(String.init), first != rest, lexicon.intents.interjections.contains(first) {
            rest = String(rest.dropFirst(first.count)).trimmingCharacters(in: .whitespaces)
        }
        // The meal can be anywhere: "for breakfast i had…", "…as a snack", "log to dinner…".
        for meal in lexicon.meals {
            for name in meal.names {
                if let range = mealMention(of: name, in: rest, lexicon) {
                    slot = meal.slot
                    rest.replaceSubrange(range, with: " ")
                    break
                }
            }
            if slot != nil { break }
        }
        // A misheard meal: "bakarenei" for "vakarienei".
        if slot == nil, lexicon.tolerant {
            var words = rest.split(separator: " ").map(String.init)
            var best: (index: Int, slot: MealSlot, distance: Int)?
            for (index, word) in words.enumerated() {
                // A word that is a known food as heard ("pienu", with milk) isn't a misheard meal,
                // and nor is one a food word claims ("sausus pusryčius").
                if lexicon.foods.contains(where: { $0.matches(word) }) { continue }
                if index > 0, lexicon.matches(words[index - 1], lexicon.mealNotAfter) { continue }
                for meal in lexicon.meals {
                    for name in meal.names {
                        if let distance = VoiceSpelling.near(word, name), distance < best?.distance ?? .max { best = (index, meal.slot, distance) }
                    }
                }
            }
            if let best {
                slot = best.slot
                words.remove(at: best.index)
                rest = words.joined(separator: " ")
            }
        }
        // A time of day names the meal too ("this morning", "tonight"); "yesterday" says nothing about it.
        for (timeSlot, phrases) in lexicon.intents.timeSlots {
            for phrase in phrases {
                guard let range = wholeWords(phrase, in: rest) else { continue }
                if slot == nil { slot = timeSlot }
                rest.replaceSubrange(range, with: " ")
            }
        }
        for phrase in lexicon.intents.timeNoise {
            if let range = wholeWords(phrase, in: rest) { rest.replaceSubrange(range, with: " ") }
        }
        rest = rest.split(separator: " ").joined(separator: " ")
        while rest.hasPrefix(", ") { rest = String(rest.dropFirst(2)) }
        // Drop the verb: "log", "i just had", "add", "i ate"…
        var hadVerb = false
        for verb in lexicon.foodVerbs where rest == verb || rest.hasPrefix(verb + " ") {
            rest = String(rest.dropFirst(verb.count)).trimmingCharacters(in: .whitespaces)
            hadVerb = true
            break
        }
        // Said first, the verb makes the phrase a command of its own ("…and log a banana").
        var ledByVerb = hadVerb
        // Languages that put the verb last: "バナナ 食べた" (I ate a banana).
        for verb in lexicon.trailingFoodVerbs where rest == verb || rest.hasSuffix(" " + verb) {
            rest = String(rest.dropLast(verb.count)).trimmingCharacters(in: .whitespaces)
            hadVerb = true
            if lexicon.intents.verbLast { ledByVerb = true }
            break
        }
        // …or stand inside the phrase: "nudeln gegessen und dazu ein glas saft".
        for verb in lexicon.intents.closingVerbs {
            guard let range = wholeWords(verb, in: rest) else { continue }
            rest.replaceSubrange(range, with: " ")
            rest = rest.split(separator: " ").joined(separator: " ")
            hadVerb = true
        }
        // A misheard one-word verb at the start: "sivalgiau" for "suvalgiau".
        if !hadVerb, lexicon.tolerant, let first = rest.split(separator: " ").first.map(String.init), first != rest,
           lexicon.foodVerbs.contains(where: { VoiceSpelling.near(first, $0) != nil }) {
            rest = String(rest.dropFirst(first.count)).trimmingCharacters(in: .whitespaces)
            hadVerb = true
        }
        let items = foodPhrases(rest, lexicon, translated: true).filter { !$0.name.isEmpty }
        guard !items.isEmpty else { return nil }
        // Without a verb or a meal, only a phrase that starts with an amount
        // ("two eggs and toast") is taken as food; anything else stays unknown.
        if !hadVerb, slot == nil, items.first?.quantity == nil { return nil }
        return Reading(command: .logFood(items: items, slot: slot), explicit: ledByVerb)
    }

    /// Where `phrase` stands as whole words in `text`.
    static func wholeWords(_ phrase: String, in text: String) -> Range<String.Index>? {
        text.range(of: #"(?:^| )"# + NSRegularExpression.escapedPattern(for: phrase) + #"(?= |$)"#, options: .regularExpression)
    }

    /// Where a meal is named as the meal, not as part of a food's name. With
    /// `mealPrepositions` set, "snack" in "a snack bar" stays with the food: the
    /// meal needs a preposition ("for a snack"), or to end the phrase, or to
    /// start it with an amount, an article or a verb after it ("breakfast two eggs").
    private static func mealMention(of name: String, in text: String, _ lexicon: VoiceLexicon) -> Range<String.Index>? {
        let pattern = #"(?:^| )("# + lexicon.mealPrefix + ")" + name + lexicon.mealSuffix + #"(?= |$)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text) else { continue }
            let lead = Range(match.range(at: 1), in: text).map { String(text[$0]) } ?? ""
            // "sausus pusryčius" (dry breakfast) is breakfast cereal, a food, not the meal.
            if !lexicon.mealNotAfter.isEmpty {
                let before = (String(text[..<range.lowerBound]) + " " + lead).split(separator: " ").last.map(String.init) ?? ""
                if lexicon.matches(before, lexicon.mealNotAfter) { continue }
            }
            guard let prepositions = lexicon.mealPrepositions else { return range }
            if let first = lead.split(separator: " ").first, prepositions.contains(String(first)) { return range }
            if range.upperBound == text.endIndex { return range }
            if range.lowerBound == text.startIndex {
                let after = text[range.upperBound...].trimmingCharacters(in: .whitespaces)
                let next = after.split(separator: " ").first.map(String.init) ?? ""
                let startsAFood = next == "," || Double(next) != nil || lexicon.numbers[next] != nil
                    || lexicon.oneArticles.contains(next) || lexicon.leadingNoise.contains(next)
                    || lexicon.foodVerbs.contains { after == $0 || after.hasPrefix($0 + " ") }
                if startsAFood { return range }
            }
        }
        return nil
    }

    /// Splits "2 eggs, a slice of toast and 200 g of yoghurt" into its foods.
    static func foodPhrases(_ text: String, _ lexicon: VoiceLexicon = .english, translated: Bool = true) -> [VoiceFoodPhrase] {
        var numbered = numberWordsToDigits(text, lexicon)
        // Fractions and vague amounts, before the word for "and" is used as a separator.
        for (pattern, replacement) in lexicon.amountRewrites + VoiceLexicon.fractionRewrites {
            numbered = numbered.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        // Dishes named with "and" or "with" stay whole ("mac and cheese").
        for compound in lexicon.intents.compounds {
            // Held together only when the dish has a name to give it.
            guard lexicon.language == .english || lexicon.foods.contains(where: { $0.matches(compound) }),
                  let range = wholeWords(compound, in: numbered) else { continue }
            let held = numbered[range].trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: Self.glue)
            numbered.replaceSubrange(range, with: " " + held)
        }
        // "each", "per burger", "jeweils" become one mark; "in total" goes (the amount stays as said).
        numbered = markEach(numbered, lexicon)
        // Each separator is marked by what it was: the word for "with" ("+", so "a sandwich
        // with cheese" can become one food), another word that ties what follows to the food
        // before it ("^", "topped with"), any other word ("&", "and"); a comma said as a pause stays bare.
        let attaching = lexicon.intents.withWords.union(lexicon.intents.attachWords)
        var marked = ""
        if let regex = try? NSRegularExpression(pattern: lexicon.separators) {
            var last = numbered.startIndex
            for match in regex.matches(in: numbered, range: NSRange(numbered.startIndex..., in: numbered)) {
                guard let range = Range(match.range, in: numbered) else { continue }
                let word = numbered[range].trimmingCharacters(in: .whitespaces)
                let first = word.split(separator: " ").first.map(String.init) ?? word
                let mark = lexicon.intents.withWords.contains(word) ? "+"
                    : attaching.contains(word) || attaching.contains(first) ? "^" : "&"
                marked += numbered[last..<range.lowerBound] + " ," + mark + " "
                last = range.upperBound
            }
            marked += numbered[last...]
        } else {
            marked = numbered
        }
        // Each stretch between separators, with how it was joined to the one before.
        let parts: [(joiner: Character?, words: [String])] = marked.components(separatedBy: ",").map { part in
            if let mark = part.first, "+^&".contains(mark) {
                return (mark, part.dropFirst().split(separator: " ").map(String.init))
            }
            return (nil, part.split(separator: " ").map(String.init))
        }
        var result: [VoiceFoodPhrase] = []
        // The food an amount said "each" is counted against, and whether a leading
        // "each" still holds for the stretches joined on after it.
        var head: Int?
        var pendingEach = false
        var eachHolds = false
        for (index, part) in parts.enumerated() {
            let joinedByWith = part.joiner == "+"
            let attached = part.joiner == "+" || part.joiner == "^"
            let marks = part.words.indices.filter { part.words[$0] == Self.eachMark }
            let words = part.words.filter { $0 != Self.eachMark }
            if words.isEmpty {
                // "two burgers, each, with…": the mark said alone holds for what comes next;
                // a bare pause ends a leading "each".
                if !marks.isEmpty { pendingEach = true } else if part.joiner == nil { eachHolds = false }
                continue
            }
            var leading = pendingEach || marks.first == 0
            pendingEach = false
            var trailing = false
            if let mark = marks.last, mark > 0 {
                // "two burgers each with mayo": the mark ends the counted food and holds for what follows.
                if index + 1 < parts.count, parts[index + 1].joiner == "+" || parts[index + 1].joiner == "^", !attached, !leading {
                    pendingEach = true
                } else {
                    trailing = true
                }
            }
            if !leading, eachHolds, part.joiner != nil { leading = true }
            let pieces = runs(words, lexicon).map { phrases($0, lexicon, translated: translated) }
            var found = pieces.flatMap { $0 }
            if translated, joinedByWith, let dish = result.last, let filling = found.first, filling.quantity == nil,
               let head = dish.name.split(separator: " ").last.map(String.init), VoiceLexicon.withHeads.contains(head) {
                // "sandwich" with "ham" is a "ham sandwich"; the amount said is the dish's.
                let what = filling.name.split(separator: " ").map { IntentSearch.singular(String($0)) }.joined(separator: " ")
                result[result.count - 1].name = what + " " + dish.name
                found.removeFirst()
            }
            // Foods said one after another in one stretch ("ハンバーガー 2 マヨネーズ 大さじ 1 ずつ"):
            // a closing "each" is for the last of them, counted against the ones before.
            if trailing, pieces.count > 1, let last = pieces.last?.count, found.count > last {
                let split = found.count - last
                result += found[..<split]
                if !attached { head = result.count - 1 }
                found = Array(found[split...])
            }
            if leading || trailing, let head, let count = Self.count(of: result[head]) {
                // "…each with a tablespoon of mayo": the amount is said once for each one counted.
                for item in found.indices {
                    found[item].quantity = (found[item].quantity ?? 1) * count
                }
                eachHolds = leading
            } else {
                eachHolds = false
                // What isn't said "each" nor tied on with "with" is what a later "each" counts against.
                if !attached, !found.isEmpty { head = result.count + found.count - 1 }
            }
            result += found
        }
        return result
    }

    /// Stands for a word that makes an amount count once per food ("each", "per burger").
    private static let eachMark = "\u{2200}"

    /// "two burgers, each with a tablespoon of mayo" → "2 burgers , ∀ with 1 tablespoon of mayo";
    /// "… in total" loses the words, so the amount stays as said.
    static func markEach(_ text: String, _ lexicon: VoiceLexicon) -> String {
        guard !lexicon.intents.eachWords.isEmpty || !lexicon.intents.totalWords.isEmpty else { return text }
        var text = text
        // Words are whole words, except in languages written without spaces, where
        // the segmenter's cuts aren't sure and each phrase carries its own edges.
        func pattern(_ words: String) -> String {
            lexicon.segmenter == nil ? #"(^| )(?:"# + words + #")(?= |$)"# : "()(?:" + words + ")"
        }
        for words in lexicon.intents.totalWords {
            text = text.replacingOccurrences(of: pattern(words), with: "$1 ", options: .regularExpression)
        }
        for words in lexicon.intents.eachWords {
            text = text.replacingOccurrences(of: pattern(words), with: "$1 " + eachMark + " ", options: .regularExpression)
        }
        return text.split(separator: " ").joined(separator: " ")
    }

    /// How many of a food were counted ("2 burgers", "2 cups of coffee"); nil when it was weighed.
    private static func count(of food: VoiceFoodPhrase) -> Double? {
        guard let quantity = food.quantity, quantity > 0, quantity == quantity.rounded() else { return nil }
        switch food.unit {
        case nil, .piece?, .slice?, .serving?, .can?, .bottle?, .glass?, .cup?, .bowl?: return quantity
        default: return nil
        }
    }

    /// Foods said one after another with only their amounts between them:
    /// "2 eggs 1 slice of toast 1 glass of milk", "卵 2 個 トースト 1 枚".
    private static func runs(_ words: [String], _ lexicon: VoiceLexicon) -> [String] {
        guard words.count > 2 else { return [words.joined(separator: " ")] }
        func isNumber(_ index: Int) -> Bool { Double(words[index]) != nil }
        var cuts: [Int] = []
        let nameFirst = lexicon.quantityAfterName && !isNumber(0) && lexicon.unit(words[0]) == nil
        if nameFirst {
            // The amount closes each food: cut after the number and its unit.
            var index = 1
            while index < words.count {
                if isNumber(index) {
                    var end = index + 1
                    if end < words.count, lexicon.unit(words[end]) != nil { end += 1 }
                    if end < words.count { cuts.append(end) }
                    index = end
                } else {
                    index += 1
                }
            }
        } else {
            // The amount opens each food: cut before a number that has a food after it.
            for index in 1..<words.count where isNumber(index) && !isNumber(index - 1) {
                var next = index + 1
                if next < words.count, lexicon.unit(words[next]) != nil { next += 1 }
                if next < words.count, lexicon.ofWords.contains(words[next]) { next += 1 }
                // "chicken 200 grams": an amount that ends the phrase belongs to the food before it.
                if next < words.count, !lexicon.trailingNoise.contains(words[next]) { cuts.append(index) }
            }
        }
        guard !cuts.isEmpty else { return [words.joined(separator: " ")] }
        var result: [String] = []
        var start = 0
        for cut in cuts + [words.count] {
            result.append(words[start..<cut].joined(separator: " "))
            start = cut
        }
        return result
    }

    /// Holds the words of a compound together through the splitting (a no-break space).
    private static let glue = "\u{00A0}"

    /// One stretch between separators: usually one food, sometimes several said without a pause ("eggs toast").
    private static func phrases(_ text: String, _ lexicon: VoiceLexicon, translated: Bool) -> [VoiceFoodPhrase] {
        var words = text.split(separator: " ").map(String.init)
        while let last = words.last, lexicon.trailingNoise.contains(last) { words.removeLast() }
        guard !words.isEmpty else { return [] }

        var quantity: Double?
        var unit: VoiceUnit?
        // "about 200 g": the vague word before an amount goes; "a" and "an" are looked at below.
        while words.count > 1, lexicon.leadingNoise.contains(words[0]), !lexicon.oneArticles.contains(words[0]) { words.removeFirst() }
        // Amount first: "2 eggs", "200 g of chicken", "a cup of rice".
        if let value = Double(words[0]) {
            quantity = value
            words.removeFirst()
        } else if lexicon.oneArticles.contains(words[0]), words.count > 1, lexicon.unit(words[1]) != nil {
            quantity = 1
            words.removeFirst()
        }
        // "big", "small" before the unit say nothing the amount can use.
        while words.count > 2, lexicon.intents.sizeWords.contains(words[0]), lexicon.unit(words[1]) != nil { words.removeFirst() }
        if let first = words.first, let found = lexicon.unit(first), words.count > 1 {
            unit = found.unit
            quantity = (quantity ?? 1) * found.count
            words.removeFirst()
            if let next = words.first, lexicon.ofWords.contains(next) { words.removeFirst() }
        }
        // Amount last: "chicken breast 200 grams".
        if quantity == nil, words.count >= 3, let found = lexicon.unit(words[words.count - 1]), let value = Double(words[words.count - 2]) {
            quantity = value * found.count
            unit = found.unit
            words.removeLast(2)
        }
        // A count after the name, where the language puts it there: "卵 2" (two eggs, the counter already dropped).
        if quantity == nil, lexicon.quantityAfterName, words.count >= 2, let value = Double(words[words.count - 1]) {
            quantity = value
            words.removeLast()
            // "ご飯 1 杯": the unit follows the number.
        } else if quantity == nil, lexicon.quantityAfterName, words.count >= 3, let found = lexicon.unit(words[words.count - 1]),
                  let value = Double(words[words.count - 2]) {
            quantity = value * found.count
            unit = found.unit
            words.removeLast(2)
        }
        // "アーモンド ひとつかみ": a measure said after the name, with no number, is one of it.
        if quantity == nil, lexicon.quantityAfterName, words.count >= 2, let found = lexicon.unit(words[words.count - 1]) {
            quantity = found.count
            unit = found.unit
            words.removeLast()
        }
        // "水 コップ 2 杯", "rice a bowl": the container named beside the amount is the unit, not part of the food.
        while quantity != nil, words.count > 1, let last = words.last, let found = lexicon.unit(last) {
            if unit == nil || unit == .glass || unit == .piece { unit = found.unit }
            words.removeLast()
        }
        while let first = words.first, lexicon.leadingNoise.contains(first) || lexicon.oneArticles.contains(first) { words.removeFirst() }
        while words.count > 1, let last = words.last, lexicon.trailingNoise.contains(last) { words.removeLast() }
        guard !words.isEmpty, quantity ?? 1 > 0 else { return [] }
        words = words.map { $0.replacingOccurrences(of: Self.glue, with: " ") }
        guard translated else {
            var name = words.joined(separator: " ")
            if lexicon.segmenter != nil { name = VoiceSegmenter.rejoin(name) }
            return [VoiceFoodPhrase(name: name, quantity: quantity, unit: unit)]
        }
        var names = foodNames(words, lexicon)
        // Words the segmenter cut apart are written together again ("全麦 面包" → "全麦面包").
        if lexicon.segmenter != nil { names = names.map(VoiceSegmenter.rejoin) }
        // The amount belongs to the first food said after it.
        return names.enumerated().map { index, name in
            VoiceFoodPhrase(name: name, quantity: index == 0 ? quantity : nil,
                            unit: index == 0 ? fitted(unit, to: name, piecesAreSlices: lexicon.intents.piecesAreSlices) : nil)
        }
    }

    /// A counter word said the way the language says it, read for the food it counts:
    /// "a glass" (杯) of rice or noodles is a bowl, a piece (块, 切れ) of pizza or cake a
    /// slice, and a flat thing counted (2 枚) is a number of them, not slices.
    static func fitted(_ unit: VoiceUnit?, to name: String, piecesAreSlices: Bool = false) -> VoiceUnit? {
        let words = Set(name.split(separator: " ").map { IntentSearch.singular(String($0)) })
        func any(_ list: Set<String>) -> Bool { !words.isDisjoint(with: list) }
        switch unit {
        case .glass?: return any(bowlFoods) && !any(drinks) ? .bowl : unit
        case .piece?: return piecesAreSlices && any(slicedFoods) ? .slice : unit
        case .slice?: return any(countedFlat) ? nil : unit
        default: return unit
        }
    }

    private static let bowlFoods: Set<String> = ["rice", "noodle", "noodles", "ramen", "udon", "soba", "soup", "cereal", "congee",
                                                 "oatmeal", "porridge", "stew", "curry", "chili", "pasta", "spaghetti", "millet"]
    private static let drinks: Set<String> = ["milk", "juice", "drink", "water", "tea", "wine", "beer", "shake", "smoothie", "vinegar"]
    private static let slicedFoods: Set<String> = ["pizza", "cake", "pie", "quiche", "tart", "watermelon", "melon", "lasagna", "cheesecake"]
    private static let countedFlat: Set<String> = ["cookie", "biscuit", "cracker", "pancake", "crepe", "tortilla", "seaweed", "waffle"]

    /// The foods in a run of words, in English. Mostly one; "chicken breast rice"
    /// and "huevos pan" are two said without a pause, which a list of known food
    /// names tells apart from "chicken soup".
    static func foodNames(_ words: [String], _ lexicon: VoiceLexicon) -> [String] {
        struct Piece {
            var text: String
            var known: Bool
        }
        // Both spellings mean the catalogue's "yogurt".
        let words = words.map { $0.replacingOccurrences(of: #"^yoghurt"#, with: "yogurt", options: .regularExpression) }
        var pieces: [Piece]
        if lexicon.language == .english {
            pieces = words.map { Piece(text: $0, known: $0.contains(" ")) }
        } else {
            pieces = lexicon.translated(words).map { Piece(text: $0.text, known: $0.known) }
        }
        // "zwei eier ein brötchen": an article between foods only marks where the next one starts.
        if pieces.count > 1 {
            var kept: [Piece] = []
            for (index, piece) in pieces.enumerated() {
                let isNoise = !piece.known && (lexicon.oneArticles.contains(piece.text) || lexicon.leadingNoise.contains(piece.text))
                if isNoise, index == 0 || pieces[index - 1].known { continue }
                kept.append(piece)
            }
            if !kept.isEmpty { pieces = kept }
        }
        guard pieces.count > 1 else { return [pieces.map(\.text).joined(separator: " ")] }
        // "sopa de pollo": the connector ties its neighbours into one name.
        var index = 1
        while index + 1 < pieces.count {
            if !pieces[index].known, lexicon.intents.connectors.contains(pieces[index].text) {
                let joined = pieces[index - 1].text + " " + pieces[index + 1].text
                pieces.replaceSubrange((index - 1)...(index + 1), with: [Piece(text: joined, known: pieces[index - 1].known || pieces[index + 1].known)])
            } else {
                index += 1
            }
        }
        let known = VoiceFoodNames.shared.englishNames
        func isName(_ range: Range<Int>) -> Bool {
            if range.count == 1, pieces[range.lowerBound].known { return true }
            let text = pieces[range].map(\.text).joined(separator: " ")
            guard text.split(separator: " ").count <= 4 else { return false }
            return known.contains(VoiceStemmer.stemPhrase(text, .english)) || VoiceLexicon.everydayNames.contains(text)
        }
        // The fewest names that cover the words; a word no name covers costs more than a name.
        let count = pieces.count
        var cost = [Double](repeating: .infinity, count: count + 1)
        var cut = [Int](repeating: 0, count: count + 1)
        cost[0] = 0
        for end in 1...count {
            for start in stride(from: max(0, end - 4), to: end, by: 1) where cost[start].isFinite {
                var step: Double = isName(start..<end) ? 1 : (end - start == 1 ? 3 : .infinity)
                // "eggs bread": two everyday foods said together, not the rarer food named by both words.
                if step == 1, end - start > 1 {
                    let text = pieces[start..<end].map(\.text)
                    let everyday = VoiceLexicon.everydayNames.contains(text.joined(separator: " "))
                    if !pieces[start..<end].contains(where: \.known) {
                        if !everyday, text.allSatisfy({ VoiceLexicon.everydayNames.contains($0) || VoiceLexicon.everydayNames.contains(VoiceStemmer.stem($0, .english)) }) {
                            step = 2.5
                        }
                    } else if !everyday, pieces[start..<end].allSatisfy(\.known) {
                        // Two foods the dictionary knows, said one after the other ("eier brot"), stay two.
                        step = 2.5
                    }
                }
                if cost[start] + step < cost[end] {
                    cost[end] = cost[start] + step
                    cut[end] = start
                }
            }
        }
        var groups: [(text: String, named: Bool)] = []
        var end = count
        while end > 0 {
            let start = cut[end]
            groups.insert((pieces[start..<end].map(\.text).joined(separator: " "), isName(start..<end)), at: 0)
            end = start
        }
        // Words that aren't a name describe the food beside them ("grilled chicken", "pollo asado").
        var names: [String] = []
        var pending = ""
        for group in groups {
            if group.named {
                // English puts the kind of dish last: "tuna sandwich", "lentil soup" are one food.
                // Chinese and Japanese put it last too ("金枪鱼三明治", "ツナサンド").
                if lexicon.language == .english || lexicon.segmenter != nil, pending.isEmpty, !names.isEmpty,
                   VoiceLexicon.dishHeads.contains(group.text) {
                    names[names.count - 1] += " " + group.text
                } else {
                    names.append(pending.isEmpty ? group.text : pending + " " + group.text)
                    pending = ""
                }
            } else if names.isEmpty || lexicon.intents.describersLead {
                pending += (pending.isEmpty ? "" : " ") + group.text
            } else {
                names[names.count - 1] += " " + group.text
            }
        }
        if !pending.isEmpty {
            if names.isEmpty { names = [pending] } else { names[names.count - 1] += " " + pending }
        }
        return names
    }

    // MARK: Numbers

    /// "two eggs" → "2 eggs", "twenty five" → "25", "a hundred and fifty" → "150".
    static func numberWordsToDigits(_ text: String, _ lexicon: VoiceLexicon = .english) -> String {
        var output: [String] = []
        var total: Double?
        var lastWasTens = false
        func flush() {
            if let value = total {
                output.append(value == value.rounded() ? String(Int(value)) : String(value))
            }
            total = nil
            lastWasTens = false
        }
        let words = text.split(separator: " ").map(String.init)
        var index = 0
        while index < words.count {
            let word = words[index]
            // Arabic writes "and" onto the next number: "خمسه وعشرين" is five-and-twenty.
            if let joiner = lexicon.attachedJoiner, word.hasPrefix(joiner), let value = total, value < 10,
               let tens = lexicon.numbers[String(word.dropFirst(joiner.count))], tens >= 20, tens < 100 {
                total = value + tens
                lastWasTens = false
            } else if let unit = lexicon.numbers[word] {
                if let value = total, lastWasTens, unit < 10 {
                    total = value + unit              // "twenty" + "five"
                } else if let value = total, value >= 100, value.truncatingRemainder(dividingBy: 100) == 0, unit < 100 {
                    total = value + unit              // "a hundred" + "fifty"
                } else {
                    flush()
                    total = unit
                }
                lastWasTens = unit >= 20 && unit < 100 && unit.truncatingRemainder(dividingBy: 10) == 0
            } else if lexicon.numberJoiners.contains(word), let value = total, index + 1 < words.count,
                      let next = lexicon.numbers[words[index + 1]],
                      (lastWasTens && next < 10) || (value >= 100 && value.truncatingRemainder(dividingBy: 100) == 0 && next < 100) {
                // "treinta y cinco", "two hundred and fifty": the joiner inside a number says nothing.
            } else if lexicon.hundredWords.contains(word) {
                total = (total ?? 1) * 100
                lastWasTens = false
                // "a hundred and fifty": skip the "and" inside a number.
                if index + 2 < words.count, lexicon.numberJoiners.contains(words[index + 1]), lexicon.numbers[words[index + 2]] != nil { index += 1 }
            } else if lexicon.oneArticles.contains(word), index + 1 < words.count, lexicon.hundredWords.contains(words[index + 1]) {
                flush()
                total = 1
            } else {
                flush()
                output.append(word)
            }
            index += 1
        }
        flush()
        return output.joined(separator: " ")
    }

    // MARK: Helpers

    static func firstCapture(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges > 1, let range = Range(match.range(at: 1), in: text) else { return nil }
        let value = text[range].trimmingCharacters(in: .whitespaces)
        return value.isEmpty ? nil : value
    }
}

// MARK: - Languages

/// The languages voice commands understand.
enum VoiceLanguage: String, CaseIterable, Identifiable {
    case english = "en", german = "de", spanish = "es", french = "fr", russian = "ru"
    case lithuanian = "lt", arabic = "ar", chinese = "zh", japanese = "ja"

    var id: String { rawValue }

    /// Each language in its own name, as the picker shows it.
    var name: String {
        switch self {
        case .english: return "English"
        case .german: return "Deutsch"
        case .spanish: return "Español"
        case .french: return "Français"
        case .russian: return "Русский"
        case .lithuanian: return "Lietuvių"
        case .arabic: return "العربية"
        case .chinese: return "中文"
        case .japanese: return "日本語"
        }
    }

    /// The speech model's language. English, Spanish and French follow the
    /// phone's own variant ("es-MX", "fr-CA"); Chinese is Mandarin in
    /// simplified characters, which is what its lexicon is written in.
    var locale: Locale {
        let current = Locale.current
        let phoneVariant = current.language.languageCode?.identifier == rawValue && current.region != nil
        switch self {
        case .english: return phoneVariant ? current : Locale(identifier: "en-US")
        case .spanish: return phoneVariant ? current : Locale(identifier: "es-ES")
        case .french: return phoneVariant ? current : Locale(identifier: "fr-FR")
        case .german: return Locale(identifier: "de-DE")
        case .russian: return Locale(identifier: "ru-RU")
        case .arabic: return Locale(identifier: "ar-SA")
        case .lithuanian: return Locale(identifier: "lt-LT")
        case .chinese: return Locale(identifier: "zh-CN")
        case .japanese: return Locale(identifier: "ja-JP")
        }
    }

    var lexicon: VoiceLexicon { VoiceLexicon.all[self] ?? .english }

    /// The hand-written words for a language, before the newer intents are added (see `VoiceLexicon.all`).
    fileprivate var baseLexicon: VoiceLexicon {
        switch self {
        case .english: return .english
        case .german: return .german
        case .spanish: return .spanish
        case .french: return .french
        case .russian: return .russian
        case .arabic: return .arabic
        case .lithuanian: return .lithuanian
        case .chinese: return .chinese
        case .japanese: return .japanese
        }
    }

    /// The phone's language when voice commands know it, else English.
    static var deviceDefault: VoiceLanguage {
        VoiceLanguage(rawValue: Locale.current.language.languageCode?.identifier ?? "") ?? .english
    }

    static let storageKey = "voiceLanguage_v1"

    /// The language chosen in Profile (the phone's language until one is chosen).
    static var current: VoiceLanguage {
        get { UserDefaults.standard.string(forKey: storageKey).flatMap(VoiceLanguage.init) ?? deviceDefault }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: storageKey) }
    }
}

// MARK: - A language's words

/// Every word and sentence pattern the rule book needs for one language.
/// Patterns are regular expressions over the cleaned, lowercased text; the
/// part in the first capture group is what the command is about.
struct VoiceLexicon {
    /// Extra cleaning before the shared rules (Arabic letter forms, folding accents).
    var clean: (String) -> String = { $0 }
    var fillers: [String]

    var calorieWords: [String]
    /// Words that make a calorie phrase a question about what is left today.
    var calorieCues: [String]

    var exercisePatterns: [String]
    var exerciseNoise: Set<String>
    /// Exercise names → the library's English names.
    var exercises: [VoiceTranslation] = []

    /// Words ending in `*` match as stems ("treniruot*").
    var workoutNouns: Set<String>
    var workoutPhrases: [String] = []
    var workoutVerbs: Set<String>
    var workoutCues: [String]
    var workoutKinds: [(kind: ExerciseKind, words: Set<String>)]
    /// Alternations without the group: "minutes|minute|mins|min".
    var minuteWords: String
    var hourWords: String
    var halfHourPhrases: [String]
    var oneHourPhrases: [String]

    var cartPatterns: [String]
    var checklistPatterns: [String]

    var openPatterns: [String]
    var screenNoise: Set<String>
    var screens: [(screen: VoiceScreen, names: Set<String>)]

    /// Regex before a meal's name ("for my "), and after it (" today").
    var mealPrefix: String
    var mealSuffix: String
    var meals: [(slot: MealSlot, names: [String])]
    /// Longest first, so "i just had" wins over "i".
    var foodVerbs: [String]
    /// Regex for the words between foods (" and ", " plus ").
    var separators: String
    /// Language-specific amounts ("half a" → "0.5"), applied before splitting.
    var amountRewrites: [(String, String)]
    var units: [String: VoiceUnit]
    var ofWords: Set<String>
    /// "a", "an": one of something before a unit, or before "hundred".
    var oneArticles: Set<String>
    var leadingNoise: Set<String>
    var trailingNoise: Set<String>

    var numbers: [String: Double]
    var hundredWords: Set<String>
    var numberJoiners: Set<String>
    /// A joiner written onto the next word (Arabic "و").
    var attachedJoiner: String?

    /// Food words → the catalogue's English names. Empty for English.
    var foods: [VoiceTranslation] = []
    /// Prefixes dropped from a word before it is looked up (the Arabic article).
    var wordPrefixes: [String] = []
    /// Also accept a word a letter or two away from a known one (see `VoiceRuleBook.parse`).
    var tolerant = false
    /// Verbs that start a shopping phrase ("buy"); a short phrase led by one isn't a workout.
    var shoppingVerbs: [String] = []
    /// Regexes that mark a calorie question as being about a food ("in a banana").
    var calorieExclusions: [String] = []
    /// Words that tie a meal's name to the meal ("for", "as"). When set, a meal
    /// word inside a food's name ("snack bar") is left there; nil takes any mention.
    var mealPrepositions: Set<String>?
    /// Words that make the meal's name right after them part of a food
    /// ("sausus pusryčius": dry breakfast, breakfast cereal). Stems end in `*`.
    var mealNotAfter: Set<String> = []
    /// Verbs that end a food phrase, for languages that put the verb last ("食べた").
    var trailingFoodVerbs: [String] = []
    /// The count may follow the name ("卵 2": two eggs, in Japanese order).
    var quantityAfterName = false
    /// Cuts text written without spaces (Chinese, Japanese) into words.
    var segmenter: VoiceSegmenter?

    /// Which language this is (set when the lexicon is put together).
    var language: VoiceLanguage = .english
    /// The sentence being read, cut into words, and as written (languages without spaces; set by `parse`).
    var spokenWords: String?
    var spokenWhole: String?
    /// The newer commands' words: questions, removals, stock, water, weight, reminders…
    var intents = VoiceIntentWords()
    /// Every word the segmenter cuts text into, worked out once (`VoiceLexicon.all`).
    var vocabulary: Set<String> = []
    /// The bundled dictionary's names, for the segmenter (used where no hand-written word fits).
    var dictionaryWords: Set<String> = []

    /// Each language's lexicon, complete: the hand-written words, the newer
    /// intents, the full number words, and (Chinese, Japanese) the vocabulary
    /// the segmenter needs, with the bundled dictionary's names in it.
    static let all: [VoiceLanguage: VoiceLexicon] = {
        var result: [VoiceLanguage: VoiceLexicon] = [:]
        for language in VoiceLanguage.allCases {
            var lexicon = language.baseLexicon
            lexicon.language = language
            lexicon.intents = VoiceIntentWords.words(for: language)
            let more = lexicon.intents
            lexicon.screens += more.screens
            lexicon.fillers += more.fillers
            lexicon.foodVerbs = (lexicon.foodVerbs + more.foodVerbs).sorted { $0.count > $1.count }
            lexicon.trailingFoodVerbs = (lexicon.trailingFoodVerbs + more.closingVerbs).sorted { $0.count > $1.count }
            if !more.separators.isEmpty { lexicon.separators = "(?:" + lexicon.separators + "| (?:" + more.separators + ") )" }
            lexicon.amountRewrites = more.amountRewrites + lexicon.amountRewrites
            lexicon.units.merge(more.units) { _, newer in newer }
            lexicon.oneArticles.formUnion(more.oneArticles)
            lexicon.leadingNoise.formUnion(more.leadingNoise)
            lexicon.trailingNoise.formUnion(more.trailingNoise)
            lexicon.foods = more.foods + lexicon.foods
            lexicon.exercises = more.exercises + lexicon.exercises
            lexicon.exercisePatterns = more.exercisePatterns + lexicon.exercisePatterns
            lexicon.exerciseNoise.formUnion(more.exerciseNoise)
            for meal in more.meals {
                if let index = lexicon.meals.firstIndex(where: { $0.slot == meal.slot }) { lexicon.meals[index].names += meal.names }
            }
            lexicon.workoutNouns.formUnion(more.workoutNouns)
            lexicon.workoutVerbs.formUnion(more.workoutVerbs)
            for kind in more.workoutKinds {
                if let index = lexicon.workoutKinds.firstIndex(where: { $0.kind == kind.kind }) { lexicon.workoutKinds[index].words.formUnion(kind.words) }
            }
            lexicon.cartPatterns += more.cartPatterns
            lexicon.checklistPatterns += more.checklistPatterns
            lexicon.openPatterns += more.openPatterns
            lexicon.screenNoise.formUnion(more.screenNoise)
            lexicon.halfHourPhrases += more.halfHourPhrases
            lexicon.calorieCues += more.calorieCues
            lexicon.numbers.merge(VoiceNumbers.words(for: language)) { hand, _ in hand }
            if lexicon.segmenter != nil {
                lexicon.vocabulary = lexicon.handVocabulary
                lexicon.dictionaryWords = VoiceFoodNames.shared.table(for: language, clean: lexicon.clean).words
            }
            result[language] = lexicon
        }
        return result
    }()

    /// A unit word, and how many of it the word itself says ("كوبين" is two cups).
    func unit(_ word: String) -> (unit: VoiceUnit, count: Double)? {
        if let unit = units[word] { return (unit, 1) }
        if let unit = intents.dualUnits[word] { return (unit, 2) }
        if let scaled = intents.scaledUnits[word] { return scaled }
        return nil
    }

    /// English names said every day that the bundled list may not hold.
    static let everydayNames: Set<String> = Set(VoiceFoodRanker.synonymNames).union([
        "egg", "eggs", "toast", "rice", "pasta", "bread", "butter", "milk", "cheese", "coffee", "tea", "sugar", "honey",
        "salad", "soup", "chicken", "beef", "pork", "fish", "salmon", "tuna", "banana", "apple", "orange", "potato", "potatoes",
        "broccoli", "yogurt", "oatmeal", "cereal", "latte", "bagel", "croissant", "fries", "burger", "pizza", "sandwich",
        "steak", "bacon", "ham", "sausage", "beans", "lentils", "tofu", "avocado", "tomato", "cucumber", "carrot", "onion",
        "cream cheese", "peanut butter", "olive oil", "orange juice", "apple juice", "green beans", "mashed potatoes",
        "scrambled eggs", "fried eggs", "boiled eggs", "chicken breast", "greek yogurt", "cottage cheese", "protein shake",
        "tomato sauce", "maple syrup", "baked beans", "ice cream", "hot dog", "french fries", "whole wheat bread",
    ])

    /// Dishes that take what they are made with as their name ("sandwich with ham" → "ham sandwich").
    static let withHeads: Set<String> = ["sandwich", "soup", "stew", "omelet", "omelette"]

    /// English words that name the kind of dish and come last ("tuna sandwich").
    static let dishHeads: Set<String> = [
        "sandwich", "soup", "salad", "pie", "cake", "juice", "sauce", "curry", "stew", "smoothie", "shake", "syrup",
        "burger", "pizza", "wrap", "roll", "bar", "jam", "oil", "sandwiches", "pancakes", "muffin", "omelette", "omelet",
    ]

    /// Every word the hand-written lexicon knows.
    var handVocabulary: Set<String> {
        var words = Set<String>(segmenter?.extraWords ?? [])
        func hold(_ phrase: String) { phrase.split(separator: " ").forEach { words.insert(String($0)) } }
        (intents.vocabulary + intents.timeNoise + intents.closingVerbs + intents.compounds).forEach(hold)
        intents.timeSlots.forEach { $0.phrases.forEach(hold) }
        intents.interjections.union(intents.sizeWords).union(intents.connectors).forEach(hold)
        intents.dualUnits.keys.forEach(hold)
        intents.scaledUnits.keys.forEach(hold)
        intents.focus.forEach { $0.words.forEach(hold); $0.phrases.forEach(hold) }
        intents.exerciseNoise.forEach(hold)
        // Words the word-by-word patterns are written with ("行って", "购物车").
        for pattern in cartPatterns + checklistPatterns + openPatterns + exercisePatterns + fillers + [separators, intents.joiners] {
            var run = ""
            for char in pattern + " " {
                if VoiceSegmenter.isWrittenWithoutSpaces(char) { run.append(char) } else if !run.isEmpty { words.insert(run); run = "" }
            }
        }
        func add(_ phrase: String) { phrase.split(separator: " ").forEach { words.insert(String($0)) } }
        (foods + exercises).forEach { $0.forms.forEach(add) }
        units.keys.forEach(add)
        numbers.keys.forEach(add)
        hundredWords.forEach(add)
        meals.forEach { $0.names.forEach(add) }
        (foodVerbs + trailingFoodVerbs + shoppingVerbs + workoutPhrases + workoutCues + halfHourPhrases + oneHourPhrases).forEach(add)
        screens.forEach { $0.names.forEach(add) }
        workoutKinds.forEach { $0.words.forEach(add) }
        workoutNouns.union(workoutVerbs).union(leadingNoise).union(trailingNoise).union(screenNoise)
            .union(exerciseNoise).union(ofWords).union(oneArticles).forEach(add)
        (calorieWords + calorieCues).forEach(add)
        return words.filter { !$0.isEmpty && !$0.hasSuffix("*") }
    }

    static let fractionRewrites: [(String, String)] = [
        (#"(?<![\d/.])1/2(?![\d/])"#, "0.5"), (#"(?<![\d/.])1/4(?![\d/])"#, "0.25"),
        (#"(?<![\d/.])3/4(?![\d/])"#, "0.75"), (#"(?<![\d/.])1/3(?![\d/])"#, "0.33"),
    ]

    /// True when `word` is in `set`, either whole or by a stem ending in `*`.
    func matches(_ word: String, _ set: Set<String>) -> Bool {
        if set.contains(word) { return true }
        return set.contains { $0.hasSuffix("*") && word.hasPrefix($0.dropLast()) }
    }

    /// Replaces words this language has a translation for; the rest stay as said
    /// (a product saved under its local name can still be found by it).
    func translate(_ name: String, with table: [VoiceTranslation]) -> String {
        guard !table.isEmpty else { return name }
        return pieces(name.split(separator: " ").map(String.init), table: table, dictionary: false).map(\.text).joined(separator: " ")
    }

    /// Food words in English, piece by piece: each known food name (the hand
    /// lexicon first, then the bundled dictionary) is one piece, and a word
    /// neither knows stays as said.
    func translated(_ words: [String]) -> [(text: String, known: Bool)] {
        pieces(words, table: foods, dictionary: true)
    }

    private func pieces(_ said: [String], table: [VoiceTranslation], dictionary: Bool) -> [(text: String, known: Bool)] {
        let words = said.map(strip)
        let names = dictionary ? VoiceFoodNames.shared.table(for: language, clean: clean) : .empty
        var result: [(text: String, known: Bool)] = []
        var index = 0
        while index < words.count {
            var matched = false
            // Longest run of words first: "griechischer joghurt" before "joghurt".
            for length in stride(from: min(max(3, names.longest), words.count - index), through: 1, by: -1) {
                let run = words[index..<(index + length)].joined(separator: " ")
                let asSaid = said[index..<(index + length)].joined(separator: " ")
                var english = length <= 3 ? table.first(where: { $0.matches(run) })?.english : nil
                if english == nil, dictionary {
                    english = names.english(for: run, language: language) ?? (run == asSaid ? nil : names.english(for: asSaid, language: language))
                }
                if let english {
                    result.append((english, true))
                    index += length
                    matched = true
                    break
                }
            }
            if !matched, dictionary, intents.joinsWords, let joined = unjoined(words[index], table: table, names: names) {
                result.append((joined, true))
                index += 1
                matched = true
            }
            if !matched {
                var guess: String?
                if tolerant {
                    guess = nearest(words[index], in: table) ?? (dictionary ? names.nearest(to: words[index], language: language) : nil)
                }
                result.append((guess ?? words[index], guess != nil))
                index += 1
            }
        }
        return result
    }

    /// A word run together from two known ones, in English: "thunfischsandwich" → "tuna sandwich".
    private func unjoined(_ word: String, table: [VoiceTranslation], names: VoiceFoodNames.Table) -> String? {
        let letters = Array(word)
        guard letters.count >= 8 else { return nil }
        func english(_ part: String) -> String? {
            table.first(where: { $0.matches(part) })?.english ?? names.english(for: part, language: language)
        }
        // The longest first part wins ("apfel|strudel", not "ap|felstrudel").
        for cut in stride(from: letters.count - 3, through: 3, by: -1) {
            let head = String(letters[..<cut]), tail = String(letters[cut...])
            guard let second = english(tail) else { continue }
            // A linking letter between the parts ("linse-n-eintopf", "geburtstag-s-kuchen").
            for first in [head, String(head.dropLast()), String(head.dropLast(2))] where first.count >= 3 {
                if let found = english(first) { return found.replacingOccurrences(of: " breast", with: "") + " " + second }
            }
        }
        return nil
    }

    /// The translation whose one-word form is closest to a misheard word, if any is close enough.
    private func nearest(_ word: String, in table: [VoiceTranslation]) -> String? {
        var best: (english: String, distance: Int)?
        for line in table {
            for form in line.forms where !form.contains(" ") {
                if let distance = VoiceSpelling.near(word, form), distance < best?.distance ?? .max { best = (line.english, distance) }
            }
        }
        return best?.english
    }

    private func strip(_ word: String) -> String {
        for prefix in wordPrefixes where word.hasPrefix(prefix) && word.count >= prefix.count + 3 {
            return String(word.dropFirst(prefix.count))
        }
        return word
    }
}

/// One dictionary line: the forms a word takes, and what the catalogue calls it.
/// A form ending in `*` is a stem ("kiausin*" matches every case ending).
struct VoiceTranslation {
    let forms: [String]
    let english: String

    init(_ english: String, _ forms: String...) {
        self.english = english
        self.forms = forms
    }

    func matches(_ text: String) -> Bool {
        let words = text.split(separator: " ").count
        return forms.contains { form in
            guard form.contains("*") else { return text == form }
            // Stems match word by word, over a run of the same number of words:
            // "vistienos krutinel*", "cepelin* su varsk*".
            let stems = form.split(separator: " ")
            let said = text.split(separator: " ")
            guard stems.count == words else { return false }
            return zip(stems, said).allSatisfy { stem, word in
                stem.hasSuffix("*") ? word.hasPrefix(stem.dropLast()) : word == stem
            }
        }
    }
}

// MARK: - Misheard words

/// How far a heard word may be from a known one and still count as it.
enum VoiceSpelling {

    /// The number of wrong letters between `word` and `form` when that is small
    /// enough to be a mishearing: one for a form of 5 or 6 letters, two for 7 or
    /// more, never for shorter ones. A form ending in `*` is a stem and is
    /// compared with the start of the word. nil when they are the same or too far apart.
    static func near(_ word: String, _ form: String) -> Int? {
        let isStem = form.hasSuffix("*")
        let known = Array(isStem ? String(form.dropLast()) : form)
        let said = Array(word)
        let allowed = known.count >= 7 ? 2 : known.count >= 5 ? 1 : 0
        guard allowed > 0, !known.contains(" "), said.count >= known.count - 1 else { return nil }
        var best = Int.max
        if isStem {
            for length in (known.count - 1)...(known.count + 1) where length <= said.count {
                best = min(best, distance(Array(said.prefix(length)), known))
            }
        } else {
            best = distance(said, known)
        }
        return (1...allowed).contains(best) ? best : nil
    }

    /// Edit distance: letters changed, added or dropped.
    static func distance(_ a: [Character], _ b: [Character]) -> Int {
        if a.isEmpty || b.isEmpty { return max(a.count, b.count) }
        var row = Array(0...b.count)
        for i in 1...a.count {
            var previous = row[0]
            row[0] = i
            for j in 1...b.count {
                let current = row[j]
                row[j] = a[i - 1] == b[j - 1] ? previous : min(previous, row[j], row[j - 1]) + 1
                previous = current
            }
        }
        return row[b.count]
    }
}
