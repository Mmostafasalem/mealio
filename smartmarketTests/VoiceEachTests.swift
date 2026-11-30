import XCTest
@testable import smartmarket

/// "Two burgers, each with a tablespoon of mayo" is two tablespoons (UX review N01):
/// a word for "each" after a counted food multiplies what goes with every one;
/// "in total" keeps the amount as said, and so does a sentence that says neither.
@MainActor
final class VoiceEachTests: XCTestCase {

    private struct Amount: Equatable, CustomStringConvertible {
        var quantity: Double?
        var unit: VoiceUnit?
        var description: String { "\(quantity.map { "\($0)" } ?? "-") \(unit?.rawValue ?? "")" }
    }

    private func amount(_ quantity: Double?, _ unit: VoiceUnit? = nil) -> Amount { Amount(quantity: quantity, unit: unit) }

    /// The amounts of the foods a sentence logs, in order (names are checked elsewhere).
    private func amounts(_ text: String, _ language: VoiceLanguage, file: StaticString = #filePath, line: UInt = #line) -> [Amount] {
        let command = VoiceRuleBook.parse(text, language: language)
        guard case .logFood(let items, _) = command else {
            XCTFail("expected food for \"\(text)\", got \(command)", file: file, line: line)
            return []
        }
        return items.map { Amount(quantity: $0.quantity, unit: $0.unit) }
    }

    private func check(_ language: VoiceLanguage, _ cases: [(String, [Amount])], file: StaticString = #filePath, line: UInt = #line) {
        for (text, expected) in cases {
            let command = VoiceRuleBook.parse(text, language: language)
            XCTAssertEqual(amounts(text, language, file: file, line: line), expected, "\(text) → \(command)", file: file, line: line)
        }
    }

    // MARK: English

    func testEnglish() {
        let each = [amount(2), amount(2, .tablespoon)]
        let once = [amount(2), amount(1, .tablespoon)]
        check(.english, [
            ("Two burgers, each with one tablespoon of mayo", each),
            ("two burgers each with a tablespoon of mayo", each),
            ("log two burgers, both with a tablespoon of mayo", each),
            ("two burgers with a tablespoon of mayo each", each),
            ("two burgers with a tablespoon of mayo apiece", each),
            ("two burgers with a tablespoon of mayo per burger", each),
            ("two burgers with a tablespoon of mayo on each", each),
            ("two burgers with a tablespoon of mayo on each one", each),
            // Said for all of them, or not said: as said.
            ("Two burgers with one tablespoon of mayo in total", once),
            ("two burgers with a tablespoon of mayo altogether", once),
            ("two burgers with a tablespoon of mayo", once),
            ("two burgers and a tablespoon of mayo", once),
        ])
        // Everything said with them is for each one; a pause ends it.
        check(.english, [
            ("three pancakes each with a teaspoon of honey and 10 grams of butter",
             [amount(3), amount(3, .teaspoon), amount(30, .gram)]),
            ("two burgers, each with a tablespoon of mayo, and a can of cola",
             [amount(2), amount(2, .tablespoon), amount(1, .can)]),
            // Something weighed isn't counted.
            ("200 grams of pasta with a tablespoon of pesto each", [amount(200, .gram), amount(1, .tablespoon)]),
        ])
    }

    /// "2 tbsp · about 30 g", with the digits the phone writes.
    private func spoons(_ count: Double, _ grams: Double, _ food: NutritionFood) -> String {
        "\(count.formatted(.number.precision(.fractionLength(0...2)))) tbsp · about \(LogFoodSheet.amountText(grams, basis: food.basis))"
    }

    /// The review card shows what will be saved: two tablespoons, about 30 g.
    func testTheReviewCardShowsTheMultipliedAmount() {
        let plan = VoiceCommandRunner.plan(for: VoiceRuleBook.parse("Two burgers, each with one tablespoon of mayo"))
        guard case .food(let matches, _, _) = plan else { return XCTFail("expected a food plan, got \(plan)") }
        guard let mayo = matches.first(where: { $0.phrase.unit == .tablespoon }) else { return XCTFail("no mayo in \(matches.map(\.food.name))") }
        XCTAssertEqual(mayo.amount, 30, accuracy: 0.01, mayo.food.name)
        XCTAssertEqual(mayo.count, 2)
        XCTAssertTrue(mayo.summary.hasPrefix(spoons(2, 30, mayo.food)), mayo.summary)

        let total = VoiceCommandRunner.plan(for: VoiceRuleBook.parse("Two burgers with one tablespoon of mayo in total"))
        guard case .food(let others, _, _) = total, let once = others.first(where: { $0.phrase.unit == .tablespoon }) else {
            return XCTFail("expected mayo in \(total)")
        }
        XCTAssertEqual(once.amount, 15, accuracy: 0.01)
        XCTAssertTrue(once.summary.hasPrefix(spoons(1, 15, once.food)), once.summary)
    }

