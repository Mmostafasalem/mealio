import SwiftUI
import PhotosUI

/// Tap once, speak, done: the sheet that listens, shows what it understood and
/// saves it. Opened from the "+" quick actions. In photo mode ("Snap a meal")
/// a photo read by online AI takes the place of speech and ends in the same review card.
struct VoiceCommandSheet: View {
    let close: () -> Void
    let navigate: (VoiceNavigation) -> Void

    @State private var model: VoiceCommandModel
    @State private var showCamera = false
    @State private var photoItem: PhotosPickerItem?
    /// The food whose amount, or whose calories, are being typed (kept after the dialog closes).
    @State private var typingID: UUID?
    @State private var typingField = PortionField.amount
    /// The food whose details are open on the review card (one at a time).
    @State private var openFoodID: UUID?
    @State private var showEntry = false
    @State private var showHelp = false
    /// The word that wasn't found, being typed again.
    @State private var retyping: String?
    @State private var retypedText = ""

    /// `pending`: a saved meal photo to finish (photo mode reads it straight away).
    init(photoMode: Bool = false, pending: PendingMeal? = nil, close: @escaping () -> Void, navigate: @escaping (VoiceNavigation) -> Void) {
        self.close = close
        self.navigate = navigate
        _model = State(initialValue: VoiceCommandModel(photoMode: photoMode, pending: pending))
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .animation(reduceMotion ? .reducedFade : .snappyValue, value: model.phase)
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.bottom, Spacing.lg)
            .navigationTitle(model.photoMode ? "Snap a meal" : "Voice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { close() }.accessibilityIdentifier("voice.done")
                }
            }
        }
        // On iPad a medium detent makes a short card that hides the review list; use the full form sheet there.
        .presentationDetents(UIDevice.current.userInterfaceIdiom == .pad ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        // Solid, so the screen behind doesn't show through the review card.
        .presentationBackground(Color.surfaceGrouped)
        .onAppear {
            model.onNavigate = navigate
            model.onFinished = close
            model.start()
        }
        .onDisappear { model.cancel() }
        .fullScreenCover(isPresented: $showCamera) {
            MealCameraPicker { image in
                showCamera = false
                if let image { model.readPhoto(image) }
            }
            .ignoresSafeArea()
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            photoItem = nil
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else { return }
                model.readPhoto(image)
            }
        }
        .sheet(isPresented: $showHelp) { VoiceHelpSheet(language: model.language) }
        .modifier(VoiceTranslationHost())
        .alert("Say it another way", isPresented: Binding(get: { retyping != nil }, set: { if !$0 { retyping = nil } })) {
            TextField("Food name", text: $retypedText)
                .textInputAutocapitalization(.never)
                .accessibilityIdentifier("voice.missing.field")
            Button("Search") {
                if let word = retyping { model.retypeMissing(word, as: retypedText) }
                retyping = nil
            }
            Button("Cancel", role: .cancel) { retyping = nil }
        } message: {
            Text("Type the food the way you'd search for it.")
        }
        .sensoryFeedback(.success, trigger: model.phase == .done)
        .sensoryFeedback(.selection, trigger: model.phase == .listening)
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .starting, .preparing, .listening, .thinking:
            listening
        case .review:
            review
        case .done:
            done
        case .failed(let message):
            failed(message)
        case .choosingPhoto:
            photoChooser
        case .readingPhoto:
            readingPhoto
        case .savedForLater(let message):
            savedForLater(message)
        }
    }

    /// The photo waits under "To clarify".
    private func savedForLater(_ message: String) -> some View {
        VStack(spacing: Spacing.lg) {
            Spacer(minLength: 0)
            if let pending = model.pending, let image = PendingMealStore.shared.image(for: pending) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 132, height: 132)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
                    .accessibilityLabel("Your meal photo")
            } else {
                Image(systemName: "camera.viewfinder")
                    .font(.largeTitle.weight(.medium))
                    .foregroundStyle(Color.progress)
                    .accessibilityHidden(true)
            }
            Label("Saved to clarify later", systemImage: "clock.badge.checkmark")
                .font(.headline)
                .foregroundStyle(Color.labelPrimary)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Color.labelSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("photo.saved")
            PrimaryButton(title: "Done", systemImage: "checkmark") { close() }
                .frame(maxWidth: 260)
                .accessibilityIdentifier("photo.savedDone")
            Spacer(minLength: 0)
        }
    }

    // MARK: Photo

    private var photoChooser: some View {
        VStack(spacing: Spacing.lg) {
            Spacer(minLength: 0)
            Image(systemName: "camera.fill")
                .font(.largeTitle.weight(.medium))
                .foregroundStyle(Color.progress)
                .accessibilityHidden(true)
            Text(MealPhotoAccess.isUsable
                 ? "Take or choose a photo of your meal. Online AI names the foods, and Nourlo's own food data gives the calories. Nothing is logged until you check it. If you don't finish now, the photo waits under To clarify."
                 : "Take or choose a photo of your meal. It's saved under To clarify, with the time, and you pick the foods and amounts when you have a moment.")
                .font(.subheadline)
                .foregroundStyle(Color.labelPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: Spacing.sm) {
                if MealCameraPicker.isAvailable {
                    PrimaryButton(title: "Take photo", systemImage: "camera.fill") { showCamera = true }
                        .accessibilityIdentifier("photo.take")
                }
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Choose photo", systemImage: "photo.on.rectangle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.labelPrimary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("photo.choose")
            }
            .frame(maxWidth: 300)
            if MealPhotoAccess.isUsable {
                Text("Each photo uses \(MealPhotoAccess.costText).")
                    .font(.caption)
                    .foregroundStyle(Color.labelSecondary)
                    .accessibilityIdentifier("photo.cost")
            }
            Spacer(minLength: 0)
        }
    }

    private var readingPhoto: some View {
        VStack(spacing: Spacing.lg) {
            Spacer(minLength: 0)
            ProgressView()
                .controlSize(.large)
            Text("Reading your photo…")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Color.labelSecondary)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("photo.reading")
    }

    // MARK: Listening

    private var statusText: String {
        switch model.phase {
        case .starting: return "Starting…"
        case .preparing: return "Getting dictation ready…"
        case .listening: return model.transcript.isEmpty && !model.hasSpoken ? "Listening…" : "Listening… tap when you're done"
        case .thinking: return "Working it out…"
        default: return ""
        }
    }

    private var listening: some View {
        VStack(spacing: Spacing.lg) {
            Spacer(minLength: 0)
            Button { model.stopListening() } label: {
                ZStack {
                    // The halo breathes with the voice.
                    Circle()
                        .fill(Color.progress.opacity(0.18))
                        .frame(width: 132, height: 132)
                        .scaleEffect(reduceMotion ? 1 : 0.8 + 0.45 * model.level)
                    Circle()
                        .fill(Color.progress)
                        .frame(width: 84, height: 84)
                    if model.phase == .thinking || model.phase == .starting || model.phase == .preparing {
                        FruitLoader(color: Color.onAccent, size: 24)
                    } else {
                        Image(systemName: "mic.fill")
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundStyle(Color.onAccent)
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: model.level)
                .frame(width: 150, height: 150)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(model.phase != .listening)
            .accessibilityLabel(model.phase == .listening ? "Stop listening" : statusText)
            .accessibilityIdentifier("voice.microphone")

            Text(statusText)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Color.labelSecondary)

            if model.transcript.isEmpty {
                VStack(spacing: Spacing.xs) {
                    Text("Try saying")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.labelSecondary)
                    ForEach(VoiceExamples.short(for: model.language), id: \.self) { example in
                        Text("\u{201C}\(example)\u{201D}" as String)
                            .font(.subheadline)
                            .foregroundStyle(Color.labelSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button("What can I say?") { showHelp = true }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.labelPrimary)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("voice.help")
                }
                .multilineTextAlignment(.center)
            } else {
                Text(model.transcript)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.labelPrimary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("voice.transcript")
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Review

    private var review: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            heard
            helperNote
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    if case .several(let plans)? = model.plan {
                        ForEach(Array(plans.enumerated()), id: \.offset) { index, step in
                            stepReview(step)
                            if index < plans.count - 1 { Divider() }
                        }
                    } else if let plan = model.plan {
                        stepReview(plan)
                    }
                }
                // One dialog for both fields (two alerts on one card show only one).
                .numberEntry(isPresented: $showEntry, title: entryTitle, current: entryCurrent, message: entryMessage,
                             keyboard: typingField == .kcal ? .numberPad : .decimalPad,
                             identifier: typingField == .kcal ? "voice.food.kcal" : typingField == .count ? "voice.food.count" : "voice.food.amount",
                             resetTitle: typingField == .kcal && typingMatch?.kcalOverride != nil ? "Use the estimate" : nil,
                             onReset: { if let match = typingMatch { model.typeKcal(nil, for: match) } }) { text in
                    guard let match = typingMatch else { return }
                    switch typingField {
                    case .amount: model.typeAmount(text, for: match)
                    case .kcal: model.typeKcal(text, for: match)
                    case .count: model.typeCount(text, for: match)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            // In the half-height sheet the card runs under the buttons: fade it, don't slice it.
            .bottomScrollFade(Spacing.lg)
            // Touching the card means the person is deciding: stop the countdown.
            .simultaneousGesture(DragGesture(minimumDistance: 4).onChanged { _ in model.holdCountdown() })

            VStack(spacing: Spacing.sm) {
                nourloAIButton
                PrimaryButton(title: confirmTitle, systemImage: "checkmark") { model.confirm() }
                    // PrimaryButton dims itself to 45 % when disabled; a second opacity made it 22 %.
                    .disabled(!model.canConfirm)
                    .accessibilityIdentifier("voice.confirm")
                Button(model.photoMode ? "Try another photo" : "Try again") { model.start() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.labelPrimary)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("voice.retry")
            }
        }
        .padding(.top, Spacing.sm)
    }

    /// What was heard (or that it came from a photo), small, above what it was taken to mean.
    @ViewBuilder private var heard: some View {
        if model.fromPhoto {
            Label("From your photo: check the foods and amounts", systemImage: "photo")
                .font(.footnote)
                .foregroundStyle(Color.labelSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("photo.source")
        } else {
            spoken
        }
    }

    private var spoken: some View {
        Label {
            Text("\u{201C}\(model.transcript)\u{201D}" as String)
                .font(.footnote)
                .foregroundStyle(Color.labelSecondary)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "waveform").foregroundStyle(Color.labelSecondary)
        }
        .accessibilityLabel(String(localized: "You said: \(model.transcript)", bundle: .app))
    }

    /// Offered when something was left unplaced and the person is signed in to Nourlo's online AI.
    @ViewBuilder private var nourloAIButton: some View {
        if model.canAskNourloAI {
            Button { model.askNourloAI() } label: {
                Label("Ask Nourlo AI · 1 credit", systemImage: "sparkles")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.labelPrimary)
                    .frame(minHeight: 44)
            }
            .accessibilityHint("Sends only this sentence to Nourlo's online AI")
            .accessibilityIdentifier("voice.askNourloAI")
        }
    }

    /// Says so when a model, not the rules, worked the phrase out.
    @ViewBuilder private var helperNote: some View {
        if let helper = model.helper {
            Label(helper.note, systemImage: "sparkles")
                .font(.caption)
                .foregroundStyle(Color.labelSecondary)
                .accessibilityIdentifier("voice.helper")
        }
    }

    private var confirmTitle: String {
        let action = model.plan.map { Self.confirmTitle(for: $0) } ?? "Confirm"
        // Translated before the countdown is added: "Add to list (3)" has no entry of its own.
        if let seconds = model.countdown { return "\(action.localizedForApp) (\(seconds))" }
        return action
    }

    static func confirmTitle(for plan: VoicePlan) -> String {
        switch plan {
        case .food(let matches, _, _):
            let kcal = matches.reduce(0) { $0 + $1.kcal }
            return matches.count == 1 ? String(localized: "Log · \((kcal).formatted()) kcal", bundle: .app) : String(localized: "Log \(matches.count) foods · \((kcal).formatted()) kcal", bundle: .app)
        case .cart(let items, _): return items.count == 1 ? "Add to list" : String(localized: "Add \(items.count) to list", bundle: .app)
        case .checklist(let names): return names.count == 1 ? "Add to list" : String(localized: "Add \(names.count) to list", bundle: .app)
        case .stock(let matches, _): return matches.count == 1 ? "Add to At home" : String(localized: "Add \(matches.count) to At home", bundle: .app)
        case .removeCart(let lines, _): return lines.count == 1 ? "Remove from list" : String(localized: "Remove \(lines.count) from list", bundle: .app)
        case .removeChecklist(let rows, _): return rows.count == 1 ? "Remove from list" : String(localized: "Remove \(rows.count) from list", bundle: .app)
        case .removeStock(let items, _): return items.count == 1 ? "Remove from At home" : String(localized: "Remove \(items.count) from At home", bundle: .app)
        case .several(let plans): return String(localized: "Do all \(plans.filter(\.hasSomethingToDo).count)", bundle: .app)
        default: return "Confirm"
        }
    }

    /// One command on the review card. A sentence with several shows one of these each.
    @ViewBuilder private func stepReview(_ plan: VoicePlan) -> some View {
        switch plan {
        case .food(let matches, let missing, let slot):
            foodReview(matches, missing: missing, slot: slot)
        case .stock(let matches, let missing):
            VStack(alignment: .leading, spacing: Spacing.md) {
                Label("Add to At home", systemImage: "refrigerator")
                    .font(.headline)
                    .foregroundStyle(Color.labelPrimary)
                ForEach(matches) { foodRow($0, showsStock: false) }
                missingChips(missing)
            }
        case .cart(let items, let missing):
            listReview(title: "Add to your shopping list", symbol: "cart", names: items.map(\.name), missing: missing)
        case .checklist(let names):
            listReview(title: "Add to your shopping list", symbol: "checklist", names: names, missing: [])
        case .removeCart(let lines, let missing):
            listReview(title: "Remove from your shopping list", symbol: "cart.badge.minus", names: lines.map(\.name), missing: missing, notFound: "Not on your shopping list: ")
        case .removeChecklist(let rows, let missing):
            listReview(title: "Remove from your shopping list", symbol: "checklist", names: rows.map(\.foodName), missing: missing, notFound: "Not on your shopping list: ")
        case .removeStock(let items, let missing):
            listReview(title: "Remove from At home", symbol: "refrigerator",
                       names: items.map { VoiceAnswers.displayName($0.food.name) + " · " + LogFoodSheet.amountText($0.amount, basis: $0.food.basis) },
                       missing: missing, notFound: "Not At home: ")
        default:
            // Things that need no checking (a question, water, a screen) run with the rest.
            Label(Self.stepTitle(plan), systemImage: Self.stepSymbol(plan))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.labelPrimary)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.horizontal, Spacing.md)
                .background(Color.surfaceSecondary.opacity(0.6), in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
                .accessibilityIdentifier("voice.step")
        }
    }

    static func stepTitle(_ plan: VoicePlan) -> String {
        switch plan {
        case .workout(let kind, let minutes):
            return "Start a \(minutes.map { String(localized: "\($0)-minute ", bundle: .app) } ?? "")\(kind.map { $0.title.lowercased() + " " } ?? "")workout"
        case .focus(let focus, let minutes): return "Start a \(minutes.map { "\($0)-minute " } ?? "")\(focus.title.lowercased()) workout"
        case .open(let screen): return String(localized: "Open \(screen.spokenName.localizedForApp)", bundle: .app)
        case .exercise(let exercise): return String(localized: "Show \(exercise.name.localizedForApp)", bundle: .app)
        case .reply(let answer): return answer.title
        case .undoLog(let entry): return String(localized: "Take \(VoiceAnswers.displayName(entry.name)) off today's log", bundle: .app)
        case .amendLog(let entry, let amount):
            return String(localized: "Change \(VoiceAnswers.displayName(entry.name)) to \(LogFoodSheet.amountText(amount, basis: entry.nutritionFood?.basis ?? .grams))", bundle: .app)
        case .water(let millilitres): return String(localized: "Add \(Int(millilitres.rounded())) ml of water", bundle: .app)
        case .weight(let kilograms): return String(localized: "Set your weight to \(kilograms.formatted(.number.precision(.fractionLength(0...1)))) kg", bundle: .app)
        case .reminder(let kind, let hour, let minute):
            return String(localized: "\(Reminder(kind: kind, hour: hour, minute: minute, isOn: true).title) reminder at \(Reminder(kind: kind, hour: hour, minute: minute, isOn: true).timeText)", bundle: .app)
        case .regenerate: return "Build a new meal plan"
        case .recipes(let words): return String(localized: "Find recipes with \(words)", bundle: .app)
        case .chat: return "Ask Nourlo"
        case .notUnderstood(let text): return text
        default: return ""
        }
    }

    static func stepSymbol(_ plan: VoicePlan) -> String {
        switch plan {
        case .workout, .focus: return "figure.run"
        case .open: return "arrow.up.forward.app"
        case .exercise: return "figure.strengthtraining.traditional"
        case .reply(let answer): return answer.symbol
        case .undoLog: return "arrow.uturn.backward"
        case .amendLog: return "pencil"
        case .water: return "drop.fill"
        case .weight: return "scalemass.fill"
        case .reminder: return "bell.fill"
        case .regenerate: return "arrow.triangle.2.circlepath"
        case .recipes: return "book"
        case .chat: return "bubble.left.and.bubble.right"
        case .notUnderstood: return "questionmark.circle"
        default: return "checkmark"
        }
    }

    private func foodReview(_ matches: [VoiceFoodMatch], missing: [String], slot: MealSlot) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            FlapSelect(title: "Log to", selection: Binding(get: { slot }, set: { model.setSlot($0) }),
                       options: MealSlot.allCases, label: \.title, accessibilityIdentifier: "voice.slot")
            ForEach(matches) { match in
                foodRow(match)
            }
            missingChips(missing)
        }
    }

    /// The food being typed for, as it is on the card now.
    private var typingMatch: VoiceFoodMatch? {
        guard let id = typingID else { return nil }
        return model.allMatches.first { $0.id == id }
    }

    private func type(_ field: PortionField, for match: VoiceFoodMatch) {
        model.holdCountdown()
        typingID = match.id
        typingField = field
        showEntry = true
    }

    private var entryTitle: String {
        guard let match = typingMatch else { return "" }
        switch typingField {
        case .kcal: return "Your calories"
        case .count: return String(localized: "How many \(PieceWords.plural(match.pieceName ?? "piece"))", bundle: .app)
        case .amount: return String(localized: "Amount of \(match.food.name.localizedForApp)", bundle: .app)
        }
    }

    private var entryCurrent: String {
        guard let match = typingMatch else { return "" }
        switch typingField {
        case .kcal: return "\(match.kcal)"
        case .count: return (match.count ?? 1).formatted(.number.precision(.fractionLength(0...2)))
        case .amount: return LogFoodSheet.amountText(match.amount, basis: match.food.basis)
        }
    }

    private var entryMessage: String {
        guard let match = typingMatch else { return "" }
        switch typingField {
        case .amount: return Self.amountHint(match.food)
        case .count:
            let piece = LogFoodSheet.amountText(match.pieceAmount ?? 0, basis: match.food.basis)
            return String(localized: "One \(match.pieceName ?? "piece") is about \(piece). The grams and calories follow the number.", bundle: .app)
        case .kcal: return Self.kcalHint(estimate: match.estimatedKcal, amount: LogFoodSheet.amountText(match.amount, basis: match.food.basis))
        }
    }

    static func kcalHint(estimate: Int, amount: String) -> String {
        String(localized: "The estimate is \((estimate).formatted()) kcal for \(amount). Type your own figure if you know it better; protein, carbs and fat follow it.", bundle: .app)
    }

    /// "Type an amount in g, from 1 to 5000."
    static func amountHint(_ food: NutritionFood) -> String {
        let unit = food.basis == .serving ? "servings" : food.basis.rawValue
        let low = food.minimumAmount.formatted(.number.precision(.fractionLength(0...2)))
        let high = food.maximumAmount.formatted(.number.grouping(.never))
        return String(localized: "Type an amount in \(unit), from \(low) to \(high).", bundle: .app)
    }

    /// One food on the card (UX review N17): its name and one plain line ("2 × veggie
    /// burger · 220 g · 493 kcal", "2 tbsp · about 30 g · …"), so a meal can be checked
    /// at a glance. A tap opens the details: other foods the words could mean, − / +,
    /// the amount, the calories (each a box to type into) and Remove.
    private func foodRow(_ match: VoiceFoodMatch, showsStock: Bool = true) -> some View {
        let open = openFoodID == match.id
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(alignment: .center, spacing: Spacing.sm) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(match.food.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.labelPrimary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(match.summary)
                        .font(.footnote.weight(.medium).monospacedDigit())
                        .foregroundStyle(Color.labelPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.numericText())
                        .accessibilityIdentifier("voice.food.summary")
                    if match.estimated {
                        // The amount came from a typical size: worth a look before logging.
                        Text("Estimated amount")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.labelPrimary)
                            .accessibilityIdentifier("voice.food.estimated")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button { toggleDetails(match) } label: {
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Color.labelPrimary)
                        .rotationEffect(.degrees(open ? 180 : 0))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(open ? String(localized: "Close \(match.food.name.localizedForApp)", bundle: .app)
                                         : String(localized: "Change \(match.food.name.localizedForApp)", bundle: .app))
                .accessibilityHint(open ? "" : "Shows other foods, the amount, the calories and Remove")
                .accessibilityIdentifier("voice.food.row")
            }
            // The whole line opens the details too.
            .contentShape(Rectangle())
            .onTapGesture { toggleDetails(match) }
            // Which item At home this comes out of (logging takes it out; undo puts it back).
            // Under the summary it describes, not under the details' Remove button.
            if showsStock { StockSummaryLine(summary: StockStore.shared.summary(for: match.food, amount: match.amount)) }
            if open {
                foodDetails(match)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(Spacing.md)
        .background(Color.surfaceSecondary.opacity(0.6), in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("voice.food")
    }

    /// Opens one food's details (closing any other); touching the card stops the countdown.
    private func toggleDetails(_ match: VoiceFoodMatch) {
        model.holdCountdown()
        withAnimation(reduceMotion ? .reducedFade : .snappyValue) {
            openFoodID = openFoodID == match.id ? nil : match.id
        }
    }

    /// What a tap on a food opens.
    private func foodDetails(_ match: VoiceFoodMatch) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Divider()
            // Another food the words could mean.
            if match.alternatives.count > 1 {
                FlapSelect(title: "Food", selection: Binding(get: { match.food.id }, set: { id in
                    if let food = match.alternatives.first(where: { $0.id == id }) { model.choose(food, for: match) }
                }), options: match.alternatives.map(\.id),
                label: { id in match.alternatives.first { $0.id == id }?.name ?? match.food.name },
                accessibilityIdentifier: "voice.food.choice")
            }
            // How many (when counted) and how much; each box can be typed into.
            HStack(spacing: Spacing.sm) {
                if let count = match.count, let pieceName = match.pieceName {
                    stepButton("minus", name: "One fewer", disabled: count <= 0.5) { model.nudge(match, up: false) }
                    Button { type(.count, for: match) } label: {
                        valueBox(String(localized: "\(count.formatted(.number.precision(.fractionLength(0...2)))) ×", bundle: .app),
                                 minWidth: 52)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "Number of \(PieceWords.plural(pieceName))", bundle: .app))
                    .accessibilityValue(PieceWords.count(count, pieceName))
                    .accessibilityHint("Type how many")
                    .accessibilityIdentifier("voice.food.count")
                    stepButton("plus", name: "One more", disabled: match.amount >= match.food.maximumAmount) { model.nudge(match, up: true) }
                } else {
                    stepButton("minus", name: "Less", disabled: match.amount <= match.food.minimumAmount) { model.nudge(match, up: false) }
                }
                Button { type(.amount, for: match) } label: {
                    valueBox(LogFoodSheet.amountText(match.amount, basis: match.food.basis), minWidth: 76)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Amount")
                .accessibilityValue(LogFoodSheet.amountText(match.amount, basis: match.food.basis))
                .accessibilityHint("Type the amount")
                .accessibilityIdentifier("voice.food.amount")
                if match.count == nil {
                    stepButton("plus", name: "More", disabled: match.amount >= match.food.maximumAmount) { model.nudge(match, up: true) }
                }
                Spacer(minLength: 0)
            }
            // Calories: a box like the amount, said in words whether it's the estimate or theirs.
            HStack(alignment: .center, spacing: Spacing.sm) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Calories")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.labelPrimary)
                    Text(match.kcalOverride == nil ? "Estimated from the food and amount. Tap to type your own."
                                                   : "Your own figure. Tap to change it or use the estimate.")
                        .font(.caption)
                        .foregroundStyle(Color.labelPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button { type(.kcal, for: match) } label: {
                    HStack(spacing: 3) {
                        if match.kcalOverride != nil {
                            Image(systemName: "pencil").font(.caption2.weight(.bold)).accessibilityHidden(true)
                        }
                        Text(String(localized: "\((match.kcal).formatted()) kcal", bundle: .app))
                            .contentTransition(.numericText())
                    }
                    .modifier(ValueBoxStyle(minWidth: 76))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Calories")
                .accessibilityValue(match.kcalOverride == nil ? String(localized: "\((match.kcal).formatted()) kcal, estimated", bundle: .app) : String(localized: "\((match.kcal).formatted()) kcal, your value", bundle: .app))
                .accessibilityHint("Type your own calories")
                .accessibilityIdentifier("voice.food.kcal")
            }
            Button(role: .destructive) {
                if openFoodID == match.id { openFoodID = nil }
                model.remove(match)
            } label: {
                Label("Remove", systemImage: "trash")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.brandDanger)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Remove \(match.food.name.localizedForApp)", bundle: .app))
            .accessibilityIdentifier("voice.food.remove")
        }
    }

    /// A number in a box that opens a dialog to type it (count, amount).
    private func valueBox(_ text: String, minWidth: CGFloat) -> some View {
        Text(text)
            .contentTransition(.numericText())
            .modifier(ValueBoxStyle(minWidth: minWidth))
    }

    private func stepButton(_ symbol: String, name: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color.labelPrimary)
                .frame(width: 32, height: 32)
                .background(Color.surfaceSecondary, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(ScalePressStyle())
        .buttonRepeatBehavior(.enabled)
        .disabled(disabled)
        .opacity(disabled ? 0.35 : 1)
        .accessibilityLabel(name)
    }

    private func listReview(title: String, symbol: String, names: [String], missing: [String], notFound: String = "Couldn't find: ") -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Label(title, systemImage: symbol)
                .font(.headline)
                .foregroundStyle(Color.labelPrimary)
            ForEach(names, id: \.self) { name in
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.horizontal, Spacing.md)
                    .background(Color.surfaceSecondary.opacity(0.6), in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
            }
            missingNote(missing, lead: notFound)
        }
    }

    /// Words that found no food: each one a chip to type again, with the nearest foods to tap instead.
    @ViewBuilder private func missingChips(_ missing: [String]) -> some View {
        ForEach(missing, id: \.self) { word in
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack(spacing: Spacing.sm) {
                    Button {
                        model.holdCountdown()
                        retypedText = word
                        retyping = word
                    } label: {
                        HStack(spacing: Spacing.xs + 2) {
                            Image(systemName: "questionmark.circle.fill").foregroundStyle(Color.brandAmber)
                            Text("\u{201C}\(word)\u{201D}" as String)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.labelPrimary)
                                .lineLimit(2)
                            Image(systemName: "pencil").font(.caption.weight(.bold)).foregroundStyle(Color.labelSecondary)
                        }
                        .padding(.horizontal, Spacing.md)
                        .frame(minHeight: 44)
                        .background(Color.brandAmberLight.opacity(0.6), in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "Not found: \(word)", bundle: .app))
                    .accessibilityHint("Type it another way")
                    .accessibilityIdentifier("voice.missing.chip")
                    Spacer(minLength: 0)
                    Button { model.dismissMissing(word) } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color.labelSecondary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "Leave out \(word)", bundle: .app))
                }
                let options = model.suggestions[word] ?? []
                if options.isEmpty {
                    Text("Nothing close in the food list. Tap the word to type it another way.")
                        .font(.caption)
                        .foregroundStyle(Color.labelSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Did you mean")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.labelSecondary)
                    ForEach(options.prefix(3)) { food in
                        Button { model.resolveMissing(word, with: food) } label: {
                            HStack {
                                Text(food.name)
                                    .font(.subheadline)
                                    .foregroundStyle(Color.labelPrimary)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                                Image(systemName: "plus.circle.fill").foregroundStyle(Color.progress)
                            }
                            .padding(.horizontal, Spacing.md)
                            .frame(minHeight: 44)
                            .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).strokeBorder(Color.hairline, lineWidth: 1))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(String(localized: "Use \(food.name.localizedForApp)", bundle: .app))
                        .accessibilityIdentifier("voice.missing.suggestion")
                    }
                }
            }
            .padding(Spacing.md)
            .background(Color.surfaceSecondary.opacity(0.6), in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("voice.missing")
        }
    }

    @ViewBuilder private func missingNote(_ missing: [String], lead: String = "Couldn't find: ") -> some View {
        if !missing.isEmpty {
            Label(lead.localizedForApp + missing.joined(separator: ", "), systemImage: "questionmark.circle")
                .font(.footnote)
                .foregroundStyle(Color.brandDanger)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("voice.missing")
        }
    }

    // MARK: Done and failed

    private var done: some View {
        VStack(spacing: Spacing.lg) {
            Spacer(minLength: 0)
            if let answer = model.answer {
                answerCard(answer)
                if model.canUndo {
                    Text(model.message)
                        .font(.footnote)
                        .foregroundStyle(Color.labelSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("voice.result")
                }
            } else {
                Image(systemName: model.canUndo ? "checkmark.circle.fill" : "text.bubble.fill")
                    .font(.system(.largeTitle).weight(.medium)).imageScale(.large)
                    .foregroundStyle(Color.progress)
                    .accessibilityHidden(true)
                Text(model.message)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.labelPrimary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("voice.result")
            }
            if model.canUndo {
                Button("Undo") { model.undoLast() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.labelPrimary)
                    .frame(minWidth: 88, minHeight: 44)
                    .accessibilityIdentifier("voice.undo")
            }
            Button { model.start() } label: {
                Label(model.photoMode ? "Snap another" : "Say another", systemImage: model.photoMode ? "camera.fill" : "mic.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.labelPrimary)
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("voice.again")
            Spacer(minLength: 0)
        }
    }

    /// A question's answer: what was asked about, the number, one line of context.
    private func answerCard(_ answer: VoiceAnswer) -> some View {
        VStack(spacing: Spacing.sm) {
            if !model.transcript.isEmpty {
                Text("\u{201C}\(model.transcript)\u{201D}" as String)
                    .font(.footnote)
                    .foregroundStyle(Color.labelSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            Image(systemName: answer.symbol)
                .font(.title.weight(.semibold))
                .foregroundStyle(Color.progress)
                .frame(height: 34)
                .accessibilityHidden(true)
            Text(answer.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.labelSecondary)
            Text(answer.value)
                .font(.system(.largeTitle, design: .rounded).weight(.bold).monospacedDigit())
                .foregroundStyle(Color.labelPrimary)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
                .lineLimit(3)
                .accessibilityIdentifier("voice.answer.value")
            if !answer.detail.isEmpty {
                Text(answer.detail)
                    .font(.subheadline)
                    .foregroundStyle(Color.labelSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if VoiceSpeaker.shouldSpeak {
                Button { VoiceSpeaker.shared.speak(answer.spoken, language: model.language) } label: {
                    Label("Say it again", systemImage: "speaker.wave.2.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.labelPrimary)
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("voice.answer.speak")
            }
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(Color.hairline, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("voice.answer")
    }

    private func failed(_ message: String) -> some View {
        VStack(spacing: Spacing.lg) {
            Spacer(minLength: 0)
            Image(systemName: model.photoMode ? "photo" : "mic.slash.fill")
                .font(.largeTitle.weight(.medium))
                .foregroundStyle(Color.labelSecondary)
                .accessibilityHidden(true)
            if !model.transcript.isEmpty {
                Text("\u{201C}\(model.transcript)\u{201D}" as String)
                    .font(.footnote)
                    .foregroundStyle(Color.labelSecondary)
                    .multilineTextAlignment(.center)
            }
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Color.labelPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("voice.error")
            nourloAIButton
            if model.permissionDenied {
                PrimaryButton(title: "Open Settings", systemImage: "gear") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .frame(maxWidth: 260)
            } else {
                PrimaryButton(title: "Try again", systemImage: model.photoMode ? "camera.fill" : "mic.fill") { model.start() }
                    .frame(maxWidth: 260)
                    .accessibilityIdentifier("voice.retry")
            }
            Spacer(minLength: 0)
        }
    }
}

/// The bordered box for a number that a tap lets you type (count, amount, calories).
private struct ValueBoxStyle: ViewModifier {
    let minWidth: CGFloat
    func body(content: Content) -> some View {
        content
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(Color.labelPrimary)
            .lineLimit(1)
            .fixedSize() // "1,700 g" whole, never "1,700…"
            .padding(.horizontal, Spacing.sm)
            .frame(minWidth: minWidth, minHeight: 32)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).strokeBorder(Color.hairline, lineWidth: 1))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }
}
