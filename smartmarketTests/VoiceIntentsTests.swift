import XCTest
@testable import smartmarket

/// The commands added in November 2026: removals, My Stock, undo and corrections,
/// questions, water, weight, reminders, named training days, recipes, several
/// commands in one sentence, the bundled food dictionary and the hand-off to chat.
@MainActor
final class VoiceIntentsTests: XCTestCase {

    private func parse(_ text: String, _ language: VoiceLanguage = .english) -> VoiceCommand {
        VoiceRuleBook.parse(text, language: language)
    }

    private func food(_ name: String, _ quantity: Double? = nil, _ unit: VoiceUnit? = nil) -> VoiceFoodPhrase {
        VoiceFoodPhrase(name: name, quantity: quantity, unit: unit)
    }

    // MARK: Parsing

    func testRemovalsAndStock() {
        XCTAssertEqual(parse("remove milk from my cart"), .removeFromCart(["milk"]))
        XCTAssertEqual(parse("take the bread off my shopping list"), .removeFromChecklist(["bread"]))
        XCTAssertEqual(parse("delete eggs from my stock"), .removeFromStock(["eggs"]))
        XCTAssertEqual(parse("add ten eggs and two litres of milk to my stock"), .addToStock([food("eggs", 10), food("milk", 2, .litre)]))
        XCTAssertEqual(parse("I bought a kilo of rice"), .addToStock([food("rice", 1, .kilogram)]))
        // Adding to the cart still adds to the cart.
        XCTAssertEqual(parse("add milk to my cart"), .addToCart(["milk"]))
    }

    func testUndoAndCorrections() {
        XCTAssertEqual(parse("undo that"), .undoLastLog)
        XCTAssertEqual(parse("delete the last thing I logged"), .undoLastLog)
        XCTAssertEqual(parse("no, make that three"), .changeLastAmount(quantity: 3, unit: nil))
        XCTAssertEqual(parse("actually it was 200 grams"), .changeLastAmount(quantity: 200, unit: .gram))
        XCTAssertEqual(parse("Nein, mach drei draus", .german), .changeLastAmount(quantity: 3, unit: nil))
        XCTAssertEqual(parse("Deshaz eso", .spanish), .undoLastLog)
    }

    func testQuestions() {
        XCTAssertEqual(parse("how many calories do I have left"), .caloriesLeft)
        XCTAssertEqual(parse("how much protein have I had today"), .ask(.protein))
        XCTAssertEqual(parse("how many calories have I eaten today"), .ask(.caloriesEaten))
        XCTAssertEqual(parse("what's for dinner"), .ask(.planned(.dinner)))
        XCTAssertEqual(parse("how much is my cart"), .ask(.cartTotal))
        XCTAssertEqual(parse("how much budget do I have left"), .ask(.budgetLeft))
        XCTAssertEqual(parse("what's my streak"), .ask(.streak))
        XCTAssertEqual(parse("how much water did I drink today"), .ask(.water))
        XCTAssertEqual(parse("what do I have in stock"), .ask(.stock))
        XCTAssertEqual(parse("Wie viel Eiweiß hatte ich heute", .german), .ask(.protein))
        XCTAssertEqual(parse("¿Cuánta proteína llevo hoy?", .spanish), .ask(.protein))
        XCTAssertEqual(parse("Сколько белка я съел сегодня?", .russian), .ask(.protein))
        XCTAssertEqual(parse("Kiek baltymų šiandien suvalgiau?", .lithuanian), .ask(.protein))
        XCTAssertEqual(parse("今天吃了多少蛋白质", .chinese), .ask(.protein))
        // A question about a food is not a question about today.
        XCTAssertNotEqual(parse("how many calories in a banana"), .caloriesLeft)
    }

    func testWaterAndWeight() {
        XCTAssertEqual(parse("I drank two glasses of water"), .logWater(millilitres: 500))
        XCTAssertEqual(parse("log a bottle of water"), .logWater(millilitres: 500))
        XCTAssertEqual(parse("I weigh 82 kilos"), .logWeight(kilograms: 82))
        XCTAssertEqual(parse("my weight is 180 pounds"), .logWeight(kilograms: 81.6))
        XCTAssertEqual(parse("Ich wiege 74,5 Kilo", .german), .logWeight(kilograms: 74.5))
        XCTAssertEqual(parse("我喝了两杯水", .chinese), .logWater(millilitres: 500))
        // Water beside food is still a food log.
        if case .logFood(let items, _) = parse("I had a sandwich and a glass of water") { XCTAssertEqual(items.count, 2) } else { XCTFail("expected a food log") }
    }

