import SwiftUI
import ObjectiveC

// MARK: - App language
//
// The app speaks the language chosen for voice commands (`VoiceLanguage.current`, Profile ›
// Language or Profile › Voice): one choice for both. Translations live in
// `Localizable.xcstrings`, keyed by the English text.
//
// Switching happens live, without a restart:
// - the root view sets `\.locale` and `\.layoutDirection` (Arabic reads right to left) and is
//   rebuilt when the language changes;
// - `Bundle.main` answers string lookups from the chosen language's table (`LanguageBundle`), so
//   `Text("…")` literals and `String(localized:)` follow it;
// - text that reaches the screen as a `String` (titles passed to components, enum names) is
//   looked up too, by the overloads in `LocalizedStringOverloads.swift`;
// - `AppleLanguages` is written as well, so the next launch, notifications and system screens
//   start in the same language.

nonisolated enum AppLocalization {
    /// The table of the chosen language; `nil` for English, the source language.
    nonisolated(unsafe) private(set) static var bundle: Bundle?
    nonisolated(unsafe) private static var installed = false

    /// The `.lproj` folder name of a voice language ("zh" is written in simplified characters).
    static func localization(for language: VoiceLanguage) -> String {
        language == .chinese ? "zh-Hans" : language.rawValue
    }

    static func locale(for language: VoiceLanguage) -> Locale {
        Locale(identifier: localization(for: language))
    }

    static func layoutDirection(for language: VoiceLanguage) -> LayoutDirection {
        language == .arabic ? .rightToLeft : .leftToRight
    }

    /// Makes `language` the app's language. Safe to call again with the same one.
    static func apply(_ language: VoiceLanguage) {
        if !installed {
            installed = true
            object_setClass(Bundle.main, LanguageBundle.self)
        }
        guard language != applied else { return }
        applied = language
        let name = localization(for: language)
        bundle = language == .english ? nil
            : Bundle.main.path(forResource: name, ofType: "lproj").flatMap(Bundle.init(path:))
        // Not while unit tests run: they switch voice languages and must not change the simulator's.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        let defaults = UserDefaults.standard
        defaults.set([name], forKey: "AppleLanguages")
        defaults.set(name, forKey: writtenKey)
        // Numbers, dates and weekday names follow the language now, not only after a restart:
        // the app's own format locale is the language with the phone's region (so currency,
        // units and the first day of the week stay the person's own).
        let region = Locale.current.region?.identifier ?? "US"
        let wanted = "\(language == .chinese ? "zh-Hans" : language.rawValue)_\(region)"
        if defaults.string(forKey: "AppleLocale") != wanted {
            defaults.set(wanted, forKey: "AppleLocale")
            NotificationCenter.default.post(name: NSLocale.currentLocaleDidChangeNotification, object: nil)
        }
    }

    nonisolated(unsafe) private static var applied: VoiceLanguage?

    /// The app's language now.
    static var current: VoiceLanguage { applied ?? .english }

    /// The language this app last wrote to `AppleLanguages`.
    private static let writtenKey = "appLanguageWritten_v1"

    /// A language chosen for Nourlo in the iPhone's Settings (Settings › Nourlo › Language) wins:
    /// iOS writes it to `AppleLanguages`, so a value other than the one the app wrote last is the
    /// person's new choice. Languages voice doesn't offer become English.
    static func adoptLanguageChosenInSettings() {
        let defaults = UserDefaults.standard
        guard let written = defaults.string(forKey: writtenKey),
              let system = (defaults.array(forKey: "AppleLanguages") as? [String])?.first,
              system != written else { return }
        let code = system.hasPrefix("zh") ? "zh" : String(system.prefix(2))
        let chosen = VoiceLanguage(rawValue: code) ?? .english
        guard chosen != VoiceLanguage(rawValue: written.hasPrefix("zh") ? "zh" : String(written.prefix(2))) else { return }
        VoiceLanguage.current = chosen
    }

    /// UI tests start in English unless a test passes `-voiceLanguage_v1`: a language an earlier
    /// test chose (and the system language it set) stays on the simulator otherwise.
    static func startUITestingInEnglishUnlessAsked() {
        let defaults = UserDefaults.standard
        // Unit tests run inside the app on a simulator where a UI test may have left Arabic or
        // German chosen: they always start in English too, since they compare English text.
        let unitTesting = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        guard unitTesting || defaults.bool(forKey: "NourloUITesting") else { return }
        let arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        guard arguments[VoiceLanguage.storageKey] == nil else { return }
        defaults.removeObject(forKey: VoiceLanguage.storageKey)
        defaults.set(["en"], forKey: "AppleLanguages")
        defaults.set("en_US", forKey: "AppleLocale")
        defaults.set(VoiceLanguage.english.rawValue, forKey: VoiceLanguage.storageKey)
    }

    /// The chosen language's text for an English string, or the string itself when it has none
    /// (names people typed, foods, numbers).
    static func translate(_ english: String) -> String {
        guard let bundle, !english.isEmpty else { return english }
        let found = bundle.localizedString(forKey: english, value: english, table: "Localizable")
        if found != english { return found }
        // A food from the food list ("Chicken, broilers or fryers, breast, raw"): built from its parts.
        let language = applied ?? .english
        return FoodNameParts.translate(english, language: language)
            ?? MealText.translate(english, language: language)
            ?? english
    }

    /// Text whose English word has more than one meaning ("Back": the muscle group, not "go back").
    /// The table holds it as "context::English"; without one, the plain lookup is used.
    static func translate(_ english: String, context: String) -> String {
        guard let bundle else { return english }
        let key = "\(context)::\(english)"
        let found = bundle.localizedString(forKey: key, value: key, table: "Localizable")
        return found == key ? translate(english) : found
    }
}

/// `Bundle.main`, answering lookups from the chosen language's table.
private final class LanguageBundle: Bundle, @unchecked Sendable {
    override func localizedString(forKey key: String, value: String?, table tableName: String?) -> String {
        if let chosen = AppLocalization.bundle {
            return chosen.localizedString(forKey: key, value: value, table: tableName)
        }
        return super.localizedString(forKey: key, value: value, table: tableName)
    }
}

extension Bundle {
    /// Where `String(localized:)` looks text up: the app's language's table (`Bundle.main` for
    /// English). `String(localized:)` alone uses the language the app was launched in.
    static var app: Bundle { AppLocalization.bundle ?? .main }
}

extension String {
    /// This English text in the app's language.
    var localizedForApp: String { AppLocalization.translate(self) }
}

/// Puts the app's language on a view tree: locale, reading direction, and a rebuild on change.
struct AppLanguageModifier: ViewModifier {
    @AppStorage(VoiceLanguage.storageKey) private var code = VoiceLanguage.deviceDefault.rawValue

    private var language: VoiceLanguage { VoiceLanguage(rawValue: code) ?? .english }

    func body(content: Content) -> some View {
        // Apply before the body below is built, so its lookups already use the new table.
        let language = self.language
        AppLocalization.apply(language)
        return content
            .environment(\.locale, AppLocalization.locale(for: language))
            .environment(\.layoutDirection, AppLocalization.layoutDirection(for: language))
            .id(language)
    }
}

extension View {
    /// The app's language for everything below (see `AppLocalization`).
    func appLanguage() -> some View { modifier(AppLanguageModifier()) }
}
