import CookFlowCore
import RecipeAI
import SwiftUI

/// The ingredient to replace.
struct SwapRequest: Identifiable {
    let id: Int
    let ingredient: IngredientDraft
    let dish: String
    /// Servings being cooked over the recipe's own.
    let scale: Double
}

/// "No tamarind paste?": what to use instead, and how it changes the dish.
/// Figma: Sheet/Swap.
struct SwapSheet: View {
    let request: SwapRequest
    let onUse: (IngredientSwap, _ always: Bool) -> Void
    @State private var options: [IngredientSwap]
    @State private var picked: Int?
    @State private var typed = ""
    @State private var always = false
    @State private var isAsking = false
    @State private var askFailed = false
    @Environment(\.recipeGenerator) private var generator
    @Environment(\.dismiss) private var dismiss

    init(request: SwapRequest, table: SwapTable = .shared, onUse: @escaping (IngredientSwap, _ always: Bool) -> Void) {
        self.request = request
        self.onUse = onUse
        let one = request.ingredient
        let options = one.swaps + table.swaps(for: one.name, quantity: one.quantity, unit: one.unit)
        _options = State(initialValue: options)
        _picked = State(initialValue: options.isEmpty ? nil : 0)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                    Text("No \(request.ingredient.name)?")
                        .tokenFont(.title2)
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text(subtitle).tokenFont(.subheadline).foregroundStyle(DesignTokens.Color.textSecondary)
                }
                ForEach(Array(options.enumerated()), id: \.offset) { index, swap in option(swap, at: index) }
                if !options.contains(where: \.isAI), generator.isAvailable { askButton }
                if askFailed { InlineError(message: String(localized: "No good idea for this one. Type something you have, or leave it out.")) }
                TextField("Something else I have", text: $typed)
                    .tokenFont(.body)
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .padding(.horizontal, DesignTokens.Spacing.md)
                    .frame(minHeight: 44)
                    .background(DesignTokens.Color.bgSurfaceSecondary, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.md, style: .continuous))
                    .onChange(of: typed) { picked = typed.isEmpty && !options.isEmpty ? 0 : nil }
                Toggle(isOn: $always) { Text("Always for this recipe").tokenFont(.body).foregroundStyle(DesignTokens.Color.textPrimary) }
                    .tint(DesignTokens.Color.accentHighlight)
                Button { if let chosen { use(chosen) } } label: { Text("Use this").frame(maxWidth: .infinity) }
                    .buttonStyle(StickerButtonStyle())
                    .disabled(chosen == nil)
                    .opacity(chosen == nil ? 0.45 : 1)
                Button("Leave it out") { use(IngredientSwap(parts: [])) }
                    .tokenFont(.headline)
                    .foregroundStyle(DesignTokens.Color.accentPrimary)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .padding(DesignTokens.Spacing.lg)
            .padding(.top, DesignTokens.Spacing.md)
        }
        .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var amount: String { AmountFormatter.format(quantity: request.ingredient.quantity, unit: request.ingredient.unit, scale: request.scale) }

    private var subtitle: String {
        if options.isEmpty { return String(localized: "Type what you have, or leave it out.") }
        return amount.isEmpty ? String(localized: "Use one of these instead.") : String(localized: "Use one of these instead of \(amount).")
    }

    private var chosen: IngredientSwap? {
        if let picked, options.indices.contains(picked) { return options[picked] }
        return IngredientSwap(typed: typed, quantity: request.ingredient.quantity, unit: request.ingredient.unit)
    }

    private func use(_ swap: IngredientSwap) {
        onUse(swap, always)
        dismiss()
    }

    private func option(_ swap: IngredientSwap, at index: Int) -> some View {
        let on = picked == index
        let allergens = SwapTable.shared.newAllergens(in: swap, insteadOf: request.ingredient.name).map(RecipeEditorViewModel.allergenName)
        return Button {
            picked = index
            typed = ""
        } label: {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                Text(swap.text(scale: request.scale)).tokenFont(.headline).foregroundStyle(DesignTokens.Color.textPrimary)
                if !swap.effect.isEmpty { Text(swap.effect).tokenFont(.footnote).foregroundStyle(DesignTokens.Color.textSecondary) }
                if !allergens.isEmpty {
                    Text("Adds \(allergens.formatted(.list(type: .and).locale(AppLanguage.current.locale)))").tokenFont(.footnote).foregroundStyle(DesignTokens.Color.accentPrimary)
                }
                if swap.isAI {
                    Text("Suggested by AI, not checked. Look out for allergies.").tokenFont(.footnote).foregroundStyle(DesignTokens.Color.accentPrimary)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DesignTokens.Spacing.lg)
            .sticker(cornerRadius: DesignTokens.Radius.lg, fill: on ? DesignTokens.Color.accentHighlightSoft : DesignTokens.Color.bgSurface)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var askButton: some View {
        Button {
            isAsking = true
            askFailed = false
            Task {
                if let idea = try? await generator.swap(for: request.ingredient, in: request.dish) {
                    options.append(idea)
                    picked = options.count - 1
                    typed = ""
                } else { askFailed = true }
                isAsking = false
            }
        } label: {
            HStack(spacing: DesignTokens.Spacing.sm) {
                if isAsking { ProgressView() } else { Image(systemName: "sparkles").accessibilityHidden(true) }
                Text("Ask AI for an idea")
            }
            .tokenFont(.headline)
            .foregroundStyle(DesignTokens.Color.accentHighlight)
            .frame(minHeight: 44)
        }
        .disabled(isAsking)
    }
}

/// Ingredient rows with "Swap", or "Undo" once something else is used.
/// Figma: Ingredients on Screen/RecipeCheck.
struct SwappableIngredients: View {
    struct Row: Identifiable {
        let id: Int
        let emoji: String
        let name: String
        let amount: String
        var isOptional = false
        var swap: IngredientSwap?
        var scale = 1.0
    }

    let rows: [Row]
    let onSwap: (Int) -> Void
    let onUndo: (Int) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in
                HStack(spacing: DesignTokens.Spacing.md) {
                    IngredientSticker(emoji: emoji(row)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title(row)).tokenFont(.headline).foregroundStyle(DesignTokens.Color.textPrimary)
                        if !detail(row).isEmpty { Text(detail(row)).tokenFont(.footnote).foregroundStyle(DesignTokens.Color.textSecondary) }
                    }
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: DesignTokens.Spacing.sm)
                    Button(row.swap == nil ? "Swap" : "Undo") { row.swap == nil ? onSwap(row.id) : onUndo(row.id) }
                        .tokenFont(.subheadline)
                        .foregroundStyle(DesignTokens.Color.accentPrimary)
                        .frame(minWidth: 44, minHeight: 44)
                        .buttonStyle(.borderless)
                        .accessibilityLabel(row.swap == nil ? "Swap \(row.name)" : "Go back to \(row.name)")
                }
                .padding(.horizontal, DesignTokens.Spacing.lg)
                .padding(.vertical, DesignTokens.Spacing.xs)
                if row.id != rows.last?.id { Rectangle().fill(DesignTokens.Color.borderDefault).frame(height: 1) }
            }
        }
        .sticker(cornerRadius: DesignTokens.Radius.md, fill: DesignTokens.Color.bgSurface)
    }

    private func emoji(_ row: Row) -> String {
        if let name = row.swap?.parts.first?.name { return IngredientVocabulary.shared.find(name)?.entry.emoji ?? "🥄" }
        return row.emoji.isEmpty ? "🥄" : row.emoji
    }

    private func title(_ row: Row) -> String {
        guard let swap = row.swap else { return row.name }
        return swap.isLeaveOut ? String(localized: "No \(row.name)") : swap.text(scale: row.scale)
    }

    private func detail(_ row: Row) -> String {
        if let swap = row.swap {
            return swap.isLeaveOut ? String(localized: "Left out") : String(localized: "Instead of \([row.amount, row.name].filter { !$0.isEmpty }.joined(separator: " "))")
        }
        guard row.isOptional else { return row.amount }
        return row.amount.isEmpty ? String(localized: "optional") : String(localized: "\(row.amount) · optional")
    }
}