    func testRemindersTakeTheMealAndTheTime() {
        XCTAssertEqual(parse("remind me to log dinner at 7"), .setReminder(kind: .dinner, hour: 19, minute: 0))
        XCTAssertEqual(parse("remind me to log breakfast at 8 am"), .setReminder(kind: .breakfast, hour: 8, minute: 0))
        XCTAssertEqual(parse("remind me to work out at half past six"), .setReminder(kind: .workout, hour: 18, minute: 30))
        XCTAssertEqual(parse("rappelle-moi de noter mon dîner à 19 heures 30", .french), .setReminder(kind: .dinner, hour: 19, minute: 30))
        // "Remind me to buy…" has no time: it is still a checklist item.
        XCTAssertEqual(parse("remind me to buy milk"), .addToChecklist(["milk"]))
    }

    func testNamedWorkoutsPlanRecipesAndScreens() {
        XCTAssertEqual(parse("leg day"), .startFocus(.legs, minutes: nil))
        XCTAssertEqual(parse("start a push workout"), .startFocus(.push, minutes: nil))
        XCTAssertEqual(parse("start a full body workout at home for half an hour"), .startFocus(.fullBody, minutes: 30))
        XCTAssertEqual(parse("start a 20 minute run"), .startWorkout(kind: .cardio, minutes: 20))
        // Chicken legs are food.
        if case .startFocus = parse("I ate chicken legs") { XCTFail("chicken legs is not leg day") }
        XCTAssertEqual(parse("make me a new meal plan"), .regeneratePlan)
        XCTAssertEqual(parse("find a recipe with chicken"), .findRecipe("chicken"))
        XCTAssertEqual(parse("open my stock"), .open(.stock))
        XCTAssertEqual(parse("show my insights"), .open(.insights))
        XCTAssertEqual(parse("what can I cook"), .open(.cook))
        XCTAssertEqual(parse("take me to my training progress"), .open(.progress))
        XCTAssertEqual(parse("open reminders"), .open(.reminders))
    }

    func testSeveralCommandsInOneSentence() {
        XCTAssertEqual(parse("log a banana and add milk to my cart"), .multiple([.logFood(items: [food("banana")], slot: nil), .addToCart(["milk"])]))
        XCTAssertEqual(parse("add bread to my shopping list and open my cart"), .multiple([.addToChecklist(["bread"]), .open(.cart)]))
        XCTAssertEqual(parse("I had two eggs for breakfast and I drank a glass of water"),
                       .multiple([.logFood(items: [food("eggs", 2)], slot: .breakfast), .logWater(millilitres: 250)]))
        // A list joined by "and" stays one command.
        XCTAssertEqual(parse("add milk and eggs to my cart"), .addToCart(["milk", "eggs"]))
        XCTAssertEqual(parse("Füge Milch und Eier zum Warenkorb hinzu", .german), .addToCart(["milk", "egg"]))
    }

    func testQuestionsTheRulesCannotAnswerGoToChat() {
        for text in ["is rice healthy", "tell me a joke", "why am I always hungry at night"] {
            guard case .chat = parse(text) else { return XCTFail("\(text) should go to chat, got \(parse(text))") }
        }
        guard case .chat = parse("Ist Reis gesund?", .german) else { return XCTFail("German question") }
    }

    // MARK: Foods

    func testFoodsSaidWithoutAPause() {
        XCTAssertEqual(parse("log chicken breast rice and broccoli for lunch"),
                       .logFood(items: [food("chicken breast"), food("rice"), food("broccoli")], slot: .lunch))
        XCTAssertEqual(parse("I had a coffee with milk and two sugars"), .logFood(items: [food("coffee"), food("milk"), food("sugars", 2)], slot: nil))
        // Dishes named with "and" stay whole, and a dish stays one food.
        XCTAssertEqual(parse("I ate mac and cheese"), .logFood(items: [food("mac and cheese")], slot: nil))
        XCTAssertEqual(parse("I had a tuna sandwich"), .logFood(items: [food("tuna sandwich")], slot: nil))
        XCTAssertEqual(parse("this morning I had scrambled eggs"), .logFood(items: [food("scrambled eggs")], slot: .breakfast))
        XCTAssertEqual(parse("two hundred and fifty grams of yoghurt"), .logFood(items: [food("yogurt", 250, .gram)], slot: nil))
    }

