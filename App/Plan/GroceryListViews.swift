import CookFlowCore
import Shopping
import SwiftData
import SwiftUI

/// The shopping list on the Plan screen, for all dishes by aisle or dish by dish.
/// Ticked means "buy". Figma: Screen/MealPlan (tick to buy), Screen/MealPlan (by dish).
struct GroceryListCard: View {
    enum Grouping { case total, byDish }

    let list: ShoppingList
    let grouping: Grouping
    /// False while the meal is cooking.
    var canSwap = true
    let onToggle: (GroceryItem) -> Void
    /// Replace an item, in one dish or (nil) in all of them; or undo that.
    var onSwap: (GroceryItem, UUID?) -> Void = { _, _ in }
    var onUndo: (GroceryItem) -> Void = { _ in }

    var body: some View {
        VStack(spacing: 0) {
            switch grouping {
            case .total:
                let groups = list.byAisle
                ForEach(Array(groups.enumerated()), id: \.element.aisle) { index, group in
                    if index > 0 { divider }
                    AisleHeader(title: group.aisle.title)
                    ForEach(group.items, id: \.self) { row($0) }
                }
                if !list.stapleItems.isEmpty {
                    if !groups.isEmpty { divider }
                    AisleHeader(title: String(localized: "ALWAYS HAVE"))
                    ForEach(list.stapleItems, id: \.self) { row($0) }
                }
            case .byDish:
                ForEach(Array(list.dishes.enumerated()), id: \.element.id) { index, dish in
                    if index > 0 { divider }
                    DishHeader(emoji: dish.emoji, title: dish.title)
                    ForEach(dish.items, id: \.self) { item in
                        row(item, note: note(for: item, in: dish), dish: dish.id)
                    }
                }
            }
        }
        .padding(.vertical, DesignTokens.Spacing.xs)
        .sticker(cornerRadius: DesignTokens.Radius.md, fill: DesignTokens.Color.bgSurface)
    }

    private var divider: some View { Divider().overlay(DesignTokens.Color.borderDefault) }

    private func row(_ item: GroceryItem, note: String? = nil, dish: UUID? = nil) -> some View {
        let replaced = list.replaced(by: item)
        let instead = replaced.isEmpty ? nil : String(localized: "Instead of \(replaced.formatted(.list(type: .and).locale(AppLanguage.current.locale)))")
        return HStack(spacing: 0) {
            ChecklistRow(emoji: list.emoji(for: item), name: item.name, note: instead ?? note,
                         amount: AmountFormatter.format(quantity: item.quantity, unit: item.unit, scale: 1),
                         checked: list.isTicked(item)) { onToggle(item) }
            if canSwap {
                Button { replaced.isEmpty ? onSwap(item, dish) : onUndo(item) } label: {
                    Image(systemName: replaced.isEmpty ? "arrow.triangle.2.circlepath" : "arrow.uturn.backward")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(DesignTokens.Color.accentPrimary)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(replaced.isEmpty ? "Swap \(item.name)" : "Undo the swap to \(item.name)")
            }
        }
    }

    /// "Always have" or "Also in Garlic bok choy".
    private func note(for item: GroceryItem, in dish: ShoppingList.Dish) -> String? {
        if list.isStaple(item) { return String(localized: "Always have") }
        let others = list.otherDishes(needing: item, besides: dish)
        return others.isEmpty ? nil : String(localized: "Also in \(others.formatted(.list(type: .and).locale(AppLanguage.current.locale)))")
    }
}

/// "Tick what you need to buy" with Select all or Clear.
struct TickToBuyHeader: View {
    let hasTicks: Bool
    let onSelectAll: () -> Void
    let onClear: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Tick what you need to buy")
                .tokenFont(.headline)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: DesignTokens.Spacing.sm)
            Button(hasTicks ? "Clear" : "Select all", action: hasTicks ? onClear : onSelectAll)
                .tokenFont(.headline)
                .foregroundStyle(DesignTokens.Color.accentPrimary)
                .frame(minHeight: 44)
        }
    }
}

private struct DishHeader: View {
    let emoji: String
    let title: String

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            Text(emoji).accessibilityHidden(true)
            Text(title).foregroundStyle(DesignTokens.Color.textPrimary)
        }
        .tokenFont(.headline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.top, DesignTokens.Spacing.md)
        .padding(.bottom, DesignTokens.Spacing.xs)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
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
struct ChecklistRow: View {
    let emoji: String
    let name: String
    var note: String?
    let amount: String
    let checked: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: DesignTokens.Spacing.md) {
                TickCircle(checked: checked)
                IngredientSticker(emoji: emoji)
                VStack(alignment: .leading, spacing: 0) {
                    Text(name)
                        .tokenFont(.body)
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                    if let note {
                        Text(note)
                            .tokenFont(.caption)
                            .foregroundStyle(DesignTokens.Color.textSecondary)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: DesignTokens.Spacing.sm)
                if !amount.isEmpty {
                    Text(amount)
                        .tokenFont(.subheadline)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                }
            }
            .padding(.horizontal, DesignTokens.Spacing.lg)
            .padding(.vertical, DesignTokens.Spacing.sm)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel([name, amount, note ?? ""].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityValue(checked ? "To buy" : "Not buying")
        .accessibilityHint(checked ? "Takes it off the list to send" : "Adds it to the list to send")
        .accessibilityAction { onToggle() }
    }
}

