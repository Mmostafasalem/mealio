import SwiftUI

/// Profile › Language: the app's language, which is also the language voice commands listen in.
struct LanguageSettingsView: View {
    @AppStorage(VoiceLanguage.storageKey) private var languageCode = VoiceLanguage.deviceDefault.rawValue

    var body: some View {
        List {
            Section {
                FlapSelect(title: "Language", selection: $languageCode, options: VoiceLanguage.allCases.map(\.rawValue),
                           label: { VoiceLanguage(rawValue: $0)?.name ?? $0 }, accessibilityIdentifier: "profile.language",
                       translatesLabels: false)
            } footer: {
                Text("Nourlo's screens and voice commands use the same language. Numbers and dates switch fully the next time you open Nourlo. Recipes and foods from the full food list stay in English.")
            }
        }
        .listStyle(.insetGrouped)
        .profileCanvas()
        .navigationTitle("Language")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview { NavigationStack { LanguageSettingsView() } }