    func testTheBundledDictionaryKnowsCaseEndingsAndMisheardWords() {
        let names = VoiceFoodNames(names: ["lt": ["avinžirniai": "chickpea", "saldžioji bulvė": "sweet potato"], "de": ["Thunfisch": "tuna"]],
                                   english: ["chickpeas", "sweet potato", "tuna"])
        let lithuanian = names.table(for: .lithuanian, clean: VoiceLanguage.lithuanian.lexicon.clean)
        XCTAssertEqual(lithuanian.english(for: "avinzirniai", language: .lithuanian), "chickpea")
        // Another case of the same word, and two words by stem.
        XCTAssertEqual(lithuanian.english(for: "avinzirniu", language: .lithuanian), "chickpea")
        XCTAssertEqual(lithuanian.english(for: "saldziosios bulves", language: .lithuanian), "sweet potato")
        XCTAssertNil(lithuanian.english(for: "automobilis", language: .lithuanian))
        // A letter out ("avinžirnai"): the stem is the same, so the nearest name is that one.
        XCTAssertEqual(lithuanian.nearest(to: "avinzirnai", language: .lithuanian), "chickpea")
        // A misheard letter: only the tolerant reading takes it.
        XCTAssertNil(lithuanian.english(for: "avinzirmiai", language: .lithuanian))
        XCTAssertEqual(lithuanian.nearest(to: "avinzirmiai", language: .lithuanian), "chickpea")
        XCTAssertNil(lithuanian.nearest(to: "automobilis", language: .lithuanian))
        XCTAssertTrue(names.englishNames.contains("chickpea"))
    }

    func testTheBundledDictionaryIsInTheApp() {
        for language in VoiceLanguage.allCases where language != .english {
            XCTAssertGreaterThanOrEqual(VoiceFoodNames.shared.count(for: language), 1500, "\(language.rawValue)")
        }
        // Words the hand lexicons don't hold, with the English name the dictionary gives (checked against the food list).
        if case .logFood(let items, _) = parse("Suvalgiau avinžirnių", .lithuanian) { XCTAssertEqual(items.first?.name, "chickpeas") } else { XCTFail("lt") }
        if case .logFood(let items, _) = parse("Ich habe Rosenkohl gegessen", .german) { XCTAssertEqual(items.first?.name, "brussels sprout") } else { XCTFail("de") }
    }

    func testEveryLexiconLoads() {
        // A duplicate key in a lexicon's dictionary literal would trap here.
        for language in VoiceLanguage.allCases {
            let lexicon = language.lexicon
            XCTAssertFalse(lexicon.intents.undo.isEmpty, language.rawValue)
            XCTAssertFalse(lexicon.intents.questions.isEmpty, language.rawValue)
            // Every pattern is a regular expression that compiles.
            let intents = lexicon.intents
            let patterns = intents.undo + intents.amend + intents.planned + intents.weight + intents.removeFromCart + intents.removeFromChecklist
                + intents.removeFromStock + intents.stockAdd + intents.regenerate + intents.recipe + intents.reminder + intents.clock + intents.chat
                + intents.questions.flatMap(\.patterns) + intents.phraseScreens.flatMap(\.patterns) + [intents.joiners, lexicon.separators]
                + lexicon.cartPatterns + lexicon.checklistPatterns + lexicon.openPatterns + lexicon.exercisePatterns + lexicon.fillers
                + lexicon.amountRewrites.map(\.0)
            for pattern in patterns where !pattern.isEmpty {
                XCTAssertNotNil(try? NSRegularExpression(pattern: pattern), "\(language.rawValue): \(pattern)")
            }
        }
    }

    // MARK: Doing them

    func testWaterIsCountedAndUndone() {
        let before = WaterStore.shared.millilitres()
        let outcome = VoiceCommandRunner.perform(.water(millilitres: 500))
        XCTAssertEqual(WaterStore.shared.millilitres(), before + 500)
        XCTAssertNotNil(outcome.answer)
        outcome.undo?()
        XCTAssertEqual(WaterStore.shared.millilitres(), before)
    }

    func testStockIsAddedRemovedAndUndone() throws {
        let store = StockStore.shared
        let before = store.items.map(\.id)
        let plan = VoiceCommandRunner.plan(for: .addToStock([food("rice", 1, .kilogram)]))
        guard case .stock(let matches, let missing) = plan else { return XCTFail("expected a stock plan") }
        XCTAssertEqual(missing, [])
        XCTAssertEqual(matches.first?.amount, 1000)
        let added = VoiceCommandRunner.perform(plan)
        XCTAssertEqual(store.items.count, before.count + 1)
        // "Remove rice from my stock" finds it.
        guard case .removeStock(let items, _) = VoiceCommandRunner.plan(for: .removeFromStock(["rice"])) else { return XCTFail("expected a removal") }
        XCTAssertFalse(items.isEmpty)
        added.undo?()
        XCTAssertEqual(store.items.map(\.id), before)
    }

