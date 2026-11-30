import XCTest
@testable import smartmarket

/// One number format (UX review N22): amounts to one decimal at most, grouped as the
/// language writes numbers.
final class NumberTextTests: XCTestCase {
    private let en = Locale(identifier: "en_US")
    private let de = Locale(identifier: "de_DE")

    func testAmountsShowOneDecimalAtMost() {
        XCTAssertEqual(NumberText.amount(22.727273, locale: en), "22.7")
        XCTAssertEqual(NumberText.amount(150, locale: en), "150")
        XCTAssertEqual(NumberText.amount(22.727273, unit: "g", locale: en), "22.7 g")
        XCTAssertEqual(NumberText.amount(.nan, locale: en), "0")
    }

    func testNumbersFollowTheLanguagesGrouping() {
        XCTAssertEqual(NumberText.amount(1500, locale: en), "1,500")
        XCTAssertEqual(NumberText.amount(1500.26, locale: de), "1.500,3")
        XCTAssertEqual(NumberText.whole(2003, locale: en), "2,003")
        XCTAssertEqual(NumberText.whole(1995, locale: en), "1,995")
    }

    func testLoggedAmountsUseTheSharedFormat() {
        XCTAssertEqual(LogFoodSheet.amountText(22.727273, basis: .grams, locale: en), "22.7 g")
        XCTAssertEqual(LogFoodSheet.amountText(0.25, basis: .serving, locale: en), "0.25 serving")
    }
}
