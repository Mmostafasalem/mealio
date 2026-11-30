import SwiftUI

/// Everything needed to explain one exercise.
struct ExerciseGuide: Identifiable {
    let id = UUID()
    let name: String
    /// The RepDB pictures to show. Train shows RepDB's pictures only: no picture, no demo.
    let picture: String?
    /// How to do it, one instruction per step.
    let steps: [String]
    var muscles: String? = nil
    var equipment: String? = nil
    var level: String? = nil
    /// What to do in this workout, e.g. "3 × 10 · rest 60 sec".
    var prescription: String? = nil

    init(exercise: Exercise) {
        name = exercise.name
        picture = exercise.picture
        steps = Self.sentences(exercise.howTo.localizedForApp)
        muscles = exercise.muscles.localizedForApp
        equipment = exercise.equipment.localizedForApp
        level = exercise.level.title.localizedForApp
        prescription = String(localized: "Typical: \(exercise.prescription.localizedForApp)", bundle: .app)
    }

    /// A step in a workout. Uses the catalogue entry when the name matches one.
    init(step: WorkoutExercise) {
        let known = Self.catalogueEntry(named: step.name)
        // A retired exercise in a saved workout shows as the RepDB exercise that replaced it.
        let retired = Exercise.retiredByName.first { $0.0.caseInsensitiveCompare(step.name) == .orderedSame }?.1
        name = retired?.name ?? step.name
        picture = known?.picture
        let cue = step.note.isEmpty ? (known?.howTo ?? "") : step.note
        steps = Self.sentences(cue.localizedForApp)
        muscles = known?.muscles.localizedForApp
        equipment = known?.equipment.localizedForApp
        prescription = step.restSeconds > 0 ? String(localized: "\(step.prescription.localizedForApp) · rest \(step.restSeconds) sec", bundle: .app) : step.prescription
    }

    /// The catalogue exercise a step is: by its name, or for an interval block
    /// ("Jump rope intervals") by the drill it is made of.
    static func catalogueEntry(named name: String) -> Exercise? {
        if let known = Exercise.closestMatch(name: name) { return known }
        let suffix = " intervals"
        guard name.lowercased().hasSuffix(suffix) else { return nil }
        return Exercise.closestMatch(name: String(name.dropLast(suffix.count)))
    }

    /// What VoiceOver reads for the demo.
    var demoDescription: String {
        guard let muscles, !muscles.isEmpty else { return String(localized: "Demonstration of \(name)", bundle: .app) }
        return String(localized: "Demonstration of \(name), works \(muscles.lowercased())", bundle: .app)
    }

    private static func sentences(_ text: String) -> [String] {
        // Sentence ends in the app's languages too (Chinese and Japanese "。", Arabic "؛").
        let stop = text.contains("。") ? "。" : "."
        return text.split(whereSeparator: { ".;。؛！？!?".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { $0.prefix(1).uppercased() + $0.dropFirst() + stop }
    }
}

/// A full-screen explanation of one exercise: the movement playing large,
/// the start and finish positions side by side, then numbered steps.
struct ExerciseGuideSheet: View {
    let guide: ExerciseGuide
    @Environment(\.dismiss) private var dismiss
    /// The step number's disc grows with the text so two-digit numbers never clip.
    @ScaledMetric(relativeTo: .footnote) private var stepBadge: CGFloat = 26

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text(guide.name)
                            .font(.system(.title, design: .rounded).weight(.bold))
                            .foregroundStyle(Color.labelPrimary)
                            .accessibilityAddTraits(.isHeader)
                        if let muscles = guide.muscles {
                            Text(String(localized: "Works: \(muscles)", bundle: .app)).font(.subheadline).foregroundStyle(Color.labelSecondary)
                        }
                        if let prescription = guide.prescription, !prescription.isEmpty {
                            Text(prescription)
                                .font(.headline).monospacedDigit()
                                .foregroundStyle(Color.labelPrimary)
                                .padding(.top, Spacing.xs)
                        }
                    }

                    if let picture = guide.picture, ExercisePictures.shared.has(picture) {
                        ExercisePictureDemo(picture: picture, description: guide.demoDescription)
                            .frame(maxWidth: .infinity)
                            .frame(height: 300)
                            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(Color.hairline, lineWidth: 1))

                        if ExercisePictures.shared.frames(for: picture).count > 1 {
                            HStack(spacing: Spacing.sm) {
                                keyFrame(number: 1, label: "Start", tile: true) {
                                    ExercisePictureView(picture: picture, frame: .start).aspectRatio(1, contentMode: .fit)
                                }
                                Image(systemName: "arrow.right")
                                    .font(.headline)
                                    .foregroundStyle(Color.labelSecondary)
                                    .accessibilityHidden(true)
                                keyFrame(number: 2, label: "Finish", tile: true) {
                                    ExercisePictureView(picture: picture, frame: .peak).aspectRatio(1, contentMode: .fit)
                                }
                            }
                        }
                        // RepDB's licence asks for this credit wherever its pictures are shown.
                        RepDBCredit()
                    }

                    if !guide.steps.isEmpty {
                        VStack(alignment: .leading, spacing: Spacing.md) {
                            Text("How to do it").font(.sectionTitle)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(Array(guide.steps.enumerated()), id: \.offset) { index, step in
                                HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                                    // A step number is a marker, not an action: the tint, not the accent.
                                    Text("\(index + 1)" as String)
                                        .font(.footnote.weight(.bold)).monospacedDigit()
                                        .foregroundStyle(Color.labelPrimary)
                                        .frame(width: stepBadge, height: stepBadge)
                                        .background(Color.brandLight, in: Circle())
                                    Text(step).font(.body).foregroundStyle(Color.labelPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }

                    if guide.equipment != nil || guide.level != nil {
                        VStack(alignment: .leading, spacing: Spacing.sm) {
                            if let equipment = guide.equipment { Label(String(localized: "Equipment: \(equipment)", bundle: .app), systemImage: "wrench.and.screwdriver") }
                            if let level = guide.level { Label(String(localized: "Level: \(level)", bundle: .app), systemImage: "chart.bar.fill") }
                        }
                        .font(.subheadline)
                        .foregroundStyle(Color.labelSecondary)
                    }

                    Label(WorkoutBuilder.safetyNote, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(Color.labelSecondary)
                }
                .padding(Spacing.xl)
            }
            .background(Color.surfaceGrouped.ignoresSafeArea())
            .navigationTitle("How to")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("exerciseGuide.done")
                }
            }
        }
        .presentationDragIndicator(.visible)
    }

    private func keyFrame<Picture: View>(number: Int, label: String, tile: Bool = false, @ViewBuilder picture: () -> Picture) -> some View {
        VStack(spacing: Spacing.xs) {
            picture()
                .padding(Spacing.sm)
                .frame(maxWidth: .infinity)
                .background(tile ? ExercisePictureColor.tile : Color.surface, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous).strokeBorder(Color.hairline, lineWidth: 1))
            // "Start" and "Finish" here are positions, not buttons.
            Text(verbatim: "\(number). \(AppLocalization.translate(label, context: "position"))")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.labelPrimary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "\(AppLocalization.translate(label, context: "position")) position", bundle: .app))
    }
}

#Preview {
    ExerciseGuideSheet(guide: ExerciseGuide(exercise: Exercise.catalog[0]))
}
