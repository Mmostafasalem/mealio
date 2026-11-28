import XCTest
@testable import smartmarket

/// Measures how much real speech voice commands understand, per language.
///
/// `VoiceCorpus/voice-corpus-<lang>.txt` holds sentences the way people say them
/// (and the way a speech model writes them down), each with what the app should
/// take it to mean:
///
///     category | sentence | expectation [| rare]
///
/// The expectation is a small language: `log: egg*2, toast @breakfast`,
/// `cart: milk`, `list: bread`, `stock: rice*1kg`, `uncart:`/`unlist:`/`unstock:`,
/// `undo`, `amend: 200g`, `ask: caloriesLeft`, `workout: legs 20`, `open: stock`,
/// `water: 500` (ml), `weight: 82` (kg), `exercise: plank`, `remind: 19:00`,
/// `regen`, `recipe: chicken`, `chat`, `multi: A ;; B`. `rare` marks a sentence
/// whose food a dictionary of everyday foods may not hold.
///
/// Every sentence goes through `VoiceRuleBook.parse` and `VoiceCommandRunner.plan`
/// only: no network, no model. A food counts as understood when the plan found
/// the food the English name finds. Results go to the test log and to
/// `/tmp/voice-corpus/results-<lang>.txt`.
@MainActor
final class VoiceCorpusTests: XCTestCase {

    // MARK: The corpus

    struct Food: Equatable {
        var name: String
        var quantity: Double?
        var unit: VoiceUnit?
        /// The catalogue food the plan chose.
        var id: String?
    }

    /// One expected (or understood) command, in a form two of them can be compared in.
    struct Meaning: Equatable {
        var kind: String
        var foods: [Food] = []
        var slot: MealSlot?
        /// Whatever else the kind carries: a topic, a screen, minutes, millilitres.
        var words: [String] = []
        var parts: [Meaning] = []
        /// The plan left something unplaced (a food the catalogue search didn't find).
        var incomplete = false
    }

    struct Line {
        let category: String
        let sentence: String
        let expected: Meaning
        let rare: Bool
    }

    static let units: [String: VoiceUnit] = [
        "g": .gram, "kg": .kilogram, "oz": .ounce, "lb": .pound, "ml": .millilitre, "l": .litre, "cup": .cup,
        "tbsp": .tablespoon, "tsp": .teaspoon, "glass": .glass, "bowl": .bowl, "can": .can, "bottle": .bottle,
        "slice": .slice, "piece": .piece, "handful": .handful, "serving": .serving,
    ]

