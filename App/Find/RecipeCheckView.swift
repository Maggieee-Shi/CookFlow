import CookFlowCore
import SwiftData
import SwiftUI

/// "Does this look right?" Ingredients to swap, steps to read, then into tonight's plan.
/// Figma: Screen/RecipeCheck.
struct RecipeCheckView: View {
    @State private var model: RecipeCheckModel
    /// Dishes still to check after this one.
    private let waiting: Int
    /// Already answered for an earlier dish of the same request.
    private let joinsCooking: Bool
    /// With the cook's answer, if a meal was cooking.
    let onAdded: (MidCookChoice?) -> Void
    let onFindAnother: () -> Void
    /// After an edit the recipe is saved, so the check starts again from it.
    let onEdited: (Recipe) -> Void
    @State private var isEditing = false
    @State private var swapping: SwapRequest?
    @State private var problem: String?
    @State private var isAskingMidCook = false
    @Environment(\.cookingAlerts) private var alerts
    @Query private var sessions: [CookSession]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    init(_ item: RecipeToCheck, recipes: [Recipe], joinsCooking: Bool = false, onAdded: @escaping (MidCookChoice?) -> Void, onFindAnother: @escaping () -> Void, onEdited: @escaping (Recipe) -> Void) {
        _model = State(initialValue: RecipeCheckModel(item, recipes: recipes))
        waiting = item.waiting.count
        self.joinsCooking = joinsCooking
        self.onAdded = onAdded
        self.onFindAnother = onFindAnother
        self.onEdited = onEdited
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                Text(model.draft.title)
                    .tokenFont(.largeTitle)
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                FlowLayout(spacing: DesignTokens.Spacing.sm) {
                    OriginPill(origin: model.origin)
                    TagPill(text: facts, fill: DesignTokens.Color.bgSurfaceSecondary)
                    if waiting > 0 { TagPill(text: waiting == 1 ? String(localized: "1 more dish after this") : String(localized: "\(waiting) more dishes after this"), fill: DesignTokens.Color.accentSoft) }
                }
                header("Ingredients")
                SwappableIngredients(rows: rows) { swapping = request(at: $0) } onUndo: { model.undo(at: $0) }
                header("Steps")
                ForEach(model.stepRows) { StepCard(row: $0) }
                Button { add(joinsCooking ? .join : nil) } label: { Text("Add to tonight").frame(maxWidth: .infinity) }
                    .buttonStyle(StickerButtonStyle())
                Button(action: onFindAnother) { Text("Find another").frame(maxWidth: .infinity) }
                    .buttonStyle(StickerButtonStyle(kind: .secondary))
            }
            .padding(DesignTokens.Spacing.lg)
        }
        .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
        .navigationTitle("Does this look right?")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Edit") { isEditing = true } }
        }
        .toolbar(.visible, for: .navigationBar)
        .tint(DesignTokens.Color.accentPrimary)
        .sheet(isPresented: $isEditing) {
            if let existing = model.existing { RecipeEditorView(recipe: existing, onSaved: onEdited) } else { RecipeEditorView(draft: model.draft, onSaved: onEdited) }
        }
        .sheet(item: $swapping) { request in
            SwapSheet(request: request) { swap, always in model.choose(swap, always: always, at: request.id) }
        }
        .alert("Couldn't add to tonight", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }) {
            Button("OK") {}
        } message: { Text(problem ?? "") }
        .modifier(MidCookQuestion(
            isAsking: $isAskingMidCook, dish: model.draft.title, needsWorkAhead: MidCook.needsWorkAhead(model.draft.steps),
            session: MidCook.session(in: sessions), onChoose: add
        ))
    }

    private var facts: String {
        [model.minutes.map(StepMeta.duration), model.draft.steps.contains(where: \.isAhead) ? String(localized: "Do ahead") : nil, String(localized: "serves \(model.draft.servings)")].compactMap(\.self).joined(separator: " · ")
    }

    private var rows: [SwappableIngredients.Row] {
        model.draft.ingredients.enumerated().map { index, one in
            .init(id: index, emoji: one.emoji, name: one.name, amount: one.amountText, isOptional: one.isOptional, swap: model.choices[index]?.swap)
        }
    }

    private func request(at index: Int) -> SwapRequest {
        SwapRequest(id: index, ingredient: model.draft.ingredients[index], dish: model.draft.title, scale: 1)
    }

    private func add(_ midCook: MidCookChoice?) {
        let stopped = midCook == .startNew ? sessions.filter { $0.status == .cooking }.map(\.id) : []
        do {
            switch try model.addToTonight(sessions: sessions, midCook: midCook, context: context) {
            case .alreadyCooking: isAskingMidCook = true
            case .full: problem = String(localized: "Tonight already has \(RecipeDetailViewModel.maxDishesTonight) dishes.")
            case .added, .alreadyAdded:
                alerts.end(stopped)
                onAdded(midCook)
            }
        } catch { problem = error.localizedDescription }
    }

    private func header(_ text: LocalizedStringKey) -> some View {
        Text(text).tokenFont(.title3).foregroundStyle(DesignTokens.Color.textPrimary).accessibilityAddTraits(.isHeader)
    }
}

/// Where a recipe is from. A site's pill opens its page.
struct OriginPill: View {
    let origin: RecipeCheckModel.Origin

    var body: some View {
        switch origin {
        case .site(let name, let url?):
            Link(destination: url) { TagPill(text: String(localized: "From \(name)")) }.accessibilityHint("Opens the original page")
        case .site(let name, nil): TagPill(text: String(localized: "From \(name)"))
        case .starter: TagPill(text: String(localized: "CookFlow recipe"))
        case .ai: TagPill(text: String(localized: "Written by AI, not tested"), fill: DesignTokens.Color.accentSoft)
        case .yours: TagPill(text: String(localized: "Your recipe"))
        }
    }
}