struct IngredientSticker: View {
    let emoji: String

    var body: some View {
        Text(emoji)
            .font(.system(size: 17))
            .frame(width: 32, height: 32)
            .sticker(Circle(), fill: DesignTokens.Color.bgSurfaceSecondary, outlineWidth: 1.5, shadowOffset: 0)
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

/// "4 things you always have ›". Figma: Screen/MealPlan "Already have".
struct AlwaysHaveRow: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: DesignTokens.Spacing.md) {
                Image(systemName: "star.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(DesignTokens.Color.statusWarning)
                Text(title)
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
        .accessibilityHint("Choose the ingredients you always keep at home")
    }

    private var title: String {
        switch count {
        case 0: String(localized: "Choose what you always have")
        case 1: String(localized: "1 thing you always have")
        default: String(localized: "\(count) things you always have")
        }
    }
}

/// Star the ingredients that are always at home, so Select all leaves them out.
/// Figma: Sheet/Pantry.
struct PantrySheet: View {
    let session: CookSession?
    @Query private var pantry: [PantryItem]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let list = ShoppingList(session: session, pantry: pantry)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                    Text("Star what you always keep, like soy sauce. Select all leaves it out, and you can still tick it when it runs out.")
                        .tokenFont(.subheadline)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                    VStack(spacing: 0) {
                        ForEach(list.items, id: \.self) { item in row(item, staple: list.isStaple(item), emoji: list.emoji(for: item)) }
                    }
                    .padding(.vertical, DesignTokens.Spacing.xs)
                    .sticker(cornerRadius: DesignTokens.Radius.md, fill: DesignTokens.Color.bgSurface)
                }
                .padding(DesignTokens.Spacing.lg)
            }
            .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
            .navigationTitle("Always have")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.bold) }
            }
            .tint(DesignTokens.Color.accentPrimary)
        }
    }

    private func row(_ item: GroceryItem, staple: Bool, emoji: String) -> some View {
        Button {
            try? ShoppingList.setAlwaysHave(item.name, !staple, session: session, pantry: pantry, context: context)
        } label: {
            HStack(spacing: DesignTokens.Spacing.md) {
                IngredientSticker(emoji: emoji)
                Text(item.name).tokenFont(.body).foregroundStyle(DesignTokens.Color.textPrimary)
                Spacer()
                Image(systemName: staple ? "star.fill" : "star")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(staple ? DesignTokens.Color.statusWarning : DesignTokens.Color.textTertiary)
            }
            .padding(.horizontal, DesignTokens.Spacing.lg)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(item.name)
        .accessibilityValue(staple ? "Always have" : "Not starred")
    }
}

/// "Send to Reminders" (one button per provider) with the result above it.
/// Figma: Screen/MealPlan "Actions".
struct SendListBar: View {
    let items: [GroceryItem]
    let providers: [any GroceryProvider]
    let sender: GrocerySendViewModel
    /// Opens the Cook tab, where the plan is ready to start.
    let onNext: () -> Void
    var isCooking = false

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
            if hasListToSend {
                ForEach(providers, id: \.id) { provider in
                    Button {
                        Task { await sender.send(items, to: provider) }
                    } label: {
                        HStack(spacing: DesignTokens.Spacing.sm) {
                            if sender.sendingID == provider.id { ProgressView().tint(DesignTokens.Color.textOnAccent) }
                            Text(GrocerySendViewModel.buttonTitle(for: provider, count: items.count))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(StickerButtonStyle())
                    .disabled(sender.isSending)
                }
            }
            // Nothing to buy, or it's sent: cooking is next.
            Button(action: onNext) { Text(isCooking ? "Back to cooking" : "Start cooking").frame(maxWidth: .infinity) }
                .buttonStyle(StickerButtonStyle(kind: hasListToSend ? .secondary : .primary))
        }
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.top, DesignTokens.Spacing.sm)
        .padding(.bottom, DesignTokens.Spacing.sm)
        .background(DesignTokens.Color.bgPrimary)
    }

    private var hasListToSend: Bool {
        if case .sent = sender.outcome { false } else { !items.isEmpty }
    }
}
