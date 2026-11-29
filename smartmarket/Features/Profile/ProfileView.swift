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

                Section {
                    category(.goals, value: String(localized: "\(vm.profile.dailyCalorieGoal.formatted()) kcal", bundle: .app)) {
                        GoalsTargetsPage(vm: vm)
                    }
                    category(.food, value: nil) { FoodDietPage(vm: vm) }
                    category(.currency, value: Money.current.code) { CurrencySettingsView() }
                    category(.features, value: String(localized: "\(AppState.shared.enabledFeatures.count) of \(AppFeature.allCases.count)", bundle: .app)) {
                        FeaturesPage()
                    }
                }

                Section {
                    category(.appearance, value: themes.theme.name) { AppearancePage() }
                    category(.language, value: VoiceLanguage(rawValue: languageCode)?.name) { LanguageSettingsView() }
                    category(.voice, value: VoiceLanguage(rawValue: languageCode)?.name) { VoiceSettingsView() }
                    category(.notifications, value: reminders.isEnabled ? "On" : "Off") { RemindersView() }
                    if AIAccountService.shared.offersOnlineAI {
                        category(.ai, value: nil) { AIAccountPage() }
                    }
                    category(.data, value: sync.isEnabled ? "iCloud on" : nil) { DataICloudPage(vm: vm) }
                    category(.help, value: nil) { HelpLegalPage() }
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(.compact)
            .environment(\.defaultMinListRowHeight, 44)
            .contentMargins(.top, Spacing.xs, for: .scrollContent)
            .scrollContentBackground(.hidden)
            .background { GrainyGradient().ignoresSafeArea() }
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear { vm.load() }
        .task { await health.refreshReads() }
    }

    private func category<Destination: View>(_ kind: ProfileCategory, value: String?,
                                             @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink {
            destination()
        } label: {
            ProfileCategoryRow(kind: kind, value: value)
        }
        .listRowInsets(EdgeInsets(top: 4, leading: Spacing.lg, bottom: 4, trailing: Spacing.lg))
        .accessibilityIdentifier(kind.identifier)
        .accessibilityValue(value ?? "")
        .modifier(ProfileTourTarget(kind: kind))
    }
}

/// The categories on Profile's first screen, in order.
enum ProfileCategory: String, CaseIterable {
    case goals, food, currency, features, appearance, language, voice, notifications, ai, data, help

    var title: String {
        switch self {
        case .goals: return "Goals & targets"
        case .food: return "Food & diet"
        case .currency: return "Currency & prices"
        case .features: return "Features"
        case .appearance: return "Appearance"
        case .language: return "Language"
        case .voice: return "Voice"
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
        case .voice: return "mic.fill"
        case .notifications: return "bell.badge.fill"
        case .ai: return "sparkles"
        case .data: return "icloud.fill"
        case .help: return "questionmark.circle.fill"
        }
    }

    /// Settings-style tile colours, so each row is easy to find at a glance.
    var tint: Color {
        switch self {
        case .goals: return .orange
        case .food: return .green
        case .currency: return Color(red: 0.13, green: 0.6, blue: 0.45)
        case .features: return .indigo
        case .appearance: return .brandPrimary
        case .language: return .blue
        case .voice: return .red
        case .notifications: return Color(red: 0.95, green: 0.3, blue: 0.3)
        case .ai: return .purple
        case .data: return .blue
        case .help: return .gray
        }
    }

    /// Kept: `profile.voice` and `profile.reminders` are what UI tests always tapped.
    var identifier: String {
        switch self {
        case .voice: return "profile.voice"
        case .notifications: return "profile.reminders"
        default: return "profile.category." + rawValue
        }
    }
}

private struct ProfileCategoryRow: View {
    let kind: ProfileCategory
    let value: String?
    @ScaledMetric(relativeTo: .body) private var tile: CGFloat = 28

    var body: some View {
        HStack(spacing: Spacing.md) {
            Image(systemName: kind.symbol)
                .font(.system(size: tile * 0.52, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: tile, height: tile)
                .background(kind.tint.gradient, in: RoundedRectangle(cornerRadius: tile * 0.26, style: .continuous))
                .accessibilityHidden(true)
            Text(kind.title)
                .foregroundStyle(Color.labelPrimary)
            Spacer(minLength: Spacing.sm)
            if let value {
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(Color.labelSecondary)
                    .lineLimit(1)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 0)
    }
}

/// The person's card at the top of Profile: photo or initials, name, goal.
private struct ProfileCard: View {
    let vm: ProfileViewModel

    var body: some View {
        HStack(spacing: Spacing.md) {
            ProfileAvatar(size: 52, name: vm.profile.name)
            VStack(alignment: .leading, spacing: 4) {
                Text(vm.profile.name.isEmpty ? "Add your name" : vm.profile.name)
                    .font(.headline)
                    .foregroundStyle(Color.labelPrimary)
                Text(vm.profile.weightGoal.displayName + String(localized: " · \(vm.profile.dailyCalorieGoal.formatted()) kcal a day", bundle: .app))
                    .font(.subheadline).foregroundStyle(Color.labelSecondary)
            }
        }
        .padding(.vertical, 0)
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
