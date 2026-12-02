import SwiftUI

/// At home (formerly "My Stock"): the food in the kitchen. Cook with what I have first, then
/// what to use soon (when dates are known), then everything else with its amount, then Add food
/// (UX layout "Shop: At home"). Shown in Shop's "At home" half, and on its own from Meals,
/// Home and quick actions.
struct StockView: View {
    /// Inside Shop (under its "To buy / At home" switch): Shop keeps its own title.
    var embedded = false
    @State private var store = StockStore.shared
    @State private var logVM = HomeViewModel()
    @State private var showAdd = false
    @State private var selected: StockItem?
    @State private var errorMessage: String?
    @State private var query = ""
    /// The item just removed, offered back for a few seconds (Undo instead of a confirmation).
    @State private var lastRemoved: StockItem?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Food whose use-by date is past, today or within this many days.
    static let useSoonDays = 3

    private var filtered: [StockItem] {
        store.items.filter { query.isEmpty || $0.food.name.localizedStandardContains(query) || $0.food.name.localizedForApp.localizedStandardContains(query) }
            .sorted { StockItem.expiryOrder($0, $1) }
    }

    static func usesSoon(_ item: StockItem, now: Date = Date()) -> Bool {
        guard let expiry = item.expiryDay() else { return false }
        let calendar = Calendar.current
        let limit = calendar.date(byAdding: .day, value: useSoonDays, to: calendar.startOfDay(for: now)) ?? now
        return expiry <= limit
    }

    var body: some View {
        if embedded {
            content
        } else {
            content.navigationTitle(String(localized: "At home", bundle: .app))
        }
    }

    /// Section titles in secondary ink: the list's default grey is 3.6:1 on the canvas (needs 4.5:1).
    private func sectionHeader(_ title: String) -> some View {
        Text(title).foregroundStyle(Color.labelSecondary)
    }

