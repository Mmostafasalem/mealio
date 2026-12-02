import SwiftUI

// Each Profile category's own page. Everything here used to be one long Profile
// screen; the settings, their footers and their accessibility identifiers are
// unchanged, only grouped.

// MARK: - Goals & targets

struct GoalsTargetsPage: View {
    @Bindable var vm: ProfileViewModel

    var body: some View {
        List {
            Section {
                MetricTile(title: "Daily goal", value: vm.profile.dailyCalorieGoal.formatted(), unit: "kcal", icon: "target")
                MetricTile(title: "Protein", value: "\(vm.currentMacros.proteinG)", unit: "g", icon: "fish")
                MetricTile(title: "Carbs", value: "\(vm.currentMacros.carbsG)", unit: "g", icon: "leaf")
                MetricTile(title: "Fat", value: "\(vm.currentMacros.fatG)", unit: "g", icon: "drop")
                NavigationLink {
                    EditTargetsView(vm: vm)
                } label: {
                    Label("Change daily targets", systemImage: "slider.horizontal.3")
                        .foregroundStyle(Color.brandPrimary)
                }
                .accessibilityIdentifier("profile.targets")
            } header: {
                Text("Daily targets")
            } footer: {
                Text(vm.targetOverrides.isEmpty
                     ? "Recommended for your body stats and goal. Change them if you or your coach prefer other numbers."
                     : "You set your own targets. Use recommended in Change daily targets to go back.")
            }

            Section("Your body and goal") {
                MetricTile(title: "Calories your body uses at rest (BMR)", value: Int(vm.profile.bmr).formatted(), unit: "kcal", icon: "flame")
                NavigationLink {
                    EditGoalView(vm: vm)
                } label: {
                    LabeledContent {
                        // Secondary like every other row value (the link drew it in ink).
                        Text(vm.profile.weightGoal.displayName).foregroundStyle(Color.labelSecondary)
                    } label: {
                        Label("Goal", systemImage: "arrow.up.forward")
                    }
                }
                .accessibilityIdentifier("profile.goal")
                NavigationLink {
                    EditBodyStatsView(vm: vm)
                } label: { Label("Body stats", systemImage: "figure") }
                .accessibilityIdentifier("profile.bodyStats")
            }
        }
        .listStyle(.insetGrouped)
        .profileCanvas()
        .navigationTitle("Goals & targets")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Food & diet

struct FoodDietPage: View {
    @Bindable var vm: ProfileViewModel
    @AppStorage(WeeklyReset.startDayKey) private var weekStartDay = 2
    /// Watched so the split's name updates when it changes in its own screen.
    @AppStorage(MealSplit.storageKey) private var mealSplitData = Data()
    @AppStorage(WeeklyReset.askKey) private var weeklyResetAsk = true

    var body: some View {
        List {
            Section("Your food") {
                NavigationLink {
                    EditDietaryPrefsView(vm: vm)
                } label: { Label("Dietary preferences", systemImage: "leaf") }
                .accessibilityIdentifier("profile.diet")
                NavigationLink {
                    EditFavoriteFoodsView(vm: vm)
                } label: { Label("Favourite foods", systemImage: "heart") }
                .accessibilityIdentifier("profile.favourites")
                if FeatureLayout.asksFavorites(AppState.shared.enabledFeatures) {
                    NavigationLink {
                        EditFoodLikesView(vm: vm)
                    } label: { Label("What you like", systemImage: "hand.thumbsup") }
                    .accessibilityIdentifier("profile.likes")
                }
            }
            if FeatureLayout.asksWeek(AppState.shared.enabledFeatures) { weekSection }
        }
        .listStyle(.insetGrouped)
        .profileCanvas()
        .navigationTitle("Food & diet")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var weekSection: some View {
        Section {
            FlapSelect(title: "Week starts on", selection: $weekStartDay,
                       options: WeeklyReset.dayNames.map(\.day),
                       label: { day in WeeklyReset.dayNames.first { $0.day == day }?.name ?? "" },
                       accessibilityIdentifier: "profile.weekStart")
            .onChange(of: weekStartDay) { _, _ in WeeklyReset.startDayChanged() }
            NavigationLink { MealSplitView() } label: {
                let split = (try? JSONDecoder().decode(MealSplit.self, from: mealSplitData)).flatMap { $0.isValid ? $0 : nil } ?? .balanced
                LabeledContent("Daily calorie split") {
                    Text(MealSplit.presets.first { $0.split == split }?.name ?? "Your own")
                        .foregroundStyle(Color.labelSecondary)
                }
            }
            .accessibilityIdentifier("profile.mealSplit")
            Toggle("Ask to empty the shopping list and At home each week", isOn: $weeklyResetAsk)
                .toggleStyle(.spring)
                .accessibilityIdentifier("profile.weeklyReset")
        } header: {
            Text("Your week and meals")
        } footer: {
            Text("Weeks in Progress start on this day. When a new week starts, Nourlo asks whether to start fresh; nothing is cleared without your yes, and your food log always stays.")
        }
    }
}

// MARK: - Features

struct FeaturesPage: View {
    var body: some View {
        List { FeaturesSection() }
            .listStyle(.insetGrouped)
            .profileCanvas()
            .navigationTitle("Features")
            .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Appearance

struct AppearancePage: View {
    @AppStorage(Constants.Storage.appearanceOverride) private var appearanceOverride = ""
    @Environment(\.colorScheme) private var colorScheme

    /// Light when overridden to light, or when following an iPhone that is in light mode.
    private var lightAppearance: Binding<Bool> {
        Binding(
            get: { appearanceOverride == "light" || (appearanceOverride.isEmpty && colorScheme == .light) },
            set: { appearanceOverride = $0 ? "light" : "dark" }
        )
    }

    var body: some View {
        List {
            Section {
                ThemePickerView()
                    .padding(.vertical, Spacing.xs)
            }
            Section("Light or dark") {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    PullCordToggle(isOn: lightAppearance)
                        .frame(height: 240)
                        .frame(maxWidth: .infinity)
                        .premiumCard()
                        .accessibilityIdentifier("profile.appearanceCord")
                    Text("Pull the cord to switch between light and dark. Nourlo follows your iPhone setting until you pull it.")
                        .font(.footnote).foregroundStyle(Color.labelSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !appearanceOverride.isEmpty {
                        Button("Follow iPhone setting") { appearanceOverride = "" }
                            .font(.footnote.weight(.semibold))
                            .buttonStyle(.borderless)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                            .accessibilityIdentifier("profile.followSystemAppearance")
                    }
                }
                .padding(.vertical, Spacing.xs)
            }
        }
        .listStyle(.insetGrouped)
        .profileCanvas()
        .navigationTitle("Appearance")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - AI & account

struct AIAccountPage: View {
    @AppStorage("aiSharingConsent_v1") private var aiSharingConsent = false
    @AppStorage("ownerAISharingConsent_v1") private var ownerAISharingConsent = false

    var body: some View {
        List {
            Section {
                // The same icon column as Privacy policy below (SwitchTitle, as Data & iCloud does).
                Toggle(isOn: OwnerAITestConfiguration.current == nil ? $aiSharingConsent : $ownerAISharingConsent) {
                    SwitchTitle("Online AI for chat and recipes", systemImage: "sparkles")
                }
                .toggleStyle(.spring)
                    .accessibilityIdentifier("profile.aiConsent")
                NavigationLink {
                    LegalDocumentView(resource: "Privacy", title: "Privacy policy")
                } label: { Label("Privacy policy", systemImage: "hand.raised") }
            } header: {
                Text("AI sharing")
            } footer: {
                if OwnerAITestConfiguration.current != nil {
                    Text("In this private test build, AI requests send relevant body measurements, goals, dietary preferences, shopping items, owned food quantities, remaining daily targets and messages \(OwnerAITestConfiguration.current?.transportDescription ?? "to your Mac") to the AI running on your Mac. Keep the Mac service running. Turn sharing off to stop future requests. No personal daily allowance is provided by this testing connection." as String)
                } else {
                    Text("When enabled, online AI requests send relevant body measurements, goals, dietary preferences, shopping items, owned food quantities, remaining daily targets and messages through our backend to Groq. Turn this off to stop future AI requests. Local tracking and local suggestions remain available. Read the Privacy Policy before enabling.")
                }
            }
            AIAccountSection()
        }
        .listStyle(.insetGrouped)
        .profileCanvas()
        .navigationTitle("AI & account")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Data & iCloud

struct DataICloudPage: View {
    @Bindable var vm: ProfileViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var sync = PrivateSyncService.shared
    @State private var health = HealthService.shared
    @AppStorage(Constants.Storage.weightUnit) private var weightUnit: WeightUnit = .kg

    var body: some View {
        List {
            healthSection
            syncSection
            dangerSection
        }
        .listStyle(.insetGrouped)
        .profileCanvas()
        .navigationTitle("Data & iCloud")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Delete all Nourlo data?", isPresented: $vm.showResetAlert) {
            Button("Delete data", role: .destructive) { deleteAllData() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Deletes your online AI account, profile, food log, cart, budget and meal plans from this iPhone, and your synced shopping data from iCloud. Deleting an AI account requires a connection and valid sign-in; if that fails you can still erase this iPhone. If offline, iCloud deletion will finish when you reconnect to the same Apple Account. Apple Health syncing is turned off; data already in Apple Health stays there and can be deleted in the Health app.")
        }
        .alert("Online AI account not deleted", isPresented: Binding(get: { vm.serverDeletionFailure != nil }, set: { if !$0 { vm.serverDeletionFailure = nil } })) {
            Button("Erase This iPhone Only", role: .destructive) {
                vm.serverDeletionFailure = nil
                Task { await vm.resetOnboarding(localOnly: true) }
            }
            Button("Cancel", role: .cancel) { vm.serverDeletionFailure = nil }
        } message: { Text(vm.serverDeletionFailure ?? "") }
        .alert("Deletion could not start", isPresented: Binding(get: { vm.deletionError != nil }, set: { if !$0 { vm.deletionError = nil } })) {
            Button("OK", role: .cancel) { vm.deletionError = nil }
        } message: { Text(vm.deletionError ?? "Please try again.") }
        .task { await health.refreshReads() }
    }

    private func deleteAllData() {
        Task { await vm.resetOnboarding() }
    }

    private var healthSection: some View {
        Section {
            NavigationLink {
                HealthSettingsView(vm: vm)
            } label: {
                // The status goes under the name at accessibility text sizes ("Appl e Health" otherwise).
                (dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
                                                     : AnyLayout(HStackLayout())) {
                    Label("Apple Health", systemImage: "heart.text.square")
                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Spacing.sm) }
                    Text(health.shortStatus)
                        .font(.subheadline)
                        .foregroundStyle(Color.labelSecondary)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityValue(health.shortStatus)
            .accessibilityIdentifier("profile.appleHealth")
            if health.isEnabled, let kg = health.weightSuggestion(profileKg: vm.profile.weight) {
                NavigationLink {
                    HealthSettingsView(vm: vm)
                } label: {
                    Label(String(localized: "Health has a newer weight: \(WeightRuler.text(kg, weightUnit))", bundle: .app), systemImage: "scalemass")
                        .font(.subheadline)
                }
                .accessibilityHint("Review it before it replaces your profile weight")
            }
        } header: {
            Text("Apple Health")
        } footer: {
            Text("Optional. Saves food and tracked workouts to Apple Health and reads weight, steps and active energy. Health data stays on this iPhone and isn't sent anywhere.")
        }
    }

    /// One switch and one status (UX review N18): the switch only where sync can work, and
    /// under it whichever single line is true now, with one Try again when it isn't synced.
    private var syncSection: some View {
        Section {
            if sync.isAvailable {
                Toggle(isOn: Binding(
                    get: { sync.isEnabled },
                    set: { enabled in Task { await sync.setEnabled(enabled) } }
                )) {
                    // With an icon, so its name lines up with What's synced and Apple Health.
                    SwitchTitle("Sync with iCloud", systemImage: "icloud")
                }
                .toggleStyle(.spring)
                .disabled(sync.isSyncing)
                .accessibilityIdentifier("profile.icloudSync")
                if sync.isEnabled || sync.deletionPending { SyncStatusRow(sync: sync) }
            } else {
                // No switch that can't be turned on: this build has no iCloud.
                statusLabel(Text("iCloud sync isn't available in this version of Nourlo. Your data stays on this iPhone."),
                            systemImage: "icloud.slash")
                    .accessibilityIdentifier("profile.icloudSync")
            }
            NavigationLink { SyncDetailsPage() } label: {
                Label("What's synced", systemImage: "info.circle")
            }
            .accessibilityIdentifier("profile.syncDetails")
        } header: {
            Text("iCloud")
        } footer: {
            Text("Optional. Your shopping list, cart, budget and price corrections, in your private iCloud.")
        }
    }

    private var dangerSection: some View {
        Section {
            // Hold to delete; a tap, VoiceOver or Switch Control opens the confirmation alert instead.
            HoldToConfirmButton(
                title: "Hold to delete all data",
                holdingTitle: "Keep holding to delete",
                doneTitle: "Deleting all data",
                tint: .brandDanger,
                systemImage: "trash",
                accessibilityName: "Delete All Data",
                accessibilityActionName: "Delete all data",
                fallback: { vm.showResetAlert = true }
            ) {
                deleteAllData()
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: Spacing.xs, leading: 0, bottom: Spacing.xs, trailing: 0))
        } header: {
            Text("Delete")
        } footer: {
            Text("Deletes your online AI account, clears local data and requests deletion of your Nourlo iCloud data, then restarts setup. Data already saved to Apple Health stays there; manage it in the Health app.")
        }
    }
}

/// A status line on the iCloud section: icon and wrapping footnote text, read as one.
private func statusLabel(_ text: Text, systemImage: String, tint: Color = .labelSecondary) -> some View {
    Label {
        text
            .foregroundStyle(Color.labelSecondary)
            .fixedSize(horizontal: false, vertical: true)
    } icon: {
        Image(systemName: systemImage).foregroundStyle(tint)
    }
    .font(.subheadline)
    .accessibilityElement(children: .combine)
}

/// The one sync status under the switch: syncing, deletion waiting, couldn't sync
/// (with the one Try again), or when it last synced.
private struct SyncStatusRow: View {
    let sync: PrivateSyncService

    var body: some View {
        if sync.isSyncing {
            HStack(spacing: Spacing.sm) {
                ProgressView()
                Text("Syncing…").font(.subheadline).foregroundStyle(Color.labelSecondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("profile.syncStatus")
        } else if sync.deletionPending {
            statusLabel(Text(sync.status.localizedForApp), systemImage: "exclamationmark.icloud", tint: .brandDanger)
                .accessibilityIdentifier("profile.syncStatus")
            retry("Retry iCloud deletion")
        } else if let problem = sync.problem {
            statusLabel(Text(Self.message(problem)), systemImage: "exclamationmark.icloud", tint: .brandDanger)
                .accessibilityIdentifier("profile.syncStatus")
            retry("Try again")
        } else if let date = sync.lastSync {
            statusLabel(Text(String(localized: "Last synced \(date.formatted(date: .abbreviated, time: .shortened))", bundle: .app)),
                        systemImage: "checkmark.icloud")
                .accessibilityIdentifier("profile.syncStatus")
        } else {
            statusLabel(Text("Syncs by itself when your shopping changes."), systemImage: "icloud")
                .accessibilityIdentifier("profile.syncStatus")
        }
    }

    private func retry(_ title: LocalizedStringKey) -> some View {
        Button(title) { Task { await sync.sync() } }
            .frame(minHeight: 44)
            .accessibilityIdentifier("profile.syncNow")
    }

    /// Each says what went wrong and that nothing was lost.
    static func message(_ problem: PrivateSyncService.Problem) -> String {
        switch problem {
        case .failed: return String(localized: "Couldn't sync. Your changes are saved on this iPhone.", bundle: .app)
        case .busy: return String(localized: "Couldn't sync right now. Your changes are saved on this iPhone.", bundle: .app)
        case .signedOut: return String(localized: "Couldn't sync: this iPhone isn't signed in to iCloud. Your changes are saved on this iPhone.", bundle: .app)
        case .accountChanged: return String(localized: "Couldn't sync: this iPhone now uses a different Apple Account. Your changes are saved on this iPhone.", bundle: .app)
        case .tooLarge: return String(localized: "Couldn't sync: your shopping data is too large for iCloud. Your changes are saved on this iPhone.", bundle: .app)
        case .settingNotSaved: return String(localized: "Couldn't change the sync setting. Your data stays on this iPhone.", bundle: .app)
        }
    }
}

/// Data & iCloud › What's synced: the long explanation, one level down.
private struct SyncDetailsPage: View {
    var body: some View {
        List {
            Section {
                Text("Optional sync uses your private iCloud storage for shopping lists, cart, budget and price corrections. Body measurements, food logs, dietary preferences, your photo and nutrition plans stay on this iPhone. No Nourlo account is needed for shopping sync. Turning sync off keeps existing iCloud data; use Delete All Data to erase it. AI requests still use our backend and Groq.")
                    .font(.subheadline)
                    .foregroundStyle(Color.labelPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, Spacing.xs)
            }
        }
        .listStyle(.insetGrouped)
        .profileCanvas()
        .navigationTitle("What's synced")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Help & legal

struct HelpLegalPage: View {
    var body: some View {
        List {
            Section {
                // Closes Profile, goes Home and runs the guided tour again.
                ReplayTourRow()
            }
            Section {
                NavigationLink {
                    LegalDocumentView(resource: "Privacy", title: "Privacy policy")
                } label: { Label("Privacy policy", systemImage: "hand.raised") }
                .accessibilityIdentifier("profile.privacy")
                NavigationLink {
                    LegalDocumentView(resource: "Support", title: "Help & Support")
                } label: { Label("Help & Support", systemImage: "questionmark.circle") }
                .accessibilityIdentifier("profile.support")
                NavigationLink {
                    LegalDocumentView(resource: "Acknowledgements", title: "Acknowledgements")
                } label: { Label("Acknowledgements", systemImage: "heart.text.square") }
                .accessibilityIdentifier("profile.acknowledgements")
            }
            Section {
                Link(destination: Constants.Support.mailURL) {
                    Label("Email support", systemImage: "envelope")
                }
                .accessibilityHint(String(localized: "Opens Mail to write to \(Constants.Support.email)", bundle: .app))
                .accessibilityIdentifier("profile.emailSupport")
                MorphPopover(footnote: String(localized: "Opens Mail to \(Constants.Support.email). Nothing is sent until you tap Send there.", bundle: .app)) { message in
                    await SupportMail.send(message)
                }
                // The pill's icon sits in the list's icon column, under Email support's envelope:
                // the list's 20 pt leading inset less the pill's own 14 pt inner padding.
                .listRowInsets(EdgeInsets(top: Spacing.sm, leading: 6, bottom: Spacing.sm, trailing: Spacing.md))
            } header: {
                Text("Contact")
            } footer: {
                if !AIAccountService.shared.offersOnlineAI {
                    Text("Meal plans, groceries, workouts, recipes and food logging all work on this iPhone. Your food log and body measurements stay on it.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .profileCanvas()
        .navigationTitle("Help & legal")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Currency & prices

struct CurrencySettingsView: View {
    @State private var store = CurrencyStore.shared
    @State private var query = ""

    private var matches: [Money.Currency] { Money.search(query) }

    /// The countries that use it: the ones matching the search first, a few of them, then "and 12 more".
    static func places(for currency: Money.Currency, matching query: String) -> String? {
        let all = Money.regions[currency.code] ?? []
        guard !all.isEmpty else { return nil }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let hits = q.isEmpty ? [] : all.filter { $0.localizedCaseInsensitiveContains(q) }
        let ordered = hits + all.filter { !hits.contains($0) }
        let shown = ordered.prefix(3).joined(separator: ", ")
        return ordered.count > 3 ? String(localized: "\(shown) and \(ordered.count - 3) more", bundle: .app) : shown
    }

    var body: some View {
        let selected = Money.current
        let regional = Money.regionalDefault()
        List {
            if query.isEmpty {
                Section {
                    AboutPricesNote()
                }
                Section {
                    Button {
                        Money.setCurrent(nil)
                    } label: {
                        row(title: "Your region's currency", detail: "\(regional.name) (\(regional.code))", places: nil,
                            isSelected: Money.followsRegion)
                    }
                    .accessibilityIdentifier("profile.currency.region")
                } footer: {
                    Text("Nourlo starts with your iPhone's region. Pick another currency below to use it everywhere instead.")
                }
            }
            Section {
                ForEach(matches) { currency in
                    Button {
                        Money.setCurrent(currency.code)
                    } label: {
                        row(title: currency.name,
                            detail: "\(currency.code) · 1 EUR = \(currency.perEUR.formatted(.number.precision(.significantDigits(1...4)))) \(currency.code)",
                            places: Self.places(for: currency, matching: query),
                            isSelected: !Money.followsRegion && selected.code == currency.code)
                    }
                    .accessibilityIdentifier("profile.currency." + currency.code)
                }
                if matches.isEmpty {
                    Text(String(localized: "No currency or country matches “\(query)”.", bundle: .app))
                        .foregroundStyle(Color.labelSecondary)
                }
            } header: {
                Text(query.isEmpty ? String(localized: "All \(Money.currencies.count) currencies", bundle: .app) : String(localized: "\(matches.count) found", bundle: .app))
            } footer: {
                Link("Rates by ExchangeRate-API", destination: URL(string: "https://www.exchangerate-api.com")!)
                    .font(.footnote)
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Currency or country")
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .profileCanvas()
        .navigationTitle("Currency & prices")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: store.code)
    }

    private func row(title: String, detail: String, places: String?, isSelected: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(Color.labelPrimary)
                Text(detail).font(.caption).foregroundStyle(Color.labelSecondary)
                if let places {
                    Text(places).font(.caption).foregroundStyle(Color.labelSecondary).lineLimit(2)
                }
            }
            Spacer(minLength: Spacing.sm)
            if isSelected {
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.brandPrimary)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// "About prices": what Nourlo's prices are and how they were converted.
/// Shown in Shop and in Profile › Currency & prices.
struct AboutPricesNote: View {
    var compact = false
    /// Folded to its title until tapped (Shop), so the budget and groceries stay in view.
    var collapsible = false
    @State private var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if collapsible {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Button {
                    withAnimation(reduceMotion ? .reducedFade : .snappyValue) { expanded.toggle() }
                } label: {
                    HStack(spacing: Spacing.sm) {
                        Image(systemName: "info.circle.fill").foregroundStyle(Color.brandPrimary)
                            .accessibilityHidden(true)
                        // Side by side when both fit unbroken, else "Estimates" under the title
                        // (at large text sizes it broke into "Esti-mates").
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: Spacing.sm) { aboutTitle.fixedSize(); estimatesTag.fixedSize() }
                            VStack(alignment: .leading, spacing: 2) { aboutTitle; estimatesTag }
                        }
                        Spacer(minLength: Spacing.sm)
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.labelSecondary)
                            .rotationEffect(.degrees(expanded ? 180 : 0))
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(expanded ? "Shown" : "Hidden")
                .accessibilityIdentifier("prices.about")
                if expanded {
                    Text(Money.aboutPricesText)
                        .font(.footnote)
                        .foregroundStyle(Color.labelSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                }
            }
        } else {
            fullNote
        }
    }

    private var aboutTitle: some View {
        Text("About prices").font(.subheadline.weight(.semibold)).foregroundStyle(Color.labelPrimary)
    }

    private var estimatesTag: some View {
        Text("Estimates").font(.footnote).foregroundStyle(Color.labelSecondary)
    }

    private var fullNote: some View {
        HStack(alignment: .top, spacing: Spacing.sm) {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(Color.brandPrimary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("About prices")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.labelPrimary)
                Text(Money.aboutPricesText)
                    .font(.footnote)
                    .foregroundStyle(Color.labelSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, compact ? 0 : Spacing.xs)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("prices.about")
    }
}

// MARK: - Switch title

/// A switch's name with its icon, in the list's Label column (28 pt icon + 12), so it lines up
/// with the link rows under it. A `Label` here wrapped its text at about half the row.
private struct SwitchTitle: View {
    let title: LocalizedStringKey
    let systemImage: String
    @ScaledMetric(relativeTo: .body) private var iconColumn: CGFloat = 28

    init(_ title: LocalizedStringKey, systemImage: String) {
        self.title = title
        self.systemImage = systemImage
    }

    var body: some View {
        HStack(spacing: Spacing.md) {
            Image(systemName: systemImage)
                .foregroundStyle(Color.labelPrimary)
                .frame(width: iconColumn)
                .accessibilityHidden(true)
            Text(title)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Shared tile

struct MetricTile: View {
    let title: String
    let value: String
    let unit: String
    var icon: String = ""

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(spacing: Spacing.md))
        layout {
            Label(title, systemImage: icon).font(.body)
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Spacing.sm) }
            Text(unit.isEmpty ? value : "\(value) \(unit)")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(Color.labelSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, Spacing.xs)
        .accessibilityElement(children: .combine)
        // Translated parts: the English title was read out in every language.
        .accessibilityLabel("\(title.localizedForApp): \(value) \(unit.localizedForApp)" as String)
    }
}
