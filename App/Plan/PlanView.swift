import CookFlowCore
import Shopping
import SwiftData
import SwiftUI

/// The Plan tab: tonight's dishes and their merged shopping list.
/// Figma: Screen/MealPlan (tick to buy), Screen/MealPlan (by dish).
struct PlanView: View {
    /// Opens the Cook tab.
    var onNext: () -> Void = {}
    @Query private var sessions: [CookSession]
    @Query(sort: \Recipe.title) private var recipes: [Recipe]
    @Query private var pantry: [PantryItem]
    @Environment(\.modelContext) private var context
    @State private var model = PlanViewModel()
    @State private var isPicking = false
    @State private var swapping: SwapItem?
    @State private var isShowingPantry = false
    @State private var grouping = GroceryListCard.Grouping.total
    @State private var sender = GrocerySendViewModel()
    @Environment(\.groceryProviders) private var providers
    @Environment(\.openURL) private var openURL

    var body: some View {
        let session = PlanViewModel.tonight(in: sessions)
        let dishes = PlanViewModel.dishes(of: session)
        let list = ShoppingList(session: session, pantry: pantry)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                    HStack {
                        Text("Plan")
                            .tokenFont(.largeTitle)
                            .foregroundStyle(DesignTokens.Color.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        if !list.toBuy.isEmpty {
                            ShareLink(item: GrocerySendViewModel.shareText(list.toBuy)) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundStyle(DesignTokens.Color.textPrimary)
                                    .frame(width: 44, height: 44)
                            }
                            .accessibilityLabel("Share shopping list")
                        }
                    }
                    if let session, !dishes.isEmpty {
                        Text("Tonight · \(dishes.count == 1 ? String(localized: "1 dish") : String(localized: "\(dishes.count) dishes"))")
                            .tokenFont(.title3)
                            .foregroundStyle(DesignTokens.Color.textPrimary)
                        DishPills(dishes: dishes, session: session, model: model, isEditable: session.status == .planned) { openPicker(session) }
                        if !list.items.isEmpty {
                            SegmentedPill(options: [(.total, String(localized: "Total")), (.byDish, String(localized: "By dish"))], selection: $grouping)
                            TickToBuyHeader(hasTicks: !list.toBuy.isEmpty) {
                                try? list.selectAll(session: session, context: context)
                            } onClear: {
                                try? ShoppingList.clear(session: session, context: context)
                            }
                            GroceryListCard(list: list, grouping: grouping, canSwap: session.status == .planned) { item in
                                try? ShoppingList.setToBuy(item.name, !list.isTicked(item), session: session, context: context)
                            } onSwap: { item, dish in
                                swapping = SwapItem(sources: ShoppingList.sources(of: item, session: session, dish: dish), item: item)
                            } onUndo: { list.undoSwap($0, session: session, context: context) }
                            ForEach(list.leftOut, id: \.ingredient.persistentModelID) { recipe, ingredient in
                                HStack {
                                    Text("\(ingredient.name): left out of \(recipe.title)").tokenFont(.footnote).foregroundStyle(DesignTokens.Color.textSecondary)
                                    Spacer(minLength: DesignTokens.Spacing.sm)
                                    if session.status == .planned {
                                        Button("Undo") { MealSwaps.set(nil, for: ingredient, in: recipe, session: session, context: context) }
                                            .tokenFont(.subheadline)
                                            .foregroundStyle(DesignTokens.Color.accentPrimary)
                                            .frame(minWidth: 44, minHeight: 44)
                                            .accessibilityLabel("Go back to \(ingredient.name)")
                                    }
                                }
                            }
                            AlwaysHaveRow(count: list.stapleItems.count) { isShowingPantry = true }
                        }
                    } else {
                        NothingPlanned { openPicker(session) }
                    }
                }
                .padding(.horizontal, DesignTokens.Spacing.lg)
                .padding(.top, DesignTokens.Spacing.sm)
                .padding(.bottom, DesignTokens.Spacing.xl)
            }
            .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) {
                if !dishes.isEmpty {
                    SendListBar(items: list.toBuy, providers: GrocerySendViewModel.buttonProviders(providers), sender: sender, onNext: onNext, isCooking: session?.status == .cooking)
                }
            }
            .onChange(of: list.toBuy) { sender.clear() }
            .onChange(of: sender.urlToOpen) { _, url in
                if let url { openURL(url); sender.clear() }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $swapping) { swap in
                SwapSheet(request: swap.request) { chosen, always in
                    for (recipe, ingredient) in swap.sources {
                        // The amounts were for the whole list; each dish gets its share.
                        let share = swap.item.quantity > 0 ? ingredient.quantity / swap.item.quantity : 1
                        let own = IngredientSwap(parts: chosen.parts.map { .init($0.name, $0.quantity * share, $0.unit) }, effect: chosen.effect, isAI: chosen.isAI)
                        MealSwaps.set(own, always: always, for: ingredient, in: recipe, session: session, context: context)
                    }
                }
            }
            .sheet(isPresented: $isShowingPantry) {
                PantrySheet(session: session)
            }
            .sheet(isPresented: $isPicking) {
                AddDishesSheet(recipes: recipes, model: model) {
                    try? model.applyPicks(from: recipes, sessions: sessions, context: context)
                }
            }
        }
    }

    /// A shopping list item to replace, with the dishes that need it.
    private struct SwapItem: Identifiable {
        let id = UUID()
        let sources: [(recipe: Recipe, ingredient: Ingredient)]
        let item: GroceryItem

        @MainActor var request: SwapRequest {
            SwapRequest(id: 0, ingredient: IngredientDraft(name: item.name, quantity: item.quantity, unit: item.unit, category: item.aisle, swaps: []),
                        dish: sources.first?.recipe.title ?? "", scale: 1)
        }
    }

    private func openPicker(_ session: CookSession?) {
        model.beginPicking(from: session)
        isPicking = true
    }
}