    static func corpusURL(_ language: VoiceLanguage) -> URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("VoiceCorpus/voice-corpus-\(language.rawValue).txt")
    }

    static func load(_ language: VoiceLanguage) throws -> [Line] {
        let text = try String(contentsOf: corpusURL(language), encoding: .utf8)
        return text.split(separator: "\n").compactMap { raw in
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#") else { return nil }
            let fields = line.components(separatedBy: " | ").map { $0.trimmingCharacters(in: .whitespaces) }
            guard fields.count >= 3 else { return nil }
            return Line(category: fields[0], sentence: fields[1], expected: meaning(fields[2]),
                        rare: fields.count > 3 && fields[3] == "rare")
        }
    }

    /// "egg*2", "rice*1cup", "chicken breast*200g", "toast".
    static func food(_ text: String) -> Food {
        let parts = text.split(separator: "*", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        var food = Food(name: parts[0].lowercased())
        guard parts.count == 2 else { return food }
        let amount = parts[1]
        let number = amount.prefix { $0.isNumber || $0 == "." }
        food.quantity = Double(number)
        let unit = amount.dropFirst(number.count).trimmingCharacters(in: .whitespaces)
        if !unit.isEmpty { food.unit = units[unit] }
        return food
    }

    static func meaning(_ text: String) -> Meaning {
        let text = text.trimmingCharacters(in: .whitespaces)
        guard let colon = text.firstIndex(of: ":") else { return Meaning(kind: text) }
        let kind = String(text[..<colon])
        var rest = text[text.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        switch kind {
        case "multi":
            return Meaning(kind: kind, parts: rest.components(separatedBy: ";;").map(meaning))
        case "log", "stock", "cart", "list", "uncart", "unlist", "unstock":
            var slot: MealSlot?
            if let at = rest.range(of: "@") {
                slot = MealSlot(rawValue: rest[at.upperBound...].trimmingCharacters(in: .whitespaces))
                rest = rest[..<at.lowerBound].trimmingCharacters(in: .whitespaces)
            }
            return Meaning(kind: kind, foods: rest.split(separator: ",").map { food(String($0)) }, slot: slot)
        case "amend":
            return Meaning(kind: kind, foods: [food("x*" + rest)])
        default:
            return Meaning(kind: kind, words: rest.split(separator: " ").map(String.init))
        }
    }

    // MARK: What was understood

    static func number(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String((value * 10).rounded() / 10)
    }

    /// The parsed command and its plan, as a `Meaning`.
    static func understood(_ command: VoiceCommand, plan: VoicePlan) -> Meaning {
        func names(_ kind: String, _ names: [String]) -> Meaning {
            Meaning(kind: kind, foods: names.map { Food(name: $0.lowercased()) })
        }
        func foods(_ matches: [VoiceFoodMatch], _ missing: [String]) -> [Food] {
            matches.map { Food(name: $0.food.name, quantity: $0.phrase.quantity, unit: $0.phrase.unit, id: $0.food.id) }
                + missing.map { Food(name: "?" + $0) }
        }
        switch command {
        case .logFood, .unknown:
            guard case .food(let matches, let missing, let slot) = plan else {
                return Meaning(kind: "unknown")
            }
            var said: MealSlot? = slot
            if case .logFood(_, let named) = command { said = named }
            return Meaning(kind: "log", foods: foods(matches, missing), slot: said, incomplete: !missing.isEmpty)
        case .addToStock:
            guard case .stock(let matches, let missing) = plan else { return Meaning(kind: "unknown") }
            return Meaning(kind: "stock", foods: foods(matches, missing), incomplete: !missing.isEmpty)
        case .addToCart(let items): return names("cart", items)
        case .addToChecklist(let items): return names("list", items)
        case .removeFromCart(let items): return names("uncart", items)
        case .removeFromChecklist(let items): return names("unlist", items)
        case .removeFromStock(let items): return names("unstock", items)
        case .undoLastLog: return Meaning(kind: "undo")
        case .changeLastAmount(let quantity, let unit): return Meaning(kind: "amend", foods: [Food(name: "x", quantity: quantity, unit: unit)])
        case .startWorkout(let kind, let minutes):
            return Meaning(kind: "workout", words: [kind?.rawValue, minutes.map(String.init)].compactMap { $0 })
        case .startFocus(let focus, let minutes):
            return Meaning(kind: "workout", words: [focus.rawValue, minutes.map(String.init)].compactMap { $0 })
        case .open(let screen): return Meaning(kind: "open", words: [screen.rawValue])
        case .showExercise(let name): return Meaning(kind: "exercise", words: name.lowercased().split(separator: " ").map(String.init))
        case .caloriesLeft: return Meaning(kind: "ask", words: ["caloriesLeft"])
        case .ask(let question):
            let topic: String
            switch question {
            case .caloriesLeft: topic = "caloriesLeft"
            case .caloriesEaten: topic = "caloriesEaten"
            case .protein: topic = "protein"
            case .carbs: topic = "carbs"
            case .fat: topic = "fat"
            case .water: topic = "water"
            case .weight: topic = "weight"
            case .streak: topic = "streak"
            case .stock: topic = "stock"
            case .cartTotal: topic = "cartTotal"
            case .budgetLeft: topic = "budgetLeft"
            case .planned(let slot): topic = "planned" + (slot.map { "@" + $0.rawValue } ?? "")
            }
            return Meaning(kind: "ask", words: [topic])
        case .logWater(let millilitres): return Meaning(kind: "water", words: [number(millilitres)])
        case .logWeight(let kilograms): return Meaning(kind: "weight", words: [number(kilograms)])
        case .setReminder(_, let hour, let minute): return Meaning(kind: "remind", words: [String(format: "%02d:%02d", hour, minute)])
        case .regeneratePlan: return Meaning(kind: "regen")
        case .findRecipe(let words): return Meaning(kind: "recipe", words: words.split(separator: " ").map(String.init))
        case .chat: return Meaning(kind: "chat")
        case .multiple(let commands):
            var plans: [VoicePlan] = []
            if case .several(let parts) = plan { plans = parts }
            guard plans.count == commands.count else { return Meaning(kind: "unknown") }
            return Meaning(kind: "multi", parts: zip(commands, plans).map { understood($0, plan: $1) })
        }
    }

    // MARK: Comparing

    private static var topFoods: [String: Set<String>] = [:]

    /// The foods Nourlo's catalogue puts first for an English name (said in the
    /// singular or the plural): any of the top three counts as understood.
    static func catalogueIDs(for name: String) -> Set<String> {
        if let known = topFoods[name] { return known }
        var ids = Set(VoiceFoodRanker.foods(for: name, recentIDs: []).prefix(3).map(\.id))
        let singular = name.split(separator: " ").map { IntentSearch.singular(String($0)) }.joined(separator: " ")
        if singular != name { ids.formUnion(VoiceFoodRanker.foods(for: singular, recentIDs: []).prefix(3).map(\.id)) }
        topFoods[name] = ids
        return ids
    }

    static func catalogueID(for name: String) -> String? { catalogueIDs(for: name).sorted().first }

    /// "Eggs" and "egg", "push-ups" and "push up" are the same words.
    static func plain(_ name: String) -> String {
        IntentSearch.words(name.replacingOccurrences(of: "-", with: " ")).map(IntentSearch.singular).joined(separator: " ")
    }

    static func sameAmount(_ expected: Food, _ got: Food) -> Bool {
        // A cup and a glass of a drink are the same thing said two ways; a piece is a plain count.
        func unit(_ unit: VoiceUnit?) -> VoiceUnit? { unit == .cup ? .glass : unit == .piece ? nil : unit }
        guard unit(expected.unit) == unit(got.unit) else { return false }
        switch (expected.quantity, got.quantity) {
        case (nil, nil), (nil, 1?), (1?, nil): return true
        case let (a?, b?): return abs(a - b) < 0.011
        default: return false
        }
    }

    static func matches(_ expected: Meaning, _ got: Meaning, language: VoiceLanguage) -> Bool {
        guard expected.kind == got.kind else { return false }
        switch expected.kind {
        case "multi":
            return expected.parts.count == got.parts.count
                && zip(expected.parts, got.parts).allSatisfy { matches($0, $1, language: language) }
        case "log":
            guard !got.incomplete, expected.foods.count == got.foods.count else { return false }
            if let slot = expected.slot, slot != got.slot { return false }
            return zip(expected.foods, got.foods).allSatisfy { want, found in
                guard sameAmount(want, found) else { return false }
                // The plan's food is one the English name finds.
                guard let id = found.id else { return false }
                return catalogueIDs(for: want.name).contains(id)
            }
        case "stock":
            guard !got.incomplete, expected.foods.count == got.foods.count else { return false }
            return zip(expected.foods, got.foods).allSatisfy { want, found in
                guard sameAmount(want, found), let id = found.id else { return false }
                return catalogueIDs(for: want.name).contains(id)
            }
        case "cart", "uncart", "unstock":
            guard expected.foods.count == got.foods.count else { return false }
            return zip(expected.foods, got.foods).allSatisfy { want, found in
                plain(want.name) == plain(found.name) || !catalogueIDs(for: want.name).isDisjoint(with: catalogueIDs(for: found.name))
            }
        case "list", "unlist":
            // The checklist keeps the person's own words, so only English names can be compared.
            guard expected.foods.count == got.foods.count else { return false }
            guard language == .english else { return true }
            return zip(expected.foods, got.foods).allSatisfy { plain($0.name) == plain($1.name) }
        case "amend":
            return expected.foods.first.map { want in got.foods.first.map { sameAmount(want, $0) } ?? false } ?? false
        case "water", "weight":
            guard let want = expected.words.first.flatMap(Double.init), let found = got.words.first.flatMap(Double.init) else { return false }
            return abs(want - found) <= (expected.kind == "weight" ? 0.11 : 1)
        case "exercise":
            return plain(expected.words.joined(separator: " ")) == plain(got.words.joined(separator: " "))
        case "recipe":
            return Set(expected.words.map(plain)).isSubset(of: Set(got.words.map(plain)))
        case "remind":
            return expected.words.first == got.words.first
        default:
            return expected.words == got.words
        }
    }

    static func describe(_ meaning: Meaning) -> String {
        if meaning.kind == "multi" { return "multi: " + meaning.parts.map(describe).joined(separator: " ;; ") }
        var text = meaning.kind
        let foods = meaning.foods.map { food -> String in
            var item = food.name
            if let quantity = food.quantity { item += "*" + number(quantity) }
            if let unit = food.unit { item += (food.quantity == nil ? "*" : "") + unit.rawValue }
            return item
        }
        if !foods.isEmpty { text += ": " + foods.joined(separator: ", ") }
        if !meaning.words.isEmpty { text += ": " + meaning.words.joined(separator: " ") }
        if let slot = meaning.slot { text += " @" + slot.rawValue }
        return text
    }

    private static var searched: [String: [NutritionFood]] = [:]

    /// The app's food search, remembered: the corpus asks for the same foods many times.
    static func search(_ name: String) -> [NutritionFood] {
        if let known = searched[name] { return known }
        let foods = VoiceFoodRanker.foods(for: name, recentIDs: [])
        searched[name] = foods
        return foods
    }

    // MARK: Scoring

    struct Score {
        var passed = 0
        var total = 0
        var rate: Double { total == 0 ? 1 : Double(passed) / Double(total) }
        var text: String { "\(passed)/\(total) (\(Int((rate * 100).rounded()))%)" }
        mutating func add(_ ok: Bool) { total += 1; if ok { passed += 1 } }
    }

    struct Report {
        var overall = Score()
        /// Sentences whose foods are everyday ones (not marked `rare`).
        var covered = Score()
        var byCategory: [String: Score] = [:]
        var failures: [String] = []
    }

    static let categories = ["log1", "logN", "amount", "regional", "colloquial", "slot", "correct", "cart", "remove",
                             "question", "workout", "nav", "body", "exercise", "chat", "multi", "other"]

    static func run(_ language: VoiceLanguage) throws -> Report {
        var report = Report()
        // A fixed time of day, so "no meal said" doesn't depend on when the test runs.
        let noon = Calendar.current.date(bySettingHour: 12, minute: 30, second: 0, of: Date()) ?? Date()
        for line in try load(language) {
            let command = VoiceRuleBook.parse(line.sentence, language: language)
            // The same search the app uses, without this simulator's own logging history.
            let plan = VoiceCommandRunner.plan(for: command, language: language, now: noon, search: search)
            let got = understood(command, plan: plan)
            let ok = matches(line.expected, got, language: language)
            report.overall.add(ok)
            if !line.rare { report.covered.add(ok) }
            report.byCategory[line.category, default: Score()].add(ok)
            if !ok {
                report.failures.append("[\(line.category)\(line.rare ? ", rare" : "")] \(line.sentence)\n    expected \(describe(line.expected))\n    got      \(describe(got))")
            }
        }
        return report
    }

    /// The pass rate for every language and category. Prints a table; the floor
    /// each language must stay above is in `floors`.
    func testCorpusPassRates() throws {
        var table = "\nVoice corpus (rules only, no AI, no network)\n"
        table += "lang  overall          everyday foods   " + Self.categories.joined(separator: " ") + "\n"
        var reports: [(VoiceLanguage, Report)] = []
        // `TEST_RUNNER_VOICE_LANGS=de,fr xcodebuild test …` runs only those languages (and skips the floors).
        let only = ProcessInfo.processInfo.environment["VOICE_LANGS"].flatMap { $0.isEmpty ? nil : Set($0.split(separator: ",").map(String.init)) }
        for language in VoiceLanguage.allCases where only?.contains(language.rawValue) ?? true {
            let report = try Self.run(language)
            reports.append((language, report))
            XCTAssertGreaterThanOrEqual(report.overall.total, 80, "\(language.rawValue): the corpus needs at least 80 sentences")
            let cells = Self.categories.map { name -> String in
                let score = report.byCategory[name] ?? Score()
                return "\(score.passed)/\(score.total)".padding(toLength: max(name.count, 5), withPad: " ", startingAt: 0)
            }
            table += language.rawValue.padding(toLength: 6, withPad: " ", startingAt: 0)
                + report.overall.text.padding(toLength: 17, withPad: " ", startingAt: 0)
                + report.covered.text.padding(toLength: 17, withPad: " ", startingAt: 0)
                + cells.joined(separator: " ") + "\n"
            let folder = URL(fileURLWithPath: "/tmp/voice-corpus")
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let body = "\(language.rawValue): overall \(report.overall.text), everyday foods \(report.covered.text)\n\n"
                + report.failures.joined(separator: "\n")
            try? body.write(to: folder.appendingPathComponent("results-\(language.rawValue).txt"), atomically: true, encoding: .utf8)
        }
        print(table)
        try? table.write(to: URL(fileURLWithPath: "/tmp/voice-corpus/summary.txt"), atomically: true, encoding: .utf8)
        for (language, report) in reports {
            let floor = Self.floors[language] ?? (0.8, 0.9)
            XCTAssertGreaterThanOrEqual(report.overall.rate, floor.overall, "\(language.rawValue) overall: \(report.overall.text)")
            XCTAssertGreaterThanOrEqual(report.covered.rate, floor.covered, "\(language.rawValue) everyday foods: \(report.covered.text)")
        }
    }

    /// The floors, just under the rates of 28 Nov 2026 (overall, everyday foods), so
    /// a change that loses understood sentences fails. Raise them when the rates rise.
    static let floors: [VoiceLanguage: (overall: Double, covered: Double)] = [
        .english: (0.94, 0.95), .german: (0.87, 0.92), .spanish: (0.86, 0.91), .french: (0.89, 0.92), .russian: (0.95, 0.96),
        .lithuanian: (0.95, 0.97), .arabic: (0.92, 0.93), .chinese: (0.93, 0.97), .japanese: (0.95, 0.98),
    ]
}
