import SwiftUI

/// Profile › Language: the app's language (also the one voice commands listen in) at the
/// top, then the voice settings: what listens, answers read aloud, the optional offline
/// speech model, and what helps when the built-in rules can't place a phrase.
/// (Language and Voice were two Profile rows until 1 Dec 2026; voice commands that open
/// voice settings land here too.)
struct VoiceSettingsView: View {

    @AppStorage(VoiceLanguage.storageKey) private var languageCode = VoiceLanguage.deviceDefault.rawValue
    @State private var offline = OfflineSpeechModel.shared
    @State private var keys = VoiceAIKeyStore.shared
    @State private var route: SpeechCapture.Route?
    @State private var confirmDelete = false
    @AppStorage(VoiceSpeaker.storageKey) private var speaksAnswers = true
    @State private var showExamples = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var provider = VoiceAIKeyStore.Provider.anthropic
    @State private var model = ""
    @State private var address = ""
    @State private var key = ""
    @State private var keyMessage: String?
    @State private var keyFailed = false

    private var language: VoiceLanguage { VoiceLanguage(rawValue: languageCode) ?? .english }

    var body: some View {
        List {
            languageSection
            listeningSection
            answersSection
            offlineSection
            understandingSection
            ownKeySection
        }
        .listStyle(.insetGrouped)
        .profileCanvas()
        .navigationTitle("Language")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: languageCode + String(describing: offline.state)) {
            route = await SpeechCapture.route(for: language)
        }
        .onAppear {
            offline.refresh()
            provider = keys.provider
            model = keys.model
            address = keys.baseURL
        }
        .confirmationDialog("Delete the offline speech model?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { offline.remove() }
        } message: {
            Text("You can download it again at any time.")
        }
    }

    // MARK: Language

    private var languageSection: some View {
        Section {
            FlapSelect(title: "Language", selection: $languageCode, options: VoiceLanguage.allCases.map(\.rawValue),
                       label: { VoiceLanguage(rawValue: $0)?.name ?? $0 }, accessibilityIdentifier: "voice.language",
                       translatesLabels: false)
        } footer: {
            Text("Nourlo's screens and voice commands use the same language. Numbers and dates switch fully the next time you open Nourlo. Recipes and foods from the full food list stay in English.")
        }
    }

    // MARK: Listening

    @ViewBuilder private var listeningSection: some View {
        Section {
            if let route {
                // Large text: the engine's name goes under the label instead of a narrow right column.
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
                    : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.sm))
                layout {
                    Text("Listens with")
                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Spacing.sm) }
                    Text(route.name)
                        .foregroundStyle(routeIsMissing ? Color.brandDanger : Color.labelSecondary)
                        .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
                }
                .font(.subheadline)
                .accessibilityElement(children: .combine)
                if let help = Self.missingRouteHelp(route, language: language) {
                    Text(help)
                        .font(.footnote)
                        .foregroundStyle(Color.labelSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("voice.route.help")
                }
            } else {
                // Until the engine is known, so the section never shows empty.
                Text("Listens with").font(.subheadline)
            }
        } header: {
            Text("Voice")
        } footer: {
            Text("Speech is turned into text on this iPhone. The sound is never recorded, stored or sent anywhere. To use it, tap the microphone on Home, or tap Nourlo and choose Log by voice.")
        }
    }

    /// What to do when nothing on this iPhone can listen in the language yet.
    static func missingRouteHelp(_ route: SpeechCapture.Route, language: VoiceLanguage) -> String? {
        switch route {
        case .none(offlineModelWouldHelp: true):
            return String(localized: "Download the offline model below to speak in \(language.name).", bundle: .app)
        case .none(offlineModelWouldHelp: false):
            return String(localized: "This iPhone has no on-device speech model for \(language.name) yet. Add \(language.name) as a keyboard in Settings › General › Keyboard › Keyboards with Enable Dictation on, wait for it to download, then come back.", bundle: .app)
        default:
            return nil
        }
    }

    private var routeIsMissing: Bool {
        if case .some(.none) = route { return true }
        return false
    }

    // MARK: Offline model

    @ViewBuilder private var offlineSection: some View {
        Section {
            switch offline.state {
            case .unsupported:
                Text("The offline model isn't included in this build.")
                    .font(.subheadline).foregroundStyle(Color.labelSecondary)
            case .notDownloaded:
                Button { offline.startDownload() } label: {
                    Label("Download offline model (about 470 MB)", systemImage: "arrow.down.circle")
                }
                .accessibilityIdentifier("voice.offline.download")
            case .downloading(let progress):
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    ProgressView(value: progress) {
                        Text(String(localized: "Downloading… \(Int((progress * 100).rounded()))%", bundle: .app)).font(.subheadline)
                    }
                    .tint(Color.progress)
                    .accessibilityIdentifier("voice.offline.progress")
                    Text("Keep Nourlo open until it finishes. If it is interrupted, it carries on from where it stopped.")
                        .font(.caption)
                        .foregroundStyle(Color.labelSecondary)
                    Button("Cancel", role: .cancel) { offline.cancelDownload() }
                        .font(.subheadline)
                }
            case .preparing:
                HStack(spacing: Spacing.sm) {
                    ProgressView()
                    Text("Preparing the model for this iPhone…").font(.subheadline)
                }
                .accessibilityElement(children: .combine)
            case .ready:
                HStack {
                    Label("Downloaded", systemImage: "checkmark.circle.fill")
                    Spacer(minLength: Spacing.sm)
                    Text(ByteCountFormatter.string(fromByteCount: offline.sizeOnDisk, countStyle: .file))
                        .foregroundStyle(Color.labelSecondary)
                }
                .font(.subheadline)
                Button("Delete from this iPhone", role: .destructive) { confirmDelete = true }
                    .accessibilityIdentifier("voice.offline.delete")
            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.subheadline).foregroundStyle(Color.brandDanger)
                Button("Try again") { offline.startDownload() }
                    .accessibilityIdentifier("voice.offline.retry")
            }
            Link(destination: OfflineSpeechModel.creditURL) {
                Text(OfflineSpeechModel.credit)
                    .font(.caption)
                    .foregroundStyle(Color.labelSecondary)
                    .multilineTextAlignment(.leading)
            }
        } header: {
            Text("Offline speech model")
        } footer: {
            Text("Optional. Adds Lithuanian, and works for English, German, Spanish, French and Russian where Apple's own model isn't available. A large download (about 470 MB) from Hugging Face over your connection; after that it runs entirely on this iPhone. With it, your words appear when you stop speaking instead of as you speak.")
        }
    }

    // MARK: Answers

    private var answersSection: some View {
        Section {
            Toggle("Read answers aloud", isOn: $speaksAnswers)
                .toggleStyle(.spring)
                .accessibilityIdentifier("voice.speakAnswers")
            Button("What can I say?") { showExamples = true }
                .accessibilityIdentifier("voice.settings.examples")
        } header: {
            Text("Questions")
        } footer: {
            Text("Ask \u{201C}how many calories do I have left\u{201D} or \u{201C}what's for dinner\u{201D} and Nourlo answers from your own data, on this iPhone, in \(language.name). Answers are read aloud unless VoiceOver is on.")
        }
        .sheet(isPresented: $showExamples) { VoiceHelpSheet(language: language) }
    }

    // MARK: Understanding

    private var understandingSection: some View {
        Section {
            row("Built-in rules", detail: "Always on, on this iPhone", symbol: "list.bullet.rectangle")
            row("Food names", detail: foodNamesDetail, symbol: "character.book.closed")
            VoiceTranslationRow(language: language)
            row("Apple Intelligence", detail: AppleIntelligence.status(for: language).explanation, symbol: "sparkles")
        } header: {
            Text("Understanding what you said")
        } footer: {
            Text("Common phrases are understood by rules built into the app, instantly and offline. A phrase the rules don't know goes to Apple Intelligence on this iPhone when it is available, and only then to your own AI key if you have added one. Signed in to Nourlo's online AI, you can also send one sentence to it with a tap (1 credit). Food names come from Open Food Facts (ODbL) and Wikidata (CC0).")
        }
    }

    /// "3,942 German food names on this iPhone".
    private var foodNamesDetail: String {
        let count = VoiceFoodNames.shared.count(for: language)
        let number = count.formatted(.number)
        return language == .english ? String(localized: "\(number) food names checked against the food list, on this iPhone", bundle: .app)
            : String(localized: "\(number) \(language.name) food and dish names, on this iPhone", bundle: .app)
    }

    private func row(_ title: String, detail: String, symbol: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.footnote).foregroundStyle(Color.labelSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } icon: {
            Image(systemName: symbol).foregroundStyle(Color.labelPrimary)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Own AI key

    @ViewBuilder private var ownKeySection: some View {
        Section {
            if !keys.signedIn {
                Label("Sign in to your Nourlo account first (Profile › AI & account). Your own key can be added after that.", systemImage: "person.crop.circle.badge.exclamationmark")
                    .font(.subheadline)
                    .foregroundStyle(Color.labelSecondary)
                    .accessibilityIdentifier("voice.key.signInFirst")
            } else {
                FlapSelect(title: "Provider", selection: $provider, options: VoiceAIKeyStore.Provider.allCases, label: \.name,
                           accessibilityIdentifier: "voice.key.provider")
                .onChange(of: provider) { _, new in
                    model = new.defaultModel
                    address = new.defaultBaseURL
                }
                TextField("Model name", text: $model)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("voice.key.model")
                if provider == .custom {
                    TextField("Address (https://…)", text: $address)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                }
                SecureField(keys.hasKey ? "Key saved. Type to replace it" : "API key", text: $key)
                    .textContentType(.password)
                    .accessibilityIdentifier("voice.key.field")
                Button("Save") { saveKey() }
                    .disabled(model.trimmingCharacters(in: .whitespaces).isEmpty || (key.isEmpty && !keys.hasKey))
                    .accessibilityIdentifier("voice.key.save")
                if keys.hasKey {
                    Button("Remove key", role: .destructive) {
                        keys.remove()
                        provider = keys.provider
                        model = keys.model
                        address = keys.baseURL
                        key = ""
                        keyFailed = false
                        keyMessage = "Key removed."
                    }
                }
                if let keyMessage {
                    Text(keyMessage)
                        .font(.footnote)
                        .foregroundStyle(keyFailed ? Color.brandDanger : Color.labelSecondary)
                }
            }
        } header: {
            Text("Your own AI key (optional)")
        } footer: {
            Text("Used only for phrases neither the rules nor Apple Intelligence could place. The text of that phrase, and nothing else, is sent to the provider you choose and billed to your key. The key is kept in this iPhone's keychain and never sent to Nourlo. Claude models hand a declined request to a fallback model automatically.")
        }
    }

    private func saveKey() {
        do {
            try keys.save(provider: provider, model: model, baseURL: provider == .custom ? address : provider.defaultBaseURL, key: key)
            key = ""
            keyFailed = false
            keyMessage = "Saved."
        } catch {
            keyFailed = true
            keyMessage = (error as? LocalizedError)?.errorDescription ?? "Couldn't save the key."
        }
    }
}

#Preview {
    NavigationStack { VoiceSettingsView() }
}
