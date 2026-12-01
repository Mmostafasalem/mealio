import SwiftUI

/// Profile's first screen: the person's card (tap to edit name and photo) and
/// a short list of categories. Every setting lives on its category's own page
/// (`ProfileCategoryPages.swift`), so this screen fits on one screen.
struct ProfileView: View {
    @AppStorage(VoiceLanguage.storageKey) private var languageCode = VoiceLanguage.deviceDefault.rawValue

    @State private var vm = ProfileViewModel()
    @State private var health = HealthService.shared
    @State private var sync = PrivateSyncService.shared
    @State private var themes = ThemeStore.shared
    @State private var reminders = ReminderStore.shared
    @State private var currency = CurrencyStore.shared

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        EditProfileView(vm: vm)
                    } label: {
                        ProfileCard(vm: vm)
                    }
                    .accessibilityIdentifier("profile.card")
                    .tourTarget(.profileCard)
                    .accessibilityHint("Change your name and photo")
                }

                // Four groups (UX review N18): My goals, Food preferences, App settings,
                // Privacy and help. The pages themselves didn't move.
                Section {
                    category(.goals, value: String(localized: "\(vm.profile.dailyCalorieGoal.formatted()) kcal", bundle: .app)) {
                        GoalsTargetsPage(vm: vm)
                    }
                } header: { groupHeader("My goals") }

                Section {
                    category(.food, value: nil) { FoodDietPage(vm: vm) }
                } header: { groupHeader("Food preferences") }

                Section {
                    category(.features, value: String(localized: "\(AppState.shared.enabledFeatures.count) of \(AppFeature.allCases.count)", bundle: .app)) {
                        FeaturesPage()
                    }
                    category(.currency, value: Money.current.code) { CurrencySettingsView() }
                    category(.appearance, value: themes.theme.name) { AppearancePage() }
                    // Language and voice are one page: the app's language is the one voice listens in.
                    category(.language, value: VoiceLanguage(rawValue: languageCode)?.name) { VoiceSettingsView() }
                    category(.notifications, value: reminders.isEnabled ? "On" : "Off") { RemindersView() }
                } header: { groupHeader("App settings") }

                Section {
                    if AIAccountService.shared.offersOnlineAI {
                        category(.ai, value: nil) { AIAccountPage() }
                    }
                    category(.data, value: sync.isEnabled ? "iCloud on" : nil) { DataICloudPage(vm: vm) }
                    category(.help, value: nil) { HelpLegalPage() }
                } header: { groupHeader("Privacy and help") }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(.compact)
            .environment(\.defaultMinListRowHeight, 44)
            .environment(\.defaultMinListHeaderHeight, 0)
            .contentMargins(.top, Spacing.xs, for: .scrollContent)
            .profileCanvas()
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear { vm.load() }
        .task { await health.refreshReads() }
    }

    /// A small group name above each card, so the four headers don't push Help & legal
    /// off the first screen.
    private func groupHeader(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.labelSecondary)
            .textCase(nil)
            .accessibilityAddTraits(.isHeader)
    }

    private func category<Destination: View>(_ kind: ProfileCategory, value: String?,
                                             @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink {
            destination()
        } label: {
            ProfileCategoryRow(kind: kind, value: value)
        }
        .accessibilityIdentifier(kind.identifier)
        .accessibilityValue(value ?? "")
        .modifier(ProfileTourTarget(kind: kind))
        // Outermost, so the list reads it on every row: rows the tour points at were taller.
        .listRowInsets(EdgeInsets(top: Spacing.xs, leading: Spacing.lg, bottom: Spacing.xs, trailing: Spacing.lg))
    }
}

/// The categories on Profile's first screen, in order.
enum ProfileCategory: String, CaseIterable {
    case goals, food, currency, features, appearance, language, notifications, ai, data, help

    var title: String {
        switch self {
        case .goals: return "Goals & targets"
        case .food: return "Food & diet"
        case .currency: return "Currency & prices"
        case .features: return "Features"
        case .appearance: return "Appearance"
        case .language: return "Language"
        case .notifications: return "Notifications"
        case .ai: return "AI & account"
        case .data: return "Data & iCloud"
        case .help: return "Help & legal"
        }
    }

