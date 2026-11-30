import CookFlowCore
import Shopping
import SwiftData
import SwiftUI

/// The shopping list on the Plan screen: what's left to buy, by aisle.
/// Figma: Screen/MealPlan "Grocery list"; rows are the Checklist Row component.
struct GroceryListCard: View {
    let list: ShoppingList
    let onTick: (GroceryItem) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(list.toBuyByAisle.enumerated()), id: \.element.aisle) { index, group in
                if index > 0 { Divider().overlay(DesignTokens.Color.borderDefault) }
                AisleHeader(title: group.aisle.title)
                ForEach(group.items, id: \.self) { item in
                    ChecklistRow(emoji: list.emoji(for: item), name: item.name, amount: amountText(item), checked: false) {
                        onTick(item)
                    }
                }
            }
        }
        .padding(.vertical, DesignTokens.Spacing.xs)
        .sticker(cornerRadius: DesignTokens.Radius.md, fill: DesignTokens.Color.bgSurface)
    }

    private func amountText(_ item: GroceryItem) -> String {
        AmountFormatter.format(quantity: item.quantity, unit: item.unit, scale: 1)
    }
}

struct AisleHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .tokenFont(.caption)
            .foregroundStyle(DesignTokens.Color.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, DesignTokens.Spacing.lg)
            .padding(.top, DesignTokens.Spacing.sm)
            .padding(.bottom, DesignTokens.Spacing.xs)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Tick circle, emoji sticker, name and amount. Figma: component Checklist Row.
struct ChecklistRow<Trailing: View>: View {
    let emoji: String
    let name: String
    let amount: String
    let checked: Bool
    let onToggle: () -> Void
    @ViewBuilder var trailing: Trailing

    init(emoji: String, name: String, amount: String, checked: Bool, onToggle: @escaping () -> Void, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.emoji = emoji
        self.name = name
        self.amount = amount
        self.checked = checked
        self.onToggle = onToggle
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.md) {
            Button(action: onToggle) {
                HStack(spacing: DesignTokens.Spacing.md) {
                    TickCircle(checked: checked)
                    Text(emoji)
                        .font(.system(size: 17))
                        .frame(width: 32, height: 32)
                        .sticker(Circle(), fill: DesignTokens.Color.bgSurfaceSecondary, outlineWidth: 1.5, shadowOffset: 0)
                    Text(name)
                        .tokenFont(.body)
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: DesignTokens.Spacing.sm)
                    if !amount.isEmpty {
                        Text(amount)
                            .tokenFont(.subheadline)
                            .foregroundStyle(DesignTokens.Color.textSecondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(amount.isEmpty ? name : "\(name), \(amount)")
            .accessibilityValue(checked ? "At home" : "To buy")
            .accessibilityHint(checked ? "Puts it back on the shopping list" : "Marks it as already at home")
            trailing
        }
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.vertical, DesignTokens.Spacing.sm)
    }
}

struct TickCircle: View {
    let checked: Bool

    var body: some View {
        ZStack {
            if checked {
                Circle().fill(DesignTokens.Color.statusSuccess)
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(DesignTokens.Color.textOnAccent)
            } else {
                Circle().strokeBorder(DesignTokens.Color.textTertiary, lineWidth: 1.5)
            }
        }
        .frame(width: 22, height: 22)
    }
}

/// "4 items already at home ›". Figma: Screen/MealPlan "Already have".
struct AlreadyHaveRow: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: DesignTokens.Spacing.md) {
                TickCircle(checked: true)
                Text(count == 1 ? "1 item already at home" : "\(count) items already at home")
                    .tokenFont(.subheadline)
                    .foregroundStyle(DesignTokens.Color.textSecondary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DesignTokens.Color.textTertiary)
            }
            .padding(.horizontal, DesignTokens.Spacing.lg)
            .padding(.vertical, DesignTokens.Spacing.md)
            .background(DesignTokens.Color.bgSurfaceSecondary, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.md, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows what's at home and your staples")
    }
}

