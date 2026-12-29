import CookFlowCore
import SwiftData
import SwiftUI

/// Create, edit or review a recipe. Figma: Screen/RecipeEditor.
struct RecipeEditorView: View {
    @State private var model: RecipeEditorViewModel
    @State private var saveError: String?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    var onSaved: (Recipe) -> Void = { _ in }

    init(recipe: Recipe, onSaved: @escaping (Recipe) -> Void = { _ in }) {
        _model = State(initialValue: RecipeEditorViewModel(recipe: recipe))
        self.onSaved = onSaved
    }

    init(draft: RecipeDraft, onSaved: @escaping (Recipe) -> Void = { _ in }) {
        _model = State(initialValue: RecipeEditorViewModel(draft: draft))
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                    if let banner = model.aiBanner { AIBanner(text: banner) }
                    titleCard
                    sectionHeader(String(localized: "Ingredients"))
                    ingredientsCard
                    addButton("Add ingredient") { model.addIngredient() }
                    sectionHeader(String(localized: "Steps"))
                    if let message = model.issues.stepsHeader { InlineError(message: message) }
                    ForEach(model.draft.steps) { step in
                        stepView(step)
                    }
                    addButton("Add step") { withAnimation(.snappy) { model.addStep() } }
                }
                .padding(.horizontal, DesignTokens.Spacing.lg)
                .padding(.vertical, DesignTokens.Spacing.md)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
            .navigationTitle(model.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .fontWeight(.bold)
                        .disabled(!model.canSave)
                }
            }
            .tint(DesignTokens.Color.accentPrimary)
            .alert("Couldn't save", isPresented: .constant(saveError != nil)) {
                Button("OK") { saveError = nil }
            } message: {
                Text(saveError ?? "")
            }
        }
    }

    private func save() {
        do {
            let recipe = try model.save(in: context)
            onSaved(recipe)
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }

    // MARK: Sections

    private var titleCard: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                Text("NAME").tokenFont(.caption).foregroundStyle(DesignTokens.Color.textTertiary)
                HStack(spacing: DesignTokens.Spacing.sm) {
                    TextField("Emoji", text: $model.draft.emoji)
                        .font(.system(size: 22))
                        .frame(width: 34)
                        .accessibilityLabel("Dish emoji")
                    TextField("What's it called?", text: $model.draft.title)
                        .tokenFont(.title3)
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                }
                if let message = model.issues.title { InlineError(message: message) }
            }
            .padding(.horizontal, DesignTokens.Spacing.lg)
            .padding(.vertical, DesignTokens.Spacing.md)
            divider
            HStack {
                Text(String(localized: "Servings")).tokenFont(.body).foregroundStyle(DesignTokens.Color.textPrimary)
                Spacer()
                PillStepper(label: String(localized: "Servings"), value: $model.draft.servings, range: 1...24) { "\($0)" }
            }
            .padding(.horizontal, DesignTokens.Spacing.lg)
            .padding(.vertical, DesignTokens.Spacing.sm)
        }
        .sticker(cornerRadius: DesignTokens.Radius.md, fill: DesignTokens.Color.bgSurface)
    }

    private var ingredientsCard: some View {
        VStack(spacing: 0) {
            ForEach($model.draft.ingredients) { $ingredient in
                HStack(spacing: DesignTokens.Spacing.md) {
                    Text(ingredient.emoji.isEmpty ? "🥄" : ingredient.emoji)
                        .font(.system(size: 17))
                        .frame(width: 32, height: 32)
                        .sticker(Circle(), fill: DesignTokens.Color.bgSurfaceSecondary, outlineWidth: 1.5, shadowOffset: 0)
                        .accessibilityHidden(true)
                    TextField("Ingredient", text: $ingredient.name)
                        .tokenFont(.body)
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                    if ingredient.isOptional {
                        Text("optional").tokenFont(.caption).foregroundStyle(DesignTokens.Color.textTertiary)
                    }
                    TextField("Amount", text: amountBinding($ingredient))
                        .tokenFont(.subheadline)
                        .foregroundStyle(DesignTokens.Color.textSecondary)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 110)
                        .accessibilityLabel("Amount of \(ingredient.name)")
                }
                .padding(.horizontal, DesignTokens.Spacing.lg)
                .padding(.vertical, DesignTokens.Spacing.md)
                .contextMenu {
                    Toggle("Optional", isOn: $ingredient.isOptional)
                    Button("Delete ingredient", systemImage: "trash", role: .destructive) { model.removeIngredient(ingredient.id) }
                }
                .accessibilityAction(named: "Delete") { model.removeIngredient(ingredient.id) }
                if ingredient.id != model.draft.ingredients.last?.id { divider }
            }
        }
        .sticker(cornerRadius: DesignTokens.Radius.md, fill: DesignTokens.Color.bgSurface)
        .opacity(model.draft.ingredients.isEmpty ? 0 : 1)
    }

    /// Edits the amount as text ("1½ tbsp") but stores quantity and unit.
    private func amountBinding(_ ingredient: Binding<IngredientDraft>) -> Binding<String> {
        Binding(get: { ingredient.wrappedValue.amountText }, set: { ingredient.wrappedValue.amountText = $0 })
    }

    @ViewBuilder
    private func stepView(_ step: StepDraft) -> some View {
        let error = model.issues.steps[step.id]
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            if model.expandedStepID == step.id {
                StepEditorCard(model: model, stepID: step.id)
            } else {
                Button { withAnimation(.snappy) { model.toggleExpanded(step.id) } } label: {
                    StepCard(row: .init(id: 0, number: model.number(of: step.id),
                                        text: step.text.isEmpty ? String(localized: "New step") : step.text,
                                        meta: StepMeta.text(for: step), doneWhen: step.doneWhen, why: step.why, isAhead: step.isAhead))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the step's timing and equipment")
            }
            if let error { InlineError(message: error) }
        }
        .contextMenu {
            Button("Move up", systemImage: "arrow.up") { model.moveStep(step.id, by: -1) }
            Button("Move down", systemImage: "arrow.down") { model.moveStep(step.id, by: 1) }
            Button("Delete step", systemImage: "trash", role: .destructive) { model.removeStep(step.id) }
        }
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .tokenFont(.title3)
            .foregroundStyle(DesignTokens.Color.textPrimary)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, DesignTokens.Spacing.sm)
    }

    private func addButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: "plus").labelStyle(CompactLabelStyle())
        }
        .tokenFont(.body)
        .foregroundStyle(DesignTokens.Color.accentPrimary)
    }

    private var divider: some View {
        Rectangle().fill(DesignTokens.Color.borderDefault).frame(height: 1)
    }
}

