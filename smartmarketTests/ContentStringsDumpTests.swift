import XCTest
@testable import smartmarket

/// Writes the content that is shown translated (exercises and the Shop's foods) to
/// /tmp/l10n-content.json for `scripts/localization`. Runs only when asked
/// (TEST_RUNNER_NOURLO_DUMP_CONTENT=1), so the normal suite writes nothing.
@MainActor
final class ContentStringsDumpTests: XCTestCase {
    func testWriteContentStrings() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["NOURLO_DUMP_CONTENT"] == "1")
        var keys = Set<String>()
        for e in Exercise.catalog + Exercise.curated {
            keys.formUnion([e.name, e.muscles, e.equipment, e.prescription, e.howTo])
        }
        for item in CatalogItem.all { keys.insert(item.name) }
        let list = keys.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.sorted()
        let data = try JSONSerialization.data(withJSONObject: list, options: [.prettyPrinted])
        try data.write(to: URL(fileURLWithPath: "/tmp/l10n-content.json"))
    }
}
