import CookFlowCore
import Foundation

/// Checks scheduler input before planning. Pure and deterministic: the same
/// input always gives the same problems in the same order.
public enum SchedulerValidator {
    /// Every problem with `steps`, so the editor can show them all at once.
    ///
    /// Order: per step in input order (duplicate id, missing dependencies,
    /// invalid duration, impossible equipment), then cycles ordered by their
    /// first member's position in the input.
    public static func problems(in steps: [SchedulerStep], kitchen: Kitchen) -> [SchedulerError] {
        var problems: [SchedulerError] = []

        // First occurrence of each id wins; later copies are reported as duplicates.
        var indexByID: [UUID: Int] = [:]
        var reportedDuplicates: Set<UUID> = []
        for (index, step) in steps.enumerated() {
            if indexByID[step.id] == nil {
                indexByID[step.id] = index
            } else if reportedDuplicates.insert(step.id).inserted {
                problems.append(.duplicateStep(step.id))
            }
        }

        for (index, step) in steps.enumerated() where indexByID[step.id] == index {
            for dependency in step.dependsOn where indexByID[dependency] == nil {
                problems.append(.missingDependency(step: step.id, missing: dependency))
            }
            if !hasValidTiming(step) {
                problems.append(.invalidDuration(step: step.id))
            }
            if let kind = step.equipment, kitchen.count(of: kind) < 1 {
                problems.append(.impossibleEquipment(step: step.id, kind: kind))
            }
        }

        problems += cycles(in: steps, indexByID: indexByID).map(SchedulerError.cycle)
        return problems
    }

    /// Throws the first problem `problems(in:kitchen:)` would report.
    public static func validate(_ steps: [SchedulerStep], kitchen: Kitchen) throws {
        if let first = problems(in: steps, kitchen: kitchen).first {
            throw first
        }
    }

    // MARK: - Private

    private static func hasValidTiming(_ step: SchedulerStep) -> Bool {
        step.durationMin > 0
            && step.activeMin >= 0
            && step.activeMin <= step.durationMin
            && step.canHoldMin >= 0
    }

    /// Strongly connected components with more than one step, or a step that
    /// depends on itself (Tarjan's algorithm). Missing dependencies are ignored here.
    private static func cycles(in steps: [SchedulerStep], indexByID: [UUID: Int]) -> [[UUID]] {
        // Nodes are input indices of each id's first occurrence.
        let nodes = steps.indices.filter { indexByID[steps[$0].id] == $0 }
        var edges: [[Int]] = Array(repeating: [], count: steps.count)
        for node in nodes {
            edges[node] = steps[node].dependsOn.compactMap { indexByID[$0] }
        }

        var tarjan = Tarjan(edges: edges, size: steps.count)
        for node in nodes where tarjan.order[node] == nil {
            tarjan.connect(node)
        }

        return tarjan.components
            .filter { component in
                component.count > 1 || edges[component[0]].contains(component[0])
            }
            .map { $0.sorted() }
            .sorted { $0[0] < $1[0] }
            .map { component in component.map { steps[$0].id } }
    }

    private struct Tarjan {
        let edges: [[Int]]
        /// Visit order per node; nil until visited.
        var order: [Int?]
        var lowLink: [Int]
        var stack: [Int] = []
        var onStack: Set<Int> = []
        var components: [[Int]] = []
        private var counter = 0

        init(edges: [[Int]], size: Int) {
            self.edges = edges
            self.order = Array(repeating: nil, count: size)
            self.lowLink = Array(repeating: 0, count: size)
        }

        mutating func connect(_ node: Int) {
            order[node] = counter
            lowLink[node] = counter
            counter += 1
            stack.append(node)
            onStack.insert(node)

            for next in edges[node] {
                if let nextOrder = order[next] {
                    if onStack.contains(next) {
                        lowLink[node] = min(lowLink[node], nextOrder)
                    }
                } else {
                    connect(next)
                    lowLink[node] = min(lowLink[node], lowLink[next])
                }
            }

            guard lowLink[node] == order[node] else { return }
            var component: [Int] = []
            while let top = stack.popLast() {
                onStack.remove(top)
                component.append(top)
                if top == node { break }
            }
            components.append(component)
        }
    }
}