    private var content: some View {
        let soon = filtered.filter { Self.usesSoon($0) }
        let rest = filtered.filter { !Self.usesSoon($0) }
        return List {
            // Always second, under the switch (UX layout "Shop: At home"); with an empty
            // kitchen the cookbook says what to add.
            Section {
                NavigationLink {
                    CookWithWhatIHaveView()
                } label: {
                    Label("Cook with what I have", systemImage: "frying.pan")
                }
                .accessibilityIdentifier("stock.cook")
            }
            // Inside Shop the search field is a row under the switch: a navigation-bar search
            // field would sit above the To buy / At home switch and push it as it opens.
            if embedded && !store.items.isEmpty {
                Section {
                    StockSearchField(query: $query)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            if store.items.isEmpty {
                // Its purpose in one sentence, and Add food under it (UX layout "Shop: At home").
                ContentUnavailableView {
                    Label("Nothing At home yet", systemImage: "house")
                } description: {
                    Text("At home is the food in your kitchen: meal plans use it first, and what you log comes out of it.")
                        .foregroundStyle(Color.labelSecondary)
                }
                .listRowBackground(Color.clear)
            } else if filtered.isEmpty && !query.isEmpty {
                ContentUnavailableView.search(text: query)
                    .listRowBackground(Color.clear)
            }
            if !soon.isEmpty {
                Section { ForEach(soon) { row($0) } } header: { sectionHeader("Use soon") }
            }
            if !rest.isEmpty {
                Section { ForEach(rest) { row($0) } } header: { sectionHeader(soon.isEmpty ? "At home" : "Everything else") }
            }
            Section {
                Button { showAdd = true } label: {
                    Label("Add food", systemImage: "plus")
                        .fontWeight(.semibold)
                }
                .accessibilityIdentifier("stock.add")
            }
        }
        .scrollContentBackground(.hidden)
        .background { GrainyGradient().ignoresSafeArea() }
        .navigationBarHidden(false)
        .modifier(StockSearchable(enabled: !embedded, query: $query))
        .sheet(isPresented: $showAdd) {
            LogFoodSheet(vm: logVM, onSelect: { food, amount in
                do { try store.add(food: food, amount: amount) }
                catch { errorMessage = error.localizedDescription }
            }, onStock: { food, amount, useBy in
                do { try store.add(food: food, amount: amount, expiresAt: useBy) }
                catch { errorMessage = error.localizedDescription }
            })
        }
        .sheet(item: $selected) { item in
            // Remove goes through the list, so it gets the same Undo as a swipe.
            StockItemSheet(item: item, store: store, onRemove: { remove(item) })
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(Radius.sheet)
        }
        // Removed food can be put back for a few seconds.
        .overlay(alignment: .bottom) {
            if let removed = lastRemoved {
                UndoToast(message: String(localized: "\(removed.food.name.localizedForApp) removed", bundle: .app)) {
                    do { try store.restore(removed) } catch { errorMessage = error.localizedDescription }
                    withAnimation(reduceMotion ? .reducedFade : .snappyValue) { lastRemoved = nil }
                }
                .padding(.bottom, Spacing.sm)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                .accessibilityIdentifier("stock.undoRemove")
            }
        }
        .animation(reduceMotion ? .reducedFade : .snappyValue, value: lastRemoved?.id)
        .task(id: lastRemoved?.id) {
            guard lastRemoved != nil else { return }
            try? await Task.sleep(for: .seconds(6))
            withAnimation(reduceMotion ? .reducedFade : .snappyValue) { lastRemoved = nil }
        }
        .alert("Couldn't update At home", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    /// One food At home: name, amount, use-by date; opens its details.
    private func row(_ item: StockItem) -> some View {
        Button { selected = item } label: {
            HStack(spacing: Spacing.sm) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(item.food.name.localizedForApp).foregroundStyle(Color.labelPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(String(localized: "\(NumberText.amount(item.amount)) \(item.food.basis.rawValue) available", bundle: .app))
                        .font(.subheadline).foregroundStyle(Color.labelSecondary)
                        .monospacedDigit()
                    if let expiry = item.expiryDay() {
                        let date = expiry.formatted(date: .abbreviated, time: .omitted)
                        // Whole sentences; an expired date is red with an icon, never colour alone.
                        if item.isExpired() {
                            Label(String(localized: "Expired · use by \(date)", bundle: .app), systemImage: "exclamationmark.circle.fill")
                                .font(.footnote).foregroundStyle(Color.brandDanger)
                        } else {
                            Text(String(localized: "Use by \(date)", bundle: .app))
                                .font(.footnote).foregroundStyle(Color.labelSecondary)
                        }
                    }
                }
                Spacer(minLength: Spacing.sm)
                // Opens the item's details: the same mark as the row above it.
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.labelTertiary)
                    .flipsForRightToLeftLayoutDirection(true)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .accessibilityHint("Log a portion, adjust the amount or remove it")
        .accessibilityIdentifier("stock.item." + item.food.id)
        .swipeActions(allowsFullSwipe: false) {
            Button("Remove", role: .destructive) { remove(item) }
                .tint(Color.brandDangerFill)
                .accessibilityLabel(String(localized: "Remove \(item.food.name.localizedForApp)", bundle: .app))
        }
        .contextMenu {
            Button("Remove from At home", systemImage: "trash", role: .destructive) { remove(item) }
        }
        .accessibilityAction(named: "Remove from At home") { remove(item) }
    }

    /// Removes at once and offers Undo (no confirmation for something that can be undone).
    private func remove(_ item: StockItem) {
        do {
            try store.remove(id: item.id)
            withAnimation(reduceMotion ? .reducedFade : .snappyValue) { lastRemoved = item }
        } catch { errorMessage = error.localizedDescription }
    }
}

private struct StockItemSheet: View {
    let item: StockItem
    let store: StockStore
    /// Removes the food and offers Undo on the list (DESIGN.md › Undo: no confirmation).
    let onRemove: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var amount = ""
    @State private var remainingAmount = ""
    @State private var slot = MealSlot.suggested()
    @State private var expiry = Date()
    @State private var hasExpiry = false
    @State private var errorMessage: String?
    private var value: Double? { Double(amount.replacingOccurrences(of: ",", with: ".")) }
    private var remainingValue: Double? { Double(remainingAmount.replacingOccurrences(of: ",", with: ".")) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Log what you ate") {
                    Text(String(localized: "\(NumberText.amount(item.amount)) \(item.food.basis.rawValue) available", bundle: .app))
                    // A label beside the number: a bare "100" didn't say what it was.
                    amountField(String(localized: "Amount in \(item.food.basis.rawValue)", bundle: .app), text: $amount, id: "stock.amount")
                    FlapSelect(title: "Meal", selection: $slot, options: MealSlot.allCases, label: \.title)
                    Button {
                        perform {
                            try store.consume(id: item.id, amount: value ?? 0, slot: slot)
                        }
                    } label: {
                        Text("Log portion eaten").fontWeight(.semibold)
                    }
                    .disabled(value == nil || (value ?? 0) <= 0 || (value ?? 0) > item.amount)
                    .accessibilityIdentifier("stock.consume")
                }
                Section("Amount and use-by date") {
                    Text("Correct the total quantity or update it after buying more.")
                        .font(.footnote).foregroundStyle(Color.labelSecondary)
                    amountField(String(localized: "Total remaining in \(item.food.basis.rawValue)", bundle: .app), text: $remainingAmount, id: "stock.remainingAmount")
                    Toggle("Use-by date", isOn: $hasExpiry)
                        .toggleStyle(.spring)
                    if hasExpiry { DatePicker("Date", selection: $expiry, displayedComponents: .date) }
                    Button("Save changes") {
                        perform { try store.update(id: item.id, amount: remainingValue ?? 0, expiresAt: hasExpiry ? expiry : nil) }
                    }.disabled(remainingValue == nil || (remainingValue ?? 0) <= 0)
                    Button("Remove from At home", role: .destructive) {
                        dismiss()
                        onRemove()
                    }
                    .accessibilityIdentifier("stock.remove")
                }
                Section("Nutrition source") {
                    Text(item.food.sourceName)
                    Text(item.food.sourceExplanation).font(.footnote).foregroundStyle(Color.labelSecondary)
                    if let url = item.food.sourceURL { Link("View source", destination: url) }
                }
                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.circle.fill").foregroundStyle(Color.brandDanger)
                    }
                }
            }
            // The food's name, as the list row that opened it shows it.
            .navigationTitle(item.food.name.localizedForApp)
            .navigationBarTitleDisplayMode(.inline)
            // The app's canvas, as in the other sheets (it was the system grey).
            .scrollContentBackground(.hidden)
            .background(Color.surfaceGrouped.ignoresSafeArea())
            // Done closes on the trailing side, as in the app's other sheets.
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.semibold) } }
            .onAppear {
                // "100", not "100.0".
                amount = Self.number(min(item.amount, item.food.defaultAmount))
                remainingAmount = Self.number(item.amount)
                hasExpiry = item.expiresAt != nil
                expiry = item.expiryDay() ?? Date()
            }
        }
    }
    private func amountField(_ label: String, text: Binding<String>, id: String) -> some View {
        LabeledContent {
            TextField(label, text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .accessibilityIdentifier(id)
        } label: {
            Text(label)
        }
    }

    private func perform(_ action: () throws -> Void) {
        do { try action(); dismiss() } catch { errorMessage = error.localizedDescription }
    }

    private static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }
}

