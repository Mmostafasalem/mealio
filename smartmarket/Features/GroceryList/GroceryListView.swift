import SwiftUI

struct GroceryListView: View {

    @Environment(\.dismiss) private var dismiss
    @State private var vm = GroceryListViewModel()
    @State private var actionsMenu = DynamicMenuModel()
    @State private var confirmClearBought = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            Group {
                if vm.items.isEmpty {
                    EmptyStateView(icon: "cart",
                                   title: "Your checklist is empty",
                                   message: "Add items from the Shop tab, then tick them off here as you shop.",
                                   actionTitle: "Browse groceries") {
                        // Closes the checklist and switches to the Shop tab.
                        dismiss()
                        NotificationCenter.default.post(name: .openShop, object: nil)
                    }
                } else {
                    listContent
                }
            }
            .background(Color.surfaceGrouped.ignoresSafeArea())
            .navigationTitle("Checklist")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("groceries.done")
                }
                if !vm.items.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        DynamicMenuToggle(model: actionsMenu, items: listActions, label: "List actions")
                            .accessibilityIdentifier("groceries.actions")
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                if !vm.items.isEmpty {
                    DynamicMenuPanel(model: actionsMenu, items: listActions)
                }
            }
            .onChange(of: vm.items.isEmpty) { _, empty in
                if empty && actionsMenu.isOpen { actionsMenu.set(false, count: listActions.count) }
            }

        }
        .safeAreaInset(edge: .bottom) {
            if let message = vm.undoMessage {
                UndoToast(message: message) { vm.undoDelete() }
                    .padding(.vertical, Spacing.sm)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? .none : .snappyValue, value: vm.undoMessage)
        .onAppear { vm.loadItems() }
        .confirmationDialog(clearBoughtTitle, isPresented: $confirmClearBought, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { vm.clearBought() }
                .accessibilityIdentifier("groceries.clearBought.confirm")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(clearBoughtMessage)
        }
    }

    // Whole sentences for one and for many, so every language can translate them
    // (DESIGN.md › Do: no English plural endings added in code).
    private var clearBoughtTitle: String {
        let count = vm.boughtItems.count, cartCount = vm.boughtCartCount
        if cartCount == count {
            return count == 1
                ? String(localized: "Remove 1 bought item from your cart?", bundle: .app)
                : String(localized: "Remove \(count) bought items from your cart?", bundle: .app)
        }
        return count == 1
            ? String(localized: "Remove 1 bought item?", bundle: .app)
            : String(localized: "Remove \(count) bought items?", bundle: .app)
    }

    private var clearBoughtMessage: String {
        let cartCount = vm.boughtCartCount
        guard cartCount > 0 else { return "They're removed from your checklist." }
        return cartCount == 1
            ? String(localized: "1 item also leaves your cart, so it no longer counts toward your weekly budget.", bundle: .app)
            : String(localized: "\(cartCount) items also leave your cart, so they no longer count toward your weekly budget.", bundle: .app)
    }

    /// Share and Clear bought, in the toolbar's springy menu.
    private var listActions: [DynamicMenuItem] {
        [
            DynamicMenuItem("Share list", systemImage: "square.and.arrow.up",
                            id: "groceries.share", share: vm.shareText()),
            DynamicMenuItem("Clear bought", systemImage: "checkmark.circle",
                            id: "groceries.clearBought",
                            isDisabled: !vm.items.contains { $0.isBought }) { confirmClearBought = true },
        ]
    }

    // A typed View closure keeps ForEach's result builder unambiguous on
    // older supported Swift compilers.
    private func groceryRow(_ item: GroceryItem) -> some View {
        GroceryRow(item: item) { vm.toggleBought(item) }
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) { vm.deleteItem(item) } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
    }

    private var listContent: some View {
        VStack(spacing: 0) {
            List {
                Section {
                    GrocerySummaryRow(
                        bought: vm.items.filter(\.isBought).count,
                        total: vm.items.count,
                        copyText: copyText
                    )
                }
                Section {
                    ForEach(vm.items, content: groceryRow)
                }
            }
            .listStyle(.insetGrouped)

            FooterBar(total: vm.totalEstimatedCost, count: vm.items.count, hasUnknownPrices: vm.items.contains { $0.priceKnown == false })
        }

    }

    /// Unbought items as plain lines for the pasteboard: "• Milk × 2".
    private var copyText: String {
        vm.items
            .filter { !$0.isBought }
            .map { item in
                let q = item.quantity.trimmingCharacters(in: .whitespaces)
                // Cart rows store a bare count ("2"); show it as "× 2".
                let amount = q.isEmpty ? "" : (Int(q) != nil ? " × \(q)" : " \(q)")
                return "• \(item.foodName)\(amount)"
            }
            .joined(separator: "\n")
    }
}

