import XCTest
import SwiftUI
@testable import smartmarket

/// The app's language follows the voice language, and text is looked up in its table.
@MainActor
final class AppLanguageTests: XCTestCase {
    override func tearDown() {
        AppLocalization.apply(.english)
        super.tearDown()
    }

    func testEveryLanguageHasATable() {
        for language in VoiceLanguage.allCases where language != .english {
            AppLocalization.apply(language)
            XCTAssertNotNil(AppLocalization.bundle, language.rawValue)
            XCTAssertNotEqual(AppLocalization.translate("Breakfast"), "Breakfast", language.rawValue)
        }
    }

    func testStringsAreLookedUpInTheChosenLanguage() {
        AppLocalization.apply(.german)
        XCTAssertNotNil(AppLocalization.bundle, "the German table is found")
        XCTAssertEqual(AppLocalization.translate("Next"), "Weiter")
        XCTAssertEqual(Bundle.main.localizedString(forKey: "Next", value: nil, table: nil), "Weiter")
        // Sentences with numbers follow the app's language without a restart.
        XCTAssertEqual(String(localized: "\(1200.formatted()) kcal left", bundle: .app), "\(1200.formatted()) kcal übrig")
        // Text with no entry (a food someone typed) stays as it is.
        XCTAssertEqual(AppLocalization.translate("Grandma's soup"), "Grandma's soup")
        AppLocalization.apply(.english)
        XCTAssertEqual(AppLocalization.translate("Next"), "Next")
    }
}