    // MARK: Other languages

    func testGerman() {
        let each = [amount(2), amount(2, .tablespoon)]
        check(.german, [
            ("zwei Burger mit je einem Esslöffel Mayo", each),
            ("zwei Burger, jeweils mit einem Esslöffel Mayo", each),
            ("zwei Burger mit einem Esslöffel Mayo pro Burger", each),
            ("zwei Burger, beide mit einem Esslöffel Mayo", each),
            ("zwei Burger mit einem Esslöffel Mayo insgesamt", [amount(2), amount(1, .tablespoon)]),
            ("zwei Burger mit einem Esslöffel Mayo", [amount(2), amount(1, .tablespoon)]),
        ])
    }

    func testSpanish() {
        let each = [amount(2), amount(2, .tablespoon)]
        check(.spanish, [
            ("dos hamburguesas, cada una con una cucharada de mayonesa", each),
            ("dos hamburguesas con una cucharada de mayonesa cada una", each),
            ("dos hamburguesas con una cucharada de mayonesa por hamburguesa", each),
            ("dos hamburguesas con una cucharada de mayonesa en total", [amount(2), amount(1, .tablespoon)]),
            ("dos hamburguesas con una cucharada de mayonesa", [amount(2), amount(1, .tablespoon)]),
        ])
    }

    func testFrench() {
        let each = [amount(2), amount(2, .tablespoon)]
        check(.french, [
            ("deux burgers, chacun avec une cuillère de mayonnaise", each),
            ("deux burgers avec une cuillère de mayonnaise chacun", each),
            ("deux burgers avec une cuillère de mayonnaise par burger", each),
            ("deux burgers avec une cuillère de mayonnaise au total", [amount(2), amount(1, .tablespoon)]),
            ("deux burgers avec une cuillère de mayonnaise", [amount(2), amount(1, .tablespoon)]),
        ])
    }

    func testRussian() {
        let each = [amount(2), amount(2, .tablespoon)]
        check(.russian, [
            ("два бургера, каждый с одной ложкой майонеза", each),
            ("два бургера с ложкой майонеза на каждый", each),
            ("два бургера, по ложке майонеза на каждый", each),
            ("два бургера с одной ложкой майонеза на двоих", [amount(2), amount(1, .tablespoon)]),
            ("два бургера с ложкой майонеза", [amount(2), amount(1, .tablespoon)]),
        ])
    }

    func testLithuanian() {
        let each = [amount(2), amount(2, .tablespoon)]
        check(.lithuanian, [
            ("du mėsainiai, kiekvienas su šaukštu majonezo", each),
            ("du mėsainiai su po šaukštą majonezo", each),
            ("du mėsainiai su šaukštu majonezo iš viso", [amount(2), amount(1, .tablespoon)]),
            ("du mėsainiai su šaukštu majonezo", [amount(2), amount(1, .tablespoon)]),
        ])
    }

    func testArabic() {
        let each = [amount(2), amount(2, .tablespoon)]
        check(.arabic, [
            ("اثنين برجر، كل واحد مع ملعقة مايونيز", each),
            ("اثنين برجر مع ملعقة مايونيز لكل واحد", each),
            ("اثنين برجر مع ملعقة مايونيز بالمجموع", [amount(2), amount(1, .tablespoon)]),
            ("اثنين برجر مع ملعقة مايونيز", [amount(2), amount(1, .tablespoon)]),
        ])
    }

    func testChinese() {
        let each = [amount(2), amount(2, .tablespoon)]
        check(.chinese, [
            ("两个汉堡，每个加一勺蛋黄酱", each),
            ("两个汉堡各加一勺蛋黄酱", each),
            ("两个汉堡一共加一勺蛋黄酱", [amount(2), amount(1, .tablespoon)]),
            ("两个汉堡加一勺蛋黄酱", [amount(2), amount(1, .tablespoon)]),
        ])
    }

    func testJapanese() {
        let each = [amount(2), amount(2, .tablespoon)]
        check(.japanese, [
            ("ハンバーガー2個、それぞれマヨネーズ大さじ1", each),
            ("ハンバーガー2個にマヨネーズ大さじ1ずつ", each),
            ("ハンバーガー2個、1つにつきマヨネーズ大さじ1", each),
            ("ハンバーガー2個にマヨネーズ合計大さじ1", [amount(2), amount(1, .tablespoon)]),
            ("ハンバーガー2個にマヨネーズ大さじ1", [amount(2), amount(1, .tablespoon)]),
        ])
    }
}