/// What's at home for tonight: staples first, then this shop's ticks.
/// Figma: Sheet/Pantry, Sheet/Pantry (empty).
struct PantrySheet: View {
    let session: CookSession?
    @Query private var pantry: [PantryItem]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let list = ShoppingList(session: session, pantry: pantry, now: Date())
        let staples = list.atHome.filter(list.isStaple)
        let others = list.atHome.filter { !list.isStaple($0) }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                    Text("Ticked items stay off the shopping list. Star what you always keep and it's ticked every time.")
                        .tokenFont(.subheadline)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                    if list.atHome.isEmpty {
                        VStack(spacing: DesignTokens.Spacing.md) {
                            Text("🧺").font(.system(size: 44)).accessibilityHidden(true)
                            Text("Nothing ticked yet. Tick items on the shopping list that you already have.")
                                .tokenFont(.subheadline)
                                .foregroundStyle(DesignTokens.Color.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, DesignTokens.Spacing.xxl)
                    } else {
                        VStack(spacing: 0) {
                            section("ALWAYS HAVE", staples, list: list)
                            if !staples.isEmpty && !others.isEmpty { Divider().overlay(DesignTokens.Color.borderDefault) }
                            section("THIS SHOP", others, list: list)
                        }
                        .padding(.vertical, DesignTokens.Spacing.xs)
                        .sticker(cornerRadius: DesignTokens.Radius.md, fill: DesignTokens.Color.bgSurface)
                        Text("Untick something to put it back on the shopping list.")
                            .tokenFont(.subheadline)
                            .foregroundStyle(DesignTokens.Color.textSecondary)
                    }
                }
                .padding(DesignTokens.Spacing.lg)
                .animation(.default, value: list.atHome)
            }
            .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
            .navigationTitle("At home")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.bold) }
            }
            .tint(DesignTokens.Color.accentPrimary)
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ items: [GroceryItem], list: ShoppingList) -> some View {
        if !items.isEmpty {
            AisleHeader(title: title)
            ForEach(items, id: \.self) { item in
                let staple = list.isStaple(item)
                ChecklistRow(emoji: list.emoji(for: item), name: item.name, amount: "", checked: true) {
                    try? ShoppingList.setAtHome(item.name, false, pantry: pantry, context: context)
                } trailing: {
                    Button {
                        try? ShoppingList.setAlwaysHave(item.name, !staple, pantry: pantry, context: context)
                    } label: {
                        Image(systemName: staple ? "star.fill" : "star")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(staple ? DesignTokens.Color.statusWarning : DesignTokens.Color.textTertiary)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(staple ? "Always have \(item.name)" : "Not a staple")
                    .accessibilityValue(staple ? "On" : "Off")
                    .accessibilityHint(staple ? "Stops ticking it every time" : "Ticks it on every shopping list")
                }
            }
        }
    }
}

/// "Send to Reminders" (one button per provider) with the result above it.
/// Figma: Screen/MealPlan "Actions".
struct SendListBar: View {
    let items: [GroceryItem]
    let providers: [any GroceryProvider]
    let sender: GrocerySendViewModel

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.sm) {
            switch sender.outcome {
            case .sent(let message):
                Label(message, systemImage: "checkmark.circle.fill")
                    .labelStyle(CompactLabelStyle())
                    .tokenFont(.footnote)
                    .foregroundStyle(DesignTokens.Color.statusSuccess)
                    .frame(maxWidth: .infinity, alignment: .leading)
            case .denied(let message):
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                    InlineError(message: message)
                    ShareLink("Share the list instead", item: GrocerySendViewModel.shareText(items))
                        .tokenFont(.footnote)
                        .tint(DesignTokens.Color.accentPrimary)
                }
            case .failed(let message):
                InlineError(message: message)
            case nil:
                EmptyView()
            }
            ForEach(providers, id: \.id) { provider in
                Button {
                    Task { await sender.send(items, to: provider) }
                } label: {
                    HStack(spacing: DesignTokens.Spacing.sm) {
                        if sender.sendingID == provider.id { ProgressView().tint(DesignTokens.Color.textOnAccent) }
                        Text(GrocerySendViewModel.buttonTitle(for: provider))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(StickerButtonStyle())
                .disabled(sender.isSending)
            }
        }
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.top, DesignTokens.Spacing.sm)
        .padding(.bottom, DesignTokens.Spacing.sm)
        .background(DesignTokens.Color.bgPrimary)
    }
}