    var symbol: String {
        switch self {
        case .goals: return "target"
        case .food: return "leaf.fill"
        case .currency: return "banknote.fill"
        case .features: return "square.grid.2x2.fill"
        case .appearance: return "paintpalette.fill"
        case .language: return "globe"
        case .notifications: return "bell.badge.fill"
        case .ai: return "sparkles"
        case .data: return "icloud.fill"
        case .help: return "questionmark.circle.fill"
        }
    }

    /// Settings-style tile colours (system colours, one hue per row), so each row is easy
    /// to find at a glance. Never ink: in dark mode ink is near-white under a white glyph.
    var tint: Color {
        switch self {
        case .goals: return .orange
        case .food: return .green
        case .currency: return .mint
        case .features: return .indigo
        case .appearance: return .cyan
        case .language: return .blue
        case .notifications: return .red
        case .ai: return .purple
        case .data: return .teal
        case .help: return .gray
        }
    }

    /// Kept: `profile.reminders` is what UI tests always tapped. (`profile.voice` went with
    /// the Voice row; its page is under `profile.category.language` now.)
    var identifier: String {
        switch self {
        case .notifications: return "profile.reminders"
        default: return "profile.category." + rawValue
        }
    }
}

private struct ProfileCategoryRow: View {
    let kind: ProfileCategory
    let value: String?
    @ScaledMetric(relativeTo: .body) private var scaledTile: CGFloat = 28
    /// Grows with the text but stops at 44 pt, so the name keeps the width at the largest sizes.
    private var tile: CGFloat { min(scaledTile, 44) }
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: Spacing.md) {
            Image(systemName: kind.symbol)
                .font(.system(size: tile * 0.52, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: tile, height: tile)
                .background(kind.tint.gradient, in: RoundedRectangle(cornerRadius: tile * 0.26, style: .continuous))
                .accessibilityHidden(true)
            if dynamicTypeSize.isAccessibilitySize {
                // Large text: the value goes under the name instead of squeezing it.
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(kind.title)
                        .foregroundStyle(Color.labelPrimary)
                    if let value { valueText(value) }
                }
                Spacer(minLength: 0)
            } else {
                Text(kind.title)
                    .foregroundStyle(Color.labelPrimary)
                Spacer(minLength: Spacing.sm)
                if let value { valueText(value).lineLimit(1) }
            }
        }
    }

    private func valueText(_ value: String) -> some View {
        Text(value)
            .font(.subheadline)
            .foregroundStyle(Color.labelSecondary)
            .accessibilityHidden(true)
    }
}

/// The person's card at the top of Profile: photo or initials, name, goal.
private struct ProfileCard: View {
    let vm: ProfileViewModel
    @ScaledMetric(relativeTo: .headline) private var avatar: CGFloat = 52
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // Large text: the photo goes above the name, which then gets the card's full width.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(spacing: Spacing.md))
        layout {
            ProfileAvatar(size: min(avatar, 80), name: vm.profile.name)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(vm.profile.name.isEmpty ? "Add your name" : vm.profile.name)
                    .font(.headline)
                    .foregroundStyle(Color.labelPrimary)
                Text(vm.profile.weightGoal.displayName + String(localized: " · \(vm.profile.dailyCalorieGoal.formatted()) kcal a day", bundle: .app))
                    .font(.subheadline).foregroundStyle(Color.labelSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    ProfileView()
}

/// The Profile rows the guided tour points at.
private struct ProfileTourTarget: ViewModifier {
    let kind: ProfileCategory
    func body(content: Content) -> some View {
        switch kind {
        case .goals: content.tourTarget(.profileTargets)
        case .appearance: content.tourTarget(.profileAppearance)
        case .help: content.tourTarget(.profileHelp)
        default: content
        }
    }
}

extension View {
    /// The one background for Profile and every page under it: the app's grainy canvas
    /// instead of the system's grey, so pushing a page doesn't change the colour behind it.
    func profileCanvas() -> some View {
        scrollContentBackground(.hidden)
            .background { GrainyGradient().ignoresSafeArea() }
    }
}
