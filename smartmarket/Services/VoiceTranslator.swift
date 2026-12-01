import SwiftUI
#if canImport(Translation)
import Translation
#endif

// MARK: - Food words the dictionaries don't know
//
// When a food name is in neither the hand lexicon nor the bundled dictionary,
// Apple's Translation framework (iOS 18 and later) turns it into English on the
// phone, and the catalogue is searched with that. Nothing leaves the device.
// It is used only when the language pair is already installed: a voice command
// never stops to download a language. Profile › Voice offers the download once.
// Apple translates German, Spanish, French, Russian, Arabic, Chinese and
// Japanese; not Lithuanian, which rests on the bundled dictionary alone.

@MainActor
@Observable
final class VoiceTranslator {
    static let shared = VoiceTranslator()

    enum Status: Equatable {
        /// Ready to use, offline.
        case installed
        /// Apple offers it; the language has to be downloaded first.
        case downloadable
        /// Not offered for this language, or this iOS is too old.
        case unavailable
    }

    /// Bumps to make the view that owns the session start a translation.
    private(set) var requestID = 0
    private(set) var source: VoiceLanguage = .english
    @ObservationIgnored private var texts: [String] = []
    @ObservationIgnored private var waiting: CheckedContinuation<[String]?, Never>?

    static func status(for language: VoiceLanguage) async -> Status {
        guard language != .english, language != .lithuanian else { return .unavailable }
        #if canImport(Translation)
        guard #available(iOS 18.0, *) else { return .unavailable }
        let status = await LanguageAvailability().status(from: Locale.Language(identifier: language.translationCode),
                                                         to: Locale.Language(identifier: "en"))
        switch status {
        case .installed: return .installed
        case .supported: return .downloadable
        default: return .unavailable
        }
        #else
        return .unavailable
        #endif
    }

    /// English for each text, or nil when translation isn't installed, takes
    /// too long or fails. The voice sheet must be on screen (it owns the session).
    func translate(_ texts: [String], from language: VoiceLanguage) async -> [String]? {
        guard !texts.isEmpty, await Self.status(for: language) == .installed else { return nil }
        finish(nil)
        self.texts = texts
        source = language
        let result: [String]? = await withCheckedContinuation { continuation in
            waiting = continuation
            requestID &+= 1
            // No session picked it up (the sheet went away): give up quietly.
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(4))
                self?.finish(nil)
            }
        }
        return result
    }

    private func finish(_ result: [String]?) {
        waiting?.resume(returning: result)
        waiting = nil
    }

    #if canImport(Translation)
    /// Called by the view's translation task with a live session.
    @available(iOS 18.0, *)
    func run(_ session: TranslationSession) async {
        guard waiting != nil else { return }
        let requests = texts.enumerated().map { TranslationSession.Request(sourceText: $1, clientIdentifier: String($0)) }
        do {
            let responses = try await session.translations(from: requests)
            var english = texts
            for response in responses {
                if let index = response.clientIdentifier.flatMap(Int.init), english.indices.contains(index) {
                    english[index] = response.targetText.lowercased()
                }
            }
            finish(english)
        } catch {
            finish(nil)
        }
    }
    #endif
}

extension VoiceLanguage {
    /// The language as Apple's translation names it.
    var translationCode: String {
        switch self {
        case .chinese: return "zh-Hans"
        default: return rawValue
        }
    }
}

/// Gives the voice sheet a translation session while it is on screen.
struct VoiceTranslationHost: ViewModifier {
    @State private var translator = VoiceTranslator.shared

    func body(content: Content) -> some View {
        #if canImport(Translation)
        if #available(iOS 18.0, *) {
            content.modifier(Session(translator: translator))
        } else {
            content
        }
        #else
        content
        #endif
    }

    #if canImport(Translation)
    @available(iOS 18.0, *)
    private struct Session: ViewModifier {
        let translator: VoiceTranslator
        @State private var configuration: TranslationSession.Configuration?

        func body(content: Content) -> some View {
            content
                .onChange(of: translator.requestID) { _, _ in
                    let wanted = TranslationSession.Configuration(source: Locale.Language(identifier: translator.source.translationCode),
                                                                  target: Locale.Language(identifier: "en"))
                    // The same pair again: the session is asked to run once more.
                    if configuration == wanted { configuration?.invalidate() } else { configuration = wanted }
                }
                .translationTask(configuration) { session in
                    await translator.run(session)
                }
        }
    }
    #endif
}

/// Profile › Voice: says whether food names can be translated on the phone, and
/// offers Apple's own download prompt when the language isn't installed yet.
struct VoiceTranslationRow: View {
    let language: VoiceLanguage
    @State private var status: VoiceTranslator.Status?
    @State private var asking = false

    var body: some View {
        Group {
            switch status {
            case .installed?:
                Label("Food names \(language.name) → English are translated on this iPhone when the food list doesn't know a word.", systemImage: "checkmark.circle")
                    .font(.footnote)
                    .foregroundStyle(Color.labelSecondary)
            case .downloadable?:
                VStack(alignment: .leading, spacing: 6) {
                    Text("Nourlo can translate food names it doesn't know on this iPhone. \(language.name) needs a one-time download from Apple.")
                        .font(.footnote)
                        .foregroundStyle(Color.labelSecondary)
                    Button("Download \(language.name) translation") { asking = true }
                        .accessibilityIdentifier("voice.translation.download")
                }
                .modifier(Downloader(language: language, asking: $asking) { await refresh() })
            default:
                EmptyView()
            }
        }
        .task(id: language) { await refresh() }
    }

    private func refresh() async { status = await VoiceTranslator.status(for: language) }

    private struct Downloader: ViewModifier {
        let language: VoiceLanguage
        @Binding var asking: Bool
        let done: () async -> Void

        func body(content: Content) -> some View {
            #if canImport(Translation)
            if #available(iOS 18.0, *) {
                content.translationTask(asking ? TranslationSession.Configuration(source: Locale.Language(identifier: language.translationCode),
                                                                                  target: Locale.Language(identifier: "en")) : nil) { session in
                    // Apple's sheet asks to download the language.
                    try? await session.prepareTranslation()
                    asking = false
                    await done()
                }
            } else {
                content
            }
            #else
            content
            #endif
        }
    }
}