// MARK: - Row

private struct GroceryRow: View {
    let item: GroceryItem
    let onToggle: () -> Void

    private var priceText: String {
        item.priceKnown == false ? "Price unknown" : Money.format(eur: item.estimatedPrice)
    }

    var body: some View {
        AnimatedCheckRow(
            title: item.foodName,
            isOn: item.isBought,
            action: onToggle,
            stateLabels: ("Bought", "Not bought"),
            accessibilityDetail: [item.quantity, priceText].filter { !$0.isEmpty }.joined(separator: ", ")
        ) {
            Text(item.quantity)
                .font(.caption).foregroundStyle(Color.labelSecondary)
        } trailing: {
            // Secondary ink in both states (tertiary is too faint for text under 18 pt);
            // a bought price is struck through like its name.
            Text(priceText)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(Color.labelSecondary)
                .strikethrough(item.isBought && item.priceKnown != false, color: Color.labelSecondary)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - List summary

/// "N of M bought" rolling count and the Copy list button, above the list.
private struct GrocerySummaryRow: View {
    let bought: Int
    let total: Int
    let copyText: String

    var body: some View {
        HStack(spacing: Spacing.md) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                RollingNumber(value: bought)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.labelPrimary)
                Text(String(localized: "of \(total) bought", bundle: .app))
                    .foregroundStyle(Color.labelSecondary)
            }
            .font(.subheadline)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "\(bought) of \(total) bought", bundle: .app))
            .accessibilityIdentifier("groceries.boughtCount")
            Spacer(minLength: Spacing.sm)
            CopyButton(title: "Copy list", doneTitle: "Copied", announcement: "Checklist copied") { copyText }
                .disabled(copyText.isEmpty)
                .accessibilityHint(copyText.isEmpty ? "Everything is bought" : "Copies the items still to buy")
                .accessibilityIdentifier("groceries.copy")
        }
    }
}

// MARK: - Footer

private struct FooterBar: View {
    let total: Double
    let count: Int
    let hasUnknownPrices: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(hasUnknownPrices ? "Known estimates only" : "Estimated total")
                    .font(.footnote).foregroundStyle(Color.labelSecondary)
                Text(Money.format(eur: total))
                    .font(.statValue)
                    .foregroundStyle(Color.labelPrimary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .contentTransition(.numericText())
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: Spacing.sm)
            VStack(alignment: .trailing, spacing: 2) {
                Text("Items")
                    .font(.footnote).foregroundStyle(Color.labelSecondary)
                Text("\(count)" as String)
                    .font(.statValue)
                    .foregroundStyle(Color.labelPrimary)
                    .contentTransition(.numericText())
            }
            .accessibilityElement(children: .combine)
        }
        .padding(.horizontal, Spacing.xl)
        .padding(.vertical, Spacing.md)
        // A solid surface, not a blur behind text (DESIGN.md › Elevation & Depth).
        .background(Color.surface.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Color.hairline).frame(height: 0.5) }
        .animation(reduceMotion ? nil : .snappyValue, value: total)
    }
}

#Preview {
    GroceryListView()
}
