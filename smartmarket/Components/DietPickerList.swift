import SwiftUI

/// Every diet, religious rule, allergy and health goal, in four groups with a search
/// field and one plain line under each name. Used by onboarding's "What do you eat?" and
/// Profile › Dietary preferences. Choosing one turns off those that can't go with it, and
/// a short line says so.
struct DietPickerList: View {
    let selected: Set<DietaryPreference>
    let onToggle: (DietaryPreference) -> Void
    /// Side padding of the rows (the onboarding scaffold already pads its content).
    var horizontalPadding: CGFloat = 0

    @State private var query = ""
    /// "Vegetarian was turned off: it can't go with Vegan."
    @State private var notice: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func matches(_ pref: DietaryPreference) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return true }
        return pref.displayName.lowercased().contains(q) || pref.summary.lowercased().contains(q)
            || pref.group.title.lowercased().contains(q)
    }

    private var groups: [(group: DietaryPreference.Group, items: [DietaryPreference])] {
        DietaryPreference.Group.allCases.compactMap { group in
            let items = group.preferences.filter(matches)
            return items.isEmpty ? nil : (group, items)
        }
    }

    var body: some View {
        VStack(spacing: Spacing.md) {
            searchField
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Spacing.lg) {
                    if let notice {
                        Label(notice, systemImage: "arrow.triangle.2.circlepath")
                            .font(.footnote)
                            .foregroundStyle(Color.labelPrimary)
                            .padding(Spacing.md)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.surfaceSecondary, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
                            .accessibilityIdentifier("diet.notice")
                    }
                    if groups.isEmpty {
                        Text("Nothing matches \u{201C}\(query)\u{201D}.")
                            .font(.subheadline)
                            .foregroundStyle(Color.labelSecondary)
                    }
                    ForEach(groups, id: \.group) { entry in
                        section(entry.group, items: entry.items)
                    }
                }
                .padding(.horizontal, horizontalPadding)
                .padding(.bottom, Spacing.xl)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .bottomScrollFade()
            .accessibilityIdentifier("diet.list")
        }
    }

    private var searchField: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.labelSecondary)
            // The hint in secondary ink: the system placeholder grey is under 2:1 on white.
            let hint = String(localized: "Search \(DietaryPreference.allCases.count) diets and allergies", bundle: .app)
            TextField(text: $query, prompt: Text(verbatim: hint).foregroundStyle(Color.labelSecondary)) { Text(verbatim: hint) }
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .accessibilityIdentifier("diet.search")
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color.labelTertiary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, -Spacing.md)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, Spacing.lg)
        .frame(minHeight: 48)
        .background(Color.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.hairline, lineWidth: 1))
        .padding(.horizontal, horizontalPadding)
    }

    private func section(_ group: DietaryPreference.Group, items: [DietaryPreference]) -> some View {
        let chosen = group.preferences.filter(selected.contains).count
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(spacing: Spacing.sm) {
                Image(systemName: group.symbol).font(.footnote.weight(.semibold))
                Text(group.title).font(.subheadline.weight(.bold))
                Spacer()
                if chosen > 0 {
                    Text("\(chosen)" as String)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color.onAccent)
                        .monospacedDigit()
                        .padding(.horizontal, Spacing.sm).padding(.vertical, Spacing.xs / 2)
                        .background(Color.dullPink, in: Capsule())
                        .accessibilityLabel(String(localized: "\(chosen) chosen", bundle: .app))
                }
            }
            .foregroundStyle(Color.labelPrimary)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("diet.group.\(group.rawValue)")

            VStack(spacing: Spacing.sm) {
                ForEach(items) { pref in row(pref) }
            }

            if group == .allergies && query.isEmpty {
                Text("Mustard, celery and sulphite allergies aren't on the list: they hide in too many foods for Nourlo to check them honestly. Always read the label.")
                    .font(.caption)
                    .foregroundStyle(Color.labelSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func row(_ pref: DietaryPreference) -> some View {
        let isOn = selected.contains(pref)
        return Button {
            let dropped = isOn ? [] : selected.ordered.filter { pref.incompatible.contains($0) }
            onToggle(pref)
            withAnimation(reduceMotion ? nil : .snappy) {
                // Whole sentences, so each language can word them (no "was"/"were" glued in code).
                let names = dropped.map(\.displayName.localizedForApp).joined(separator: ", ")
                let chosen = pref.displayName.localizedForApp
                notice = dropped.isEmpty ? nil
                    : dropped.count == 1 ? String(localized: "\(names) was turned off: it can't go with \(chosen).", bundle: .app)
                    : String(localized: "\(names) were turned off: they can't go with \(chosen).", bundle: .app)
            }
        } label: {
            HStack(alignment: .top, spacing: Spacing.md) {
                // The shared icon tile, like the option rows; the outline alone says "chosen".
                IconTile(symbol: pref.sfSymbol, size: 32, font: .subheadline.weight(.semibold))
                VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                    Text(pref.displayName)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.labelPrimary)
                    Text(pref.summary)
                        .font(.footnote)
                        .foregroundStyle(Color.labelSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.md)
            .frame(minHeight: 56)
            // No tick: a chosen row gets the app's drawn outline over a faint accent wash.
            .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
            .selectionOutline(isOn, cornerRadius: Radius.chip)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isOn)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(pref.displayName)
        .accessibilityValue(pref.summary)
        .accessibilityAddTraits(isOn ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier("onboarding.diet.\(pref.rawValue)")
    }
}

#Preview {
    DietPickerList(selected: [.vegan, .peanutAllergy], onToggle: { _ in })
        .padding()
}
