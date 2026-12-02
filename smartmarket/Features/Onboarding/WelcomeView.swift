import SwiftUI

struct WelcomeView: View {

    let onGetStarted: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var mascotVisible = false
    @State private var textVisible = false
    @State private var ctaVisible = false
    /// Each bump makes Nourlo hop and wave.
    @State private var greeting = 0
    /// The app's language (also the voice language), chosen here before anything else.
    @AppStorage(VoiceLanguage.storageKey) private var languageCode = VoiceLanguage.deviceDefault.rawValue
    /// The wordmark follows the reader's text size a little, within what fits the screen.
    @ScaledMetric(relativeTo: .largeTitle) private var wordmarkSize: CGFloat = 44

    var body: some View {
        ZStack {
            GrainyGradient(surface: .welcome).ignoresSafeArea()

            // One screen, nothing to scroll: Nourlo, one line about what it does, one button.
            GeometryReader { geo in
            // The bowl gives way first when the screen is short (landscape, small phones).
            let compact = geo.size.height < 520
            VStack(spacing: 0) {
                Spacer(minLength: compact ? 0 : Spacing.xl)

                // Nourlo is alive here: it hops and waves hello, then again every
                // few seconds, and whenever it is tapped.
                MascotGuideView(mood: .happy, size: min(220, max(72, geo.size.height * 0.34)), trigger: greeting, hint: "Says hello.")
                    .scaleEffect(mascotVisible || reduceMotion ? 1 : 0.6)
                    .opacity(mascotVisible ? 1 : 0)

                VStack(spacing: compact ? Spacing.xs : Spacing.md) {
                    Text("Nourlo")
                        .font(.system(size: compact ? 30 : min(wordmarkSize, 60), weight: .bold, design: .rounded))
                        .foregroundStyle(Color.almond)
                    WordRoll(
                        lead: "Helps you",
                        words: ["plan meals", "track calories", "shop on budget", "train smarter"].map(\.localizedForApp),
                        interval: 1.5,
                        font: .title3.weight(.semibold),
                        leadColor: .almond.opacity(0.7),
                        wordColor: .almond,
                        accessibilityText: "Nourlo helps you plan meals, track calories, shop on budget and train smarter."
                    )
                }
                .padding(.top, compact ? 0 : Spacing.lg)
                .opacity(textVisible ? 1 : 0)
                .offset(y: textVisible || reduceMotion ? 0 : 12)

                Spacer(minLength: compact ? Spacing.sm : Spacing.xl)
                if !compact { Spacer(minLength: Spacing.xl) }

                Button(action: onGetStarted) {
                    // The same button, size and place as onboarding's pinned Next, so it
                    // doesn't jump when the first question slides in.
                    Text("Get started")
                        .primaryButtonLabel()
                        .contentShape(Capsule())
                }
                .buttonStyle(ScalePressStyle())
                .scaleEffect(ctaVisible || reduceMotion ? 1 : 0.92)
                .opacity(ctaVisible ? 1 : 0)
                .accessibilityIdentifier("onboarding.start")
                .padding(.horizontal, Spacing.xl)
                .padding(.bottom, max(Spacing.lg, 40 - geo.safeAreaInsets.bottom))
            }
            .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .overlay(alignment: .topTrailing) { languageMenu }
        // One screen that never scrolls, like onboarding: very large text is capped here.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        // The page is always dark, so the phone's dark status bar text vanished on it in light
        // mode; it is a full-screen start page, so the bar steps aside until Get started.
        .statusBarHidden(true)
        .onAppear { animate() }
        .task {
            // A fresh hello every few seconds; the bowl rests in between.
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3.5))
                guard !Task.isCancelled else { return }
                greeting += 1
            }
        }
    }

    /// A globe with the language's own name; picking one redraws the app in it.
    private var languageMenu: some View {
        Menu {
            Picker("Language", selection: $languageCode) {
                ForEach(VoiceLanguage.allCases) { language in
                    Text(verbatim: language.name).tag(language.rawValue)
                }
            }
        } label: {
            Label {
                Text(verbatim: VoiceLanguage(rawValue: languageCode)?.name ?? "English")
            } icon: {
                Image(systemName: "globe")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.almond)
            .padding(.horizontal, Spacing.md)
            .frame(minHeight: 44)
            // A plain tint of the wordmark's colour: no blur behind text (DESIGN.md, Elevation).
            .background(Color.almond.opacity(0.14), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.almond.opacity(0.22), lineWidth: 1))
        }
        .padding(.trailing, Spacing.lg)
        .padding(.top, Spacing.sm)
        .accessibilityLabel("Language")
        .accessibilityIdentifier("welcome.language")
    }

    private func animate() {
        guard !reduceMotion else {
            mascotVisible = true; textVisible = true; ctaVisible = true
            return
        }
        withAnimation(.spring(duration: 0.45, bounce: 0.3)) { mascotVisible = true }
        withAnimation(.spring(duration: 0.35, bounce: 0.2).delay(0.12)) { textVisible = true }
        withAnimation(.spring(duration: 0.35, bounce: 0.15).delay(0.22)) { ctaVisible = true }
        // The first hello, once it has landed.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.35))
            greeting += 1
        }
    }
}

#Preview { WelcomeView(onGetStarted: {}) }