/// The open step: text, timing, equipment and (behind More options) dependencies
/// and how long it can wait. Figma: Step 2 (editing).
private struct StepEditorCard: View {
    @Bindable var model: RecipeEditorViewModel
    let stepID: UUID

    private var index: Int? { model.draft.steps.firstIndex { $0.id == stepID } }

    var body: some View {
        if let index {
            let step = $model.draft.steps[index]
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: DesignTokens.Spacing.md) {
                    Text("\(index + 1)")
                        .tokenFont(.subheadline)
                        .foregroundStyle(DesignTokens.Color.textOnAccent)
                        .frame(width: 28, height: 28)
                        .background(DesignTokens.Color.accentPrimary, in: Circle())
                        .accessibilityHidden(true)
                    TextField("What happens in this step?", text: step.text, axis: .vertical)
                        .tokenFont(.body)
                        .foregroundStyle(DesignTokens.Color.textPrimary)
                        .accessibilityLabel("Step \(index + 1)")
                    Button { withAnimation(.snappy) { model.toggleExpanded(stepID) } } label: {
                        Image(systemName: "chevron.up")
                    }
                    .foregroundStyle(DesignTokens.Color.textTertiary)
                    .accessibilityLabel("Close step")
                }
                .padding(.horizontal, DesignTokens.Spacing.lg)
                .padding(.vertical, DesignTokens.Spacing.md)

                row(String(localized: "Total time")) {
                    PillStepper(label: String(localized: "Total time"), value: step.durationMin, range: RecipeEditorViewModel.durationRange, step: step.wrappedValue.durationMin >= 120 ? 30 : 1) { StepMeta.duration($0) }
                }
                row(String(localized: "Hands-on")) {
                    PillStepper(label: String(localized: "Hands-on time"), value: step.activeMin, range: 0...max(step.wrappedValue.durationMin, step.wrappedValue.activeMin)) { String(localized: "\($0) min") }
                }
                row(String(localized: "Equipment")) {
                    Picker("Equipment", selection: step.equipment) {
                        Text("None").tag(EquipmentKind?.none)
                        ForEach(EquipmentKind.allCases, id: \.self) { kind in
                            Text(kind.displayName.capitalized).tag(EquipmentKind?.some(kind))
                        }
                    }
                    .tint(DesignTokens.Color.textSecondary)
                }
                if model.moreOptions.contains(stepID) {
                    note(String(localized: "Done when"), text: step.doneWhen)
                    note(String(localized: "Why"), text: step.why)
                    row(String(localized: "Do ahead")) {
                        Toggle("Do ahead", isOn: step.isAhead).labelsHidden().tint(DesignTokens.Color.accentHighlight)
                    }
                    if step.wrappedValue.isAhead { note(String(localized: "Quick version"), text: step.quickText) }
                    row(String(localized: "Depends on")) {
                        Menu {
                            ForEach(model.draft.steps.filter { $0.id != stepID }) { other in
                                Button {
                                    model.toggleDependency(of: stepID, on: other.id)
                                } label: {
                                    let on = step.wrappedValue.dependsOn.contains(other.id)
                                    Label("Step \(model.number(of: other.id)): \(other.text.isEmpty ? String(localized: "New step") : other.text)",
                                          systemImage: on ? "checkmark" : "")
                                }
                            }
                        } label: {
                            Text(model.dependencyLabel(for: step.wrappedValue))
                                .tokenFont(.body)
                                .foregroundStyle(DesignTokens.Color.textSecondary)
                        }
                    }
                    row(String(localized: "Can wait before serving")) {
                        PillStepper(label: String(localized: "Can wait before serving"), value: step.canHoldMin, range: RecipeEditorViewModel.holdRange, step: 5) { $0 == 0 ? "—" : String(localized: "\($0) min") }
                    }
                } else {
                    Rectangle().fill(DesignTokens.Color.borderDefault).frame(height: 1)
                    Button { withAnimation(.snappy) { _ = model.moreOptions.insert(stepID) } } label: {
                        HStack {
                            Text("More options").tokenFont(.body).foregroundStyle(DesignTokens.Color.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(DesignTokens.Color.textTertiary)
                        }
                        .padding(.horizontal, DesignTokens.Spacing.lg)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Rectangle().fill(DesignTokens.Color.borderDefault).frame(height: 1)
                Button(role: .destructive) { withAnimation(.snappy) { model.removeStep(stepID) } } label: {
                    Label("Delete step", systemImage: "trash").frame(maxWidth: .infinity).frame(minHeight: 44)
                }
                .tokenFont(.body)
                .foregroundStyle(DesignTokens.Color.accentPrimary)
            }
            .background(DesignTokens.Color.bgSurface)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.md, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: DesignTokens.Radius.md, style: .continuous)
                    .strokeBorder(DesignTokens.Color.accentPrimary, lineWidth: 2)
            }
            .background {
                RoundedRectangle(cornerRadius: DesignTokens.Radius.md, style: .continuous)
                    .fill(DesignTokens.Color.shadowHard)
                    .offset(y: DesignTokens.Sticker.shadowOffset)
            }
        }
    }

    private func note(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Rectangle().fill(DesignTokens.Color.borderDefault).frame(height: 1)
            TextField(title, text: text, axis: .vertical)
                .tokenFont(.body)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .padding(.horizontal, DesignTokens.Spacing.lg)
                .frame(minHeight: 44)
                .accessibilityLabel(title)
        }
    }

    private func row<Trailing: View>(_ title: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        VStack(spacing: 0) {
            Rectangle().fill(DesignTokens.Color.borderDefault).frame(height: 1)
            HStack {
                Text(title).tokenFont(.body).foregroundStyle(DesignTokens.Color.textPrimary)
                Spacer()
                trailing()
            }
            .padding(.horizontal, DesignTokens.Spacing.lg)
            .frame(minHeight: 44)
        }
    }
}

/// The AI-draft notice at the top of the review screen. Figma: AI draft banner.
private struct AIBanner: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: DesignTokens.Spacing.md) {
            Image(systemName: "sparkles")
                .foregroundStyle(DesignTokens.Color.accentHighlight)
                .accessibilityHidden(true)
            Text(text)
                .tokenFont(.subheadline)
                .foregroundStyle(DesignTokens.Color.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(DesignTokens.Spacing.lg)
        .background(DesignTokens.Color.accentSoft, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.md, style: .continuous))
    }
}

#if DEBUG
#Preview("Edit") {
    let container = PreviewStore.sample()
    let recipe = (try? container.mainContext.fetch(FetchDescriptor<Recipe>()))?.first { $0.title.contains("pork") }
    return Group { if let recipe { RecipeEditorView(recipe: recipe) } }
        .modelContainer(container)
}

#Preview("New") {
    RecipeEditorView(draft: .blank())
        .modelContainer(PreviewStore.empty())
}
#endif
