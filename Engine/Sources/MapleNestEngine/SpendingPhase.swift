/// A named range of the Reference Spouse's ages with a yearly after-tax spending target in today's
/// dollars, such as go-go, slow-go and no-go. Both ages are included: "65 to 74" covers ten years.
public struct SpendingPhase: Sendable, Equatable, Codable {
    public var name: String
    /// The Reference Spouse's age in the first year of the phase.
    public var fromAge: Int
    /// The Reference Spouse's age in the last year of the phase.
    public var toAge: Int
    /// After-tax dollars to spend each year, in today's dollars.
    public var yearlyTarget: Double
    /// Set when the phase starts or ends at a retirement: `fromAge` or `toAge` then follows it.
    public var fromRetirement: RetirementLink?
    public var toRetirement: RetirementLink?

    public init(name: String, fromAge: Int, toAge: Int, yearlyTarget: Double) {
        self.name = name
        self.fromAge = fromAge
        self.toAge = toAge
        self.yearlyTarget = yearlyTarget
    }

    public func covers(age: Int) -> Bool {
        // An end before the start (an "until" a retirement that comes first, or a stale edit) leaves
        // the phase empty, so it never quietly covers one age.
        guard toAge >= fromAge else { return false }
        return (fromAge...toAge).contains(age)
    }

    /// The names MapleNest gives the first three phases.
    public static let defaultNames = ["Go-go", "Slow-go", "No-go"]
}

/// Something wrong with how the Spending Phases cover the retirement years, flagged so every
/// retirement year has exactly one target.
public enum SpendingPhaseIssue: Sendable, Equatable {
    /// No phase covers these ages of the Reference Spouse (both included).
    case gap(fromAge: Int, toAge: Int)
    /// More than one phase covers these ages (both included).
    case overlap(fromAge: Int, toAge: Int, phases: [String])

    public var description: String {
        switch self {
        case let .gap(from, to):
            from == to ? "No spending phase covers age \(from)." : "No spending phase covers ages \(from) to \(to)."
        case let .overlap(from, to, phases):
            (from == to ? "Age \(from) is" : "Ages \(from) to \(to) are")
                + " in more than one phase: \(phases.joined(separator: ", "))."
        }
    }
}

extension Plan {
    /// The phase that sets the target at the Reference Spouse's `age`: the first one covering it.
    public func spendingPhase(atAge age: Int) -> SpendingPhase? {
        spendingPhases.first { $0.covers(age: age) }
    }

    /// The Reference Spouse's ages that need a target: from their age in the first spending year
    /// (their Retirement Date's year, or the year after the Snapshot if that is later) to their age
    /// in the last year of the Projection.
    public var spendingAges: ClosedRange<Int>? {
        guard !spouses.isEmpty else { return nil }
        let reference = referenceSpouse
        let firstYear = max(reference.retirementDate.year, startYear + 1)
        let lastYear = spouses.map(\.planEndYear).max() ?? startYear
        guard firstYear <= lastYear else { return nil }
        return reference.age(in: firstYear)...reference.age(in: lastYear)
    }

    /// Gaps and overlaps in the Spending Phases across the retirement years, youngest age first.
    /// A plan with no Spending Phases has nothing to flag yet.
    public var spendingPhaseIssues: [SpendingPhaseIssue] {
        guard !spendingPhases.isEmpty, let ages = spendingAges else { return [] }
        var issues: [SpendingPhaseIssue] = []
        var age = ages.lowerBound
        while age <= ages.upperBound {
            let covering = spendingPhases.filter { $0.covers(age: age) }.map(\.name)
            // Extend the run while the same phases (or none) cover the following ages.
            var end = age
            while end < ages.upperBound, spendingPhases.filter({ $0.covers(age: end + 1) }).map(\.name) == covering {
                end += 1
            }
            if covering.isEmpty { issues.append(.gap(fromAge: age, toAge: end)) }
            if covering.count > 1 { issues.append(.overlap(fromAge: age, toAge: end, phases: covering)) }
            age = end + 1
        }
        return issues
    }

    /// Go-go, slow-go and no-go phases from the Reference Spouse's retirement to the end of the plan,
    /// as a starting point Alex edits: go-go for ten years, slow-go for ten, then no-go.
    public func defaultSpendingPhases() -> [SpendingPhase] {
        guard let ages = spendingAges else { return [] }
        let start = ages.lowerBound, end = ages.upperBound
        let goGoEnd = min(end, start + 9)
        let slowGoEnd = min(end, goGoEnd + 10)
        var phases = [SpendingPhase(name: "Go-go", fromAge: start, toAge: goGoEnd, yearlyTarget: 80_000)]
        if goGoEnd < end { phases.append(SpendingPhase(name: "Slow-go", fromAge: goGoEnd + 1, toAge: slowGoEnd, yearlyTarget: 70_000)) }
        if slowGoEnd < end { phases.append(SpendingPhase(name: "No-go", fromAge: slowGoEnd + 1, toAge: end, yearlyTarget: 60_000)) }
        return phases
    }
}