struct FoodHistoryView: View {
    @State private var log = FoodLogStore.shared
    var body: some View {
        List {
            if log.allEntries.isEmpty {
                ContentUnavailableView("No food logged yet", systemImage: "clock", description: Text("Your recorded meals will appear here."))
                    .listRowBackground(Color.clear)
            } else {
                Section {
                    CalorieTrendCard(entries: log.allEntries)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }
            ForEach(log.allEntries.reversed()) { entry in
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(entry.name.localizedForApp).foregroundStyle(Color.labelPrimary)
                    Text("\(entry.loggedAt.formatted(date: .abbreviated, time: .shortened)) · \(entry.slot.title.localizedForApp)" as String)
                        .font(.footnote).foregroundStyle(Color.labelSecondary)
                    Text(String(localized: "\(NumberText.amount(entry.amount)) \(entry.amountUnit) · \((entry.calories).formatted()) kcal", bundle: .app))
                        .font(.subheadline).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
                .swipeActions { Button("Delete", role: .destructive) { log.remove(entry) } }
            }
        }
        .scrollContentBackground(.hidden)
        .background { GrainyGradient().ignoresSafeArea() }
        .navigationTitle("Food history")
        .navigationBarHidden(false)
        .onAppear { log.reload() }
    }
}

/// The navigation-bar search, used when At home is a page of its own.
private struct StockSearchable: ViewModifier {
    let enabled: Bool
    @Binding var query: String

    func body(content: Content) -> some View {
        if enabled {
            content.searchable(text: $query, prompt: Text("Find food At home"))
        } else {
            content
        }
    }
}

/// At home's search inside Shop: a pill field in the list, so the switch above never moves.
private struct StockSearchField: View {
    @Binding var query: String
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.labelSecondary)
                .accessibilityHidden(true)
            TextField(text: $query, prompt: Text("Find food At home").foregroundStyle(Color.labelSecondary)) {
                Text("Find food At home")
            }
            .focused($focused)
            .submitLabel(.search)
            .autocorrectionDisabled()
            .foregroundStyle(Color.labelPrimary)
            .accessibilityIdentifier("stock.search")
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.labelSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, Spacing.md)
        .frame(minHeight: 44)
        .background(Color.surfaceSecondary, in: Capsule())
        .contentShape(Capsule())
        .onTapGesture { focused = true }
    }
}
