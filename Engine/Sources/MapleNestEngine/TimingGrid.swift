import Foundation

/// One Spouse's CPP and OAS start ages.
public struct StartAges: Sendable, Hashable {
    public var cpp: Int
    public var oas: Int

    public init(cpp: Int, oas: Int) {
        self.cpp = cpp
        self.oas = oas
    }
}

extension Plan {
    /// The plan with one Spouse's CPP and OAS start ages set to `ages`: adopting a timing grid cell.
    public func withStartAges(_ ages: StartAges, forSpouse index: Int) -> Plan {
        var copy = self
        copy.spouses[index].cppRetirement = nil
        copy.spouses[index].oasRetirement = nil
        copy.spouses[index].cppStartAge = ages.cpp
        copy.spouses[index].oasStartAge = ages.oas
        return copy
    }

    /// One Spouse's CPP and OAS start ages.
    public func startAges(ofSpouse index: Int) -> StartAges {
        StartAges(cpp: spouses[index].cppStartAge, oas: spouses[index].oasStartAge)
    }
}

/// One cell of the CPP and OAS timing grid: the optimizer re-run with those start ages.
public struct TimingCell: Sendable, Equatable {
    public var startAges: StartAges
    /// The headline numbers in today's and in future dollars.
    public var today: HeadlineNumbers
    public var future: HeadlineNumbers

    public func numbers(in dollars: Dollars) -> HeadlineNumbers {
        dollars == .today ? today : future
    }

    /// The change in estate, lifetime tax and Funded Percent against `baseline` (the current start ages).
    public func changes(from baseline: TimingCell, in dollars: Dollars) -> [HeadlineChange] {
        let mine = numbers(in: dollars), theirs = baseline.numbers(in: dollars)
        return TimingGrid.measures.map { HeadlineChange(measure: $0, value: mine[$0], baseline: theirs[$0]) }
    }
}

/// Every CPP start age (60 to 70) against every OAS start age (65 to 70) for one Spouse, with the
/// other Spouse's ages held as they are.
public struct TimingGrid: Sendable, Equatable {
    public static let measures: [HeadlineMeasure] = [.estate, .lifetimeTax, .fundedPercent]

    public var spouse: Int
    public let cppAges = Array(60...70)
    public let oasAges = Array(65...70)
    /// The plan's start ages for this Spouse.
    public var current: StartAges
    /// CPP-major order: every OAS age for CPP 60, then for CPP 61, and so on.
    public var cells: [TimingCell]
    /// The cell the plan's Optimization Goal ranks best, for Opportunities.
    public var best: TimingCell?

    public func cell(_ ages: StartAges) -> TimingCell? {
        cells.first { $0.startAges == ages }
    }

    /// The cell at the plan's current start ages: what every change is measured against.
    public var baseline: TimingCell {
        cell(current) ?? cells[0]
    }
}

/// Re-runs the optimizer for every CPP and OAS start-age pair of one Spouse. The cells run in
/// parallel; the app runs it off the main thread.
public func timingGrid(_ plan: Plan, spouse index: Int, rules: Rules) -> TimingGrid {
    let ages = (60...70).flatMap { cpp in (65...70).map { StartAges(cpp: cpp, oas: $0) } }
    // Ranked at the planned spending, shown as the plan would be at those ages.
    let results = Slots<Projection>(count: ages.count), shown = Slots<Projection>(count: ages.count)
    DispatchQueue.concurrentPerform(iterations: ages.count) { i in
        let cellPlan = plan.withStartAges(ages[i], forSpouse: index)
        let context = Optimizer.Context(cellPlan, rules: rules)
        let ranked = Optimizer.project(context, goal: plan.optimizationGoal)
        results.set(i, ranked)
        shown.set(i, Optimizer.meeting(plan.optimizationGoal, ranked, context))
    }
    let projections = results.values
    let cells = zip(ages, shown.values).map { ages, projection in
        TimingCell(startAges: ages, today: HeadlineNumbers(projection.valued(in: .today)),
                   future: HeadlineNumbers(projection))
    }
    // Among cells the goal ranks equal, the one closest to the current start ages wins, so a Spouse
    // without CPP (where every CPP age ties) keeps their CPP start age.
    let current = plan.startAges(ofSpouse: index)
    let distance = { (i: Int) in abs(ages[i].cpp - current.cpp) + abs(ages[i].oas - current.oas) }
    let goal = plan.optimizationGoal
    let bestIndex = projections.indices.dropFirst().reduce(0) { best, i in
        if Optimizer.isBetter(projections[i], than: projections[best], for: goal) { return i }
        if Optimizer.isBetter(projections[best], than: projections[i], for: goal) { return best }
        return distance(i) < distance(best) ? i : best
    }
    return TimingGrid(spouse: index, current: plan.startAges(ofSpouse: index), cells: cells,
                      best: cells.isEmpty ? nil : cells[bestIndex])
}