    func testTheLastLogIsChangedAndUndone() throws {
        let log = FoodLogStore.shared
        let food = try XCTUnwrap(VoiceFoodRanker.foods(for: "egg", recentIDs: []).first)
        let entry = FoodLogEntry(nutritionFood: food, slot: .breakfast, amount: 100)
        log.add(entry, takeFromStock: false)
        defer { log.ownEntries(on: Date()).filter { $0.foodId == food.id && $0.id != entry.id }.forEach(log.remove); log.remove(entry) }

        guard case .amendLog(let last, let amount) = VoiceCommandRunner.plan(for: .changeLastAmount(quantity: 3, unit: nil)) else { return XCTFail("expected a change") }
        XCTAssertEqual(last.id, entry.id)
        XCTAssertEqual(amount, 150)                         // three eggs
        let changed = VoiceCommandRunner.perform(.amendLog(entry: last, amount: amount))
        XCTAssertEqual(log.ownEntries(on: Date()).last?.amount, 150)
        changed.undo?()
        XCTAssertEqual(log.ownEntries(on: Date()).last?.id, entry.id)

        guard case .undoLog(let removing) = VoiceCommandRunner.plan(for: .undoLastLog) else { return XCTFail("expected an undo") }
        let removed = VoiceCommandRunner.perform(.undoLog(removing))
        XCTAssertFalse(log.ownEntries(on: Date()).contains { $0.id == entry.id })
        removed.undo?()
        XCTAssertTrue(log.ownEntries(on: Date()).contains { $0.id == entry.id })
    }

    func testAnswersHaveANumberAndASentenceInTheVoiceLanguage() {
        for language in VoiceLanguage.allCases {
            for question in [VoiceQuestion.caloriesLeft, .caloriesEaten, .protein, .water, .weight, .streak, .cartTotal, .budgetLeft, .stock, .planned(.dinner)] {
                let answer = VoiceAnswers.answer(question, language: language)
                XCTAssertFalse(answer.value.isEmpty, "\(language.rawValue) \(question)")
                XCTAssertFalse(answer.spoken.isEmpty, "\(language.rawValue) \(question)")
            }
        }
        guard case .reply = VoiceCommandRunner.plan(for: .ask(.protein)) else { return XCTFail("a question gets a reply") }
    }

    func testSeveralPlansRunTogetherAndUndoTogether() {
        let before = WaterStore.shared.millilitres()
        let plan = VoiceCommandRunner.plan(for: .multiple([.logWater(millilitres: 250), .logWater(millilitres: 250)]))
        guard case .several(let parts) = plan else { return XCTFail("expected several") }
        XCTAssertEqual(parts.count, 2)
        let outcome = VoiceCommandRunner.perform(plan)
        XCTAssertEqual(WaterStore.shared.millilitres(), before + 500)
        outcome.undo?()
        XCTAssertEqual(WaterStore.shared.millilitres(), before)
    }

    func testAWordThatFindsNothingGetsSuggestions() {
        XCTAssertFalse(VoiceFoodRanker.suggestions(for: "brocoli").isEmpty)
        XCTAssertLessThanOrEqual(VoiceFoodRanker.suggestions(for: "chicken something").count, 3)
    }

    // MARK: Nourlo's own AI

    func testTheChatRequestCarriesOnlyTheSentence() throws {
        XCTAssertLessThanOrEqual(VoiceAIReply.chatInstructions.count, 2000, "the chat service cuts a turn at 2,000 characters")
        let request = NourloVoiceAI.request(for: "j'ai mangé une ratatouille")
        XCTAssertTrue(request.message.hasSuffix("j'ai mangé une ratatouille"))
        XCTAssertEqual(request.history.count, 2)
        // No profile, log or stock goes with it.
        XCTAssertEqual(request.userContext.favoriteFoods, [])
        XCTAssertTrue(request.userContext.stock.isEmpty)
        XCTAssertNil(request.userContext.remainingToday)
        // The primer the service is shown is itself a valid reply.
        XCTAssertNotNil(VoiceAIReply.parse(request.history[1].content))
    }

    func testRepliesFromNourloAIBecomeTheNewCommands() {
        func reply(_ intent: String, extra: String = "") -> VoiceCommand? {
            VoiceAIReply.parse("{\"intent\":\"\(intent)\",\"foods\":[{\"name\":\"Rice\",\"quantity\":1,\"unit\":\"kilogram\"}],\"meal\":\"none\",\"items\":[\"milk\"],\"workout_kind\":\"none\",\"minutes\":0,\"screen\":\"none\",\"exercise\":\"\"\(extra)}")?.command
        }
        XCTAssertEqual(reply("add_to_stock"), .addToStock([food("rice", 1, .kilogram)]))
        XCTAssertEqual(reply("remove_from_cart"), .removeFromCart(["milk", "rice"]))
        XCTAssertEqual(reply("undo_last"), .undoLastLog)
        XCTAssertEqual(reply("log_water", extra: ",\"amount\":500"), .logWater(millilitres: 500))
        XCTAssertEqual(reply("log_weight", extra: ",\"amount\":82.04"), .logWeight(kilograms: 82))
        // Without an amount there is nothing to log; older replies (no "amount") still read.
        XCTAssertNil(reply("log_water"))
        XCTAssertEqual(VoiceInterpreter.Source.nourloAI.note, "Understood with Nourlo AI · 1 credit")
    }
}
