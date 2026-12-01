import SwiftUI
import Translation

// MARK: - Recipes in the app's language
//
// The Wikibooks recipes (about 1,580) are English. In another app language they are translated
// on this iPhone by Apple's translator (iOS 18 and later): nothing is sent anywhere, and the
// system asks before downloading a language. Languages Apple's translator doesn't offer
// (Lithuanian) and older iOS versions show the English text. Translations are kept for the
// session, so a recipe opened twice is translated once. The Wikibooks credit stays under every
// recipe; the translated text is an adaptation like the rest (CC BY-SA 4.0).

@MainActor @Observable final class RecipeTranslations {
    static let shared = RecipeTranslations()

    /// English text -> translated, for the current language.
    private(set) var texts: [String: String] = [:]
    private var language: VoiceLanguage = .english

    func text(_ english: String) -> String { texts[english] ?? english }

    func store(_ results: [String: String], for language: VoiceLanguage) {
        if language != self.language { texts = [:]; self.language = language }
        texts.merge(results) { _, new in new }
    }

    func missing(_ english: [String], for language: VoiceLanguage) -> [String] {
        guard language == self.language else { return english }
        return english.filter { texts[$0] == nil }
    }
}

extension VoiceLanguage {
    /// The language code Apple's translator uses.
    var translatorCode: String { self == .chinese ? "zh-Hans" : rawValue }
}

/// Translates `texts` into the app's language when it can, filling `RecipeTranslations`.
struct RecipeTranslationHost: ViewModifier {
    let texts: [String]
    @AppStorage(VoiceLanguage.storageKey) private var code = VoiceLanguage.deviceDefault.rawValue

    private var language: VoiceLanguage { VoiceLanguage(rawValue: code) ?? .english }

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *), language != .english {
            content.modifier(Session(texts: texts, language: language))
        } else {
            content
        }
    }

    @available(iOS 18.0, *)
    private struct Session: ViewModifier {
        let texts: [String]
        let language: VoiceLanguage
        @State private var configuration: TranslationSession.Configuration?

        func body(content: Content) -> some View {
            content
                .task(id: language) {
                    let target = Locale.Language(identifier: language.translatorCode)
                    let status = await LanguageAvailability().status(from: Locale.Language(identifier: "en"), to: target)
                    guard status != .unsupported else { return }
                    configuration = TranslationSession.Configuration(source: Locale.Language(identifier: "en"), target: target)
                }
                .translationTask(configuration) { session in
                    let wanted = await RecipeTranslations.shared.missing(texts, for: language)
                    guard !wanted.isEmpty else { return }
                    // In batches, so a long list fills in as it goes.
                    for start in stride(from: 0, to: wanted.count, by: 60) {
                        let batch = Array(wanted[start..<min(start + 60, wanted.count)])
                        let requests = batch.enumerated().map { TranslationSession.Request(sourceText: $1, clientIdentifier: String($0)) }
                        guard let responses = try? await session.translations(from: requests) else { return }
                        var results: [String: String] = [:]
                        for response in responses {
                            if let id = response.clientIdentifier, let index = Int(id), batch.indices.contains(index) {
                                results[batch[index]] = response.targetText
                            }
                        }
                        await RecipeTranslations.shared.store(results, for: language)
                    }
                }
        }
    }
}

extension View {
    /// Translates these recipe texts into the app's language on this iPhone (see `RecipeTranslationHost`).
    func translatesRecipeTexts(_ texts: [String]) -> some View { modifier(RecipeTranslationHost(texts: texts)) }
}
