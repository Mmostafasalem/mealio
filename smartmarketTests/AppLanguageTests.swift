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

    func testFoodListNamesAreBuiltFromTheirParts() {
        AppLocalization.apply(.arabic)
        let name = "Chicken, broilers or fryers, breast, meat only, cooked, roasted"
        let shown = AppLocalization.translate(name)
        XCTAssertNotEqual(shown, name)
        XCTAssertTrue(shown.contains("، "), shown)
        XCTAssertFalse(shown.contains("Chicken"), shown)
        // A name with an unknown part stays English rather than half translated.
        XCTAssertEqual(AppLocalization.translate("Chicken, made-up part"), "Chicken, made-up part")
    }

    func testMealNamesAndIngredientLinesFollowTheLanguage() {
        AppLocalization.apply(.arabic)
        let meal = AppLocalization.translate("Chicken breast with brown rice & veg")
        XCTAssertFalse(meal.contains("with"), meal)
        let line = AppLocalization.translate("Chicken, breast, boneless, skinless, raw · 322 g, Broccoli, raw · 214 g")
        XCTAssertTrue(line.contains("322 g") && line.contains("214 g") && !line.contains("Broccoli"), line)
    }

    func testTheBackMuscleIsTheBodyPartNotGoingBack() {
        AppLocalization.apply(.arabic)
        XCTAssertEqual(MuscleGroup.back.title, "الظهر")
        XCTAssertNotEqual(MuscleGroup.back.title, AppLocalization.translate("Back"))
    }

    func testFoodSearchUnderstandsTheAppLanguage() {
        AppLocalization.apply(.arabic)
        let shown = AppLocalization.translate("Chicken, broilers or fryers, breast, meat only, raw")
        let firstWord = String(shown.split(separator: "،").first ?? "").trimmingCharacters(in: .whitespaces)
        let options = FoodNameParts.englishOptions(for: NutritionSearchIndex.normalize(firstWord), language: .arabic)
        XCTAssertTrue(options.contains("chicken"), "\(firstWord) -> \(options)")
    }
}

/// The legal documents read as headings, bullets and flowing paragraphs.
final class LegalDocumentTests: XCTestCase {
    func testMarkdownBlocks() {
        let text = """
        # Title

        _Last updated: today_

        ## Section
        A paragraph that is
        wrapped in the file.

        - **First.** An item
          that wraps.
        - Second item.
        1. Numbered
        """
        let blocks = LegalDocument.parse(text)
        XCTAssertEqual(blocks, [
            .title("Title"), .meta("_Last updated: today_"), .heading("Section", level: 2),
            .paragraph("A paragraph that is wrapped in the file."),
            .bullet("**First.** An item that wraps.", number: nil), .bullet("Second item.", number: nil),
            .bullet("Numbered", number: 1),
        ])
    }

    func testEveryDocumentHasAContentAfterEachHeading() {
        for name in ["Privacy", "Support", "Acknowledgements"] {
            let blocks = LegalDocument.blocks(resource: name)
            XCTAssertFalse(blocks.isEmpty, name)
            for case .heading(let text, _) in blocks { XCTAssertLessThan(text.count, 90, "\(name): a heading swallowed its paragraph: \(text)") }
        }
    }
}
