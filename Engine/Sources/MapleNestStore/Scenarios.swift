import Foundation
import MapleNestEngine

/// A named variation of the plan's inputs: a full copy of the plan that Alex can change freely.
public struct Scenario: Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var plan: Plan

    public init(id: UUID = UUID(), name: String, plan: Plan) {
        self.id = id
        self.name = name
        self.plan = plan
    }
}

/// The plan file's Scenarios and which plan is the baseline for tracking: one Scenario, or the main
/// plan when `baselineID` is nil.
public struct Scenarios: Sendable, Equatable {
    /// In the order Alex made them.
    public var list: [Scenario]
    /// The Scenario Plan-vs-Actual compares against, or nil for the main plan (the default).
    public var baselineID: Scenario.ID? {
        didSet { if let baselineID, self[baselineID] == nil { self.baselineID = nil } }
    }

    public init(list: [Scenario] = [], baselineID: Scenario.ID? = nil) {
        self.list = list
        self.baselineID = baselineID
    }

    /// The baseline Scenario, or nil when the main plan is the baseline.
    public var baseline: Scenario? { baselineID.flatMap { self[$0] } }

    public subscript(id: Scenario.ID) -> Scenario? {
        list.first { $0.id == id }
    }

    /// Adds a Scenario holding a copy of `plan` at the end of the list, and returns its id.
    @discardableResult
    public mutating func add(named name: String, copying plan: Plan) -> Scenario.ID {
        let scenario = Scenario(name: name, plan: plan)
        list.append(scenario)
        return scenario.id
    }

    /// Renames a Scenario. A blank name keeps the old one.
    public mutating func rename(_ id: Scenario.ID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let i = list.firstIndex(where: { $0.id == id }) else { return }
        list[i].name = trimmed
    }

    /// Deletes a Scenario. Deleting the baseline makes the main plan the baseline again.
    public mutating func delete(_ id: Scenario.ID) {
        list.removeAll { $0.id == id }
        if baselineID == id { baselineID = nil }
    }

    /// "New scenario", or "New scenario 2" and so on when that name is taken.
    public func unusedName(_ base: String = "New scenario") -> String {
        let used = Set(list.map(\.name))
        if !used.contains(base) { return base }
        return (2...).lazy.map { "\(base) \($0)" }.first { !used.contains($0) }!
    }

    /// Applies the same change to every Scenario's plan, for changes that belong to the Household
    /// rather than to one what-if, such as a new Snapshot from InvestmentTracker.
    public mutating func updateEveryPlan(_ change: (inout Plan) -> Void) {
        for i in list.indices { change(&list[i].plan) }
    }
}