/// Emoji + name + servings pills, and the dashed "+ Add". Figma: Dish pills.
struct DishPills: View {
    let dishes: [Recipe]
    let session: CookSession
    let model: PlanViewModel
    /// False while the meal is cooking: its dishes are fixed.
    var isEditable = true
    let onAdd: () -> Void
    @Environment(\.modelContext) private var context

    var body: some View {
        FlowLayout(spacing: DesignTokens.Spacing.sm) {
            ForEach(dishes) { recipe in
                if isEditable {
                    Menu {
                        Button("More servings", systemImage: "plus") { model.changeServings(of: recipe, by: 1, in: session, context: context) }
                        Button("Fewer servings", systemImage: "minus") { model.changeServings(of: recipe, by: -1, in: session, context: context) }
                        Button("Remove from tonight", systemImage: "trash", role: .destructive) { model.remove(recipe, from: session, context: context) }
                    } label: {
                        pill(for: recipe)
                    }
                    .accessibilityLabel(label(for: recipe))
                    .accessibilityHint("Change servings or remove")
                } else {
                    pill(for: recipe)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(label(for: recipe))
                }
            }
            if isEditable, dishes.count < PlanViewModel.maxDishes {
                Button(action: onAdd) {
                    Label("Add", systemImage: "plus")
                        .labelStyle(CompactLabelStyle())
                        .tokenFont(.subheadline)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                        .padding(.horizontal, DesignTokens.Spacing.md)
                        .padding(.vertical, DesignTokens.Spacing.sm)
                        .overlay(Capsule().strokeBorder(DesignTokens.Color.outline, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
                }
                .accessibilityLabel("Add dishes")
            }
        }
    }

    private func pill(for recipe: Recipe) -> some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            Text(recipe.emoji)
            Text(recipe.title).foregroundStyle(DesignTokens.Color.textPrimary).lineLimit(1)
            Text("×\(session.servings(for: recipe))").foregroundStyle(DesignTokens.Color.textSecondary)
        }
        .tokenFont(.subheadline)
        .padding(.horizontal, DesignTokens.Spacing.md)
        .padding(.vertical, DesignTokens.Spacing.sm)
        .background(DishTint.forEmoji(recipe.emoji).softColor, in: Capsule())
    }

    private func label(for recipe: Recipe) -> String {
        let servings = session.servings(for: recipe)
        return "\(recipe.title), \(servings == 1 ? String(localized: "1 serving") : String(localized: "\(servings) servings"))"
    }
}

/// Shown when nothing is planned. Figma: Screen/Timeline (empty).
struct NothingPlanned: View {
    let onAdd: () -> Void

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.lg) {
            Text("🍽️")
                .font(.system(size: 60))
                .frame(width: 128, height: 128)
                .sticker(Circle(), fill: DesignTokens.Color.dish1Soft, shadowOffset: 4)
                .accessibilityHidden(true)
            Text("Nothing planned yet")
                .tokenFont(.title3)
                .foregroundStyle(DesignTokens.Color.textPrimary)
            Text("Add 1–4 dishes and CookFlow lines them up to finish together.")
                .tokenFont(.body)
                .foregroundStyle(DesignTokens.Color.textSecondary)
                .multilineTextAlignment(.center)
            Button("Add dishes", action: onAdd)
                .buttonStyle(StickerButtonStyle())
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 100)
    }
}

/// Pick up to four recipes for tonight. Figma: Sheet/AddDishes.
struct AddDishesSheet: View {
    let recipes: [Recipe]
    let model: PlanViewModel
    let onDone: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                    Text("Pick up to \(PlanViewModel.maxDishes) · \(model.picked.count) picked")
                        .tokenFont(.footnote)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                    VStack(spacing: 0) {
                        ForEach(recipes) { recipe in
                            let on = model.picked.contains(recipe.id)
                            Button { model.togglePick(recipe) } label: {
                                HStack(spacing: DesignTokens.Spacing.md) {
                                    Text(recipe.emoji).font(.system(size: 24))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(recipe.title).tokenFont(.body).foregroundStyle(DesignTokens.Color.textPrimary)
                                        if let minutes = recipe.totalMinutes() {
                                            Text("\(minutes) min").tokenFont(.footnote).foregroundStyle(DesignTokens.Color.textSecondary)
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 24))
                                        .foregroundStyle(on ? DesignTokens.Color.accentHighlight : DesignTokens.Color.textTertiary)
                                }
                                .padding(.horizontal, DesignTokens.Spacing.lg)
                                .padding(.vertical, DesignTokens.Spacing.md)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(!model.canPick(recipe))
                            .opacity(model.canPick(recipe) ? 1 : 0.4)
                            .accessibilityAddTraits(on ? .isSelected : [])
                            if recipe.id != recipes.last?.id {
                                Rectangle().fill(DesignTokens.Color.borderDefault).frame(height: 1)
                            }
                        }
                    }
                    .sticker(cornerRadius: DesignTokens.Radius.md, fill: DesignTokens.Color.bgSurface)
                }
                .padding(DesignTokens.Spacing.lg)
            }
            .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
            .navigationTitle("Tonight's dishes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { onDone(); dismiss() }.fontWeight(.bold)
                }
            }
            .tint(DesignTokens.Color.accentPrimary)
        }
    }
}

/// Wraps children onto new lines, left-aligned.
struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, width), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
