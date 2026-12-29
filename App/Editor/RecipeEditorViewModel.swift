import CookFlowCore
import Foundation
import Observation
import Scheduler
import SwiftData

@MainActor
@Observable
final class RecipeEditorViewModel {
    struct Issues: Equatable {
        var title: String?
        var stepsHeader: String?
        var steps: [UUID: String] = [:]

        var isEmpty: Bool { title == nil && stepsHeader == nil && steps.isEmpty }
    }

    static let durationRange = 1...1440
    static let holdRange = 0...240

    var draft: RecipeDraft
    let existing: Recipe?
    /// The step whose details are open (one at a time, like the Figma frame).
    var expandedStepID: UUID?
    /// Steps with "More options" open.
    var moreOptions: Set<UUID> = []

    init(recipe: Recipe) {
        draft = RecipeDraft(recipe: recipe)
        existing = recipe
    }

    init(draft: RecipeDraft) {
        self.draft = draft
        existing = nil
        expandedStepID = draft.steps.first?.id
    }

    var title: String {
        if draft.isAIDraft { return String(localized: "Review recipe") }
        return existing == nil ? String(localized: "New recipe") : String(localized: "Edit recipe")
    }

    /// "Check amounts and times. Contains soy and wheat."
    var aiBanner: String? {
        guard draft.isAIDraft else { return nil }
        let allergens = draft.allergens.filter { !$0.isEmpty }
        guard !allergens.isEmpty else { return String(localized: "Check amounts and times.") }
        let list = allergens.map(Self.allergenName).formatted(.list(type: .and).locale(AppLanguage.current.locale))
        return String(localized: "Check amounts and times. Contains \(list).")
    }

    /// The model names allergens in English, from a fixed list.
    static func allergenName(_ name: String) -> String {
        switch name.lowercased() {
        case "soy": String(localized: "soy")
        case "wheat": String(localized: "wheat")
        case "peanuts": String(localized: "peanuts")
        case "tree nuts": String(localized: "tree nuts")
        case "milk": String(localized: "milk")
        case "eggs": String(localized: "eggs")
        case "fish": String(localized: "fish")
        case "shellfish": String(localized: "shellfish")
        case "sesame": String(localized: "sesame")
        default: name
        }
    }

    // MARK: Ingredients

    func addIngredient() {
        draft.ingredients.append(IngredientDraft(name: "", quantity: 0, unit: nil))
    }

    func removeIngredient(_ id: UUID) {
        draft.ingredients.removeAll { $0.id == id }
    }

    // MARK: Steps

    func number(of id: UUID) -> Int {
        (draft.steps.firstIndex { $0.id == id } ?? 0) + 1
    }

    /// New steps follow the previous one by default.
    func addStep() {
        let previous = draft.steps.last.map { [$0.id] } ?? []
        let step = StepDraft(text: "", durationMin: 5, dependsOn: previous)
        draft.steps.append(step)
        expandedStepID = step.id
    }

    func removeStep(_ id: UUID) {
        draft.steps.removeAll { $0.id == id }
        for index in draft.steps.indices { draft.steps[index].dependsOn.removeAll { $0 == id } }
        if expandedStepID == id { expandedStepID = nil }
        moreOptions.remove(id)
    }

    func moveStep(_ id: UUID, by offset: Int) {
        guard let from = draft.steps.firstIndex(where: { $0.id == id }) else { return }
        let to = from + offset
        guard draft.steps.indices.contains(to) else { return }
        draft.steps.swapAt(from, to)
    }

    func toggleExpanded(_ id: UUID) {
        expandedStepID = expandedStepID == id ? nil : id
    }

    func toggleDependency(of step: UUID, on other: UUID) {
        guard let index = draft.steps.firstIndex(where: { $0.id == step }), step != other else { return }
        if let found = draft.steps[index].dependsOn.firstIndex(of: other) {
            draft.steps[index].dependsOn.remove(at: found)
        } else {
            draft.steps[index].dependsOn.append(other)
        }
    }

    /// "None", "Step 1", "Steps 1, 3".
    func dependencyLabel(for step: StepDraft) -> String {
        let numbers = step.dependsOn.compactMap { id in draft.steps.firstIndex { $0.id == id }.map { $0 + 1 } }.sorted()
        switch numbers.count {
        case 0: return String(localized: "None")
        case 1: return String(localized: "Step \(numbers[0])")
        default: return String(localized: "Steps \(numbers.map(String.init).joined(separator: ", "))")
        }
    }

    // MARK: Validation

    var issues: Issues {
        var issues = Issues()
        if draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.title = String(localized: "Give the recipe a name.")
        }
        if draft.steps.isEmpty {
            issues.stepsHeader = String(localized: "Add at least one step.")
        }
        for step in draft.steps where step.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.steps[step.id] = String(localized: "Describe this step.")
        }
        let kitchen = Kitchen(equipment: Dictionary(uniqueKeysWithValues: EquipmentKind.allCases.map { ($0, 1) }))
        let dish = UUID()
        let schedulerSteps = draft.steps.map {
            SchedulerStep(id: $0.id, dishID: dish, durationMin: $0.durationMin, activeMin: $0.activeMin,
                          equipment: $0.equipment, dependsOn: $0.dependsOn, canHoldMin: $0.canHoldMin)
        }
        let byID = Dictionary(uniqueKeysWithValues: draft.steps.map { ($0.id, $0) })
        for problem in SchedulerValidator.problems(in: schedulerSteps, kitchen: kitchen) {
            switch problem {
            case .invalidDuration(let id):
                guard let step = byID[id] else { continue }
                if step.durationMin < 1 {
                    issues.steps[id] = String(localized: "A step takes at least 1 minute.")
                } else if step.activeMin > step.durationMin {
                    issues.steps[id] = String(localized: "Hands-on time can't be longer than the step.")
                } else {
                    issues.steps[id] = String(localized: "Times can't be negative.")
                }
            case .cycle(let ids):
                issues.stepsHeader = String(localized: "Some steps wait on each other in a loop. Check “Depends on”.")
                for id in ids { issues.steps[id] = String(localized: "This step waits on a step that waits on it.") }
            case .duplicateStep, .missingDependency, .impossibleEquipment:
                // Can't happen from the editor: ids are unique, removed steps are
                // unlinked, and every kind of equipment is allowed here.
                continue
            }
        }
        return issues
    }

    var canSave: Bool { issues.isEmpty }

    @discardableResult
    func save(in context: ModelContext) throws -> Recipe {
        try draft.save(into: context, updating: existing)
    }
}
