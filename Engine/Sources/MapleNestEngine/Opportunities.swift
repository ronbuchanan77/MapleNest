import Foundation

/// A change the engine tried on the plan that meets its Optimization Goal better, with the dollar
/// effect on that goal. Applying it is setting the plan to `plan`.
public struct Opportunity: Sendable, Equatable {
    public enum Change: Sendable, Equatable {
        /// One Spouse's CPP and OAS start ages: the timing grid's best cell.
        case startAges(StartAges, spouse: Int)
        /// Every Withdrawal Override removed, so the optimizer chooses the withdrawals in every phase
        /// from its candidates (the RRSP meltdowns among them).
        case optimizerWithdrawals
    }

    /// What the effect is measured in. Each is positive when the plan improves.
    public enum Measure: Sendable, Equatable {
        /// More after-tax estate at the end of the plan (largest estate).
        case estate
        /// Less tax over every year plus the final return (least lifetime tax).
        case lifetimeTax
        /// More spending a year in the first retirement year: the Funded Percent gained times that
        /// year's target (highest spending).
        case yearlySpending
        /// Less Shortfall over the plan: funding the spending outranks every goal.
        case shortfall
    }

    public var change: Change
    /// One line for the Overview.
    public var title: String
    /// The plan with the change applied.
    public var plan: Plan
    public var measure: Measure
    /// The effect in today's and in future dollars.
    public var today: Double
    public var future: Double

    public func effect(in dollars: Dollars) -> Double {
        dollars == .today ? today : future
    }
}

/// The changes that improve `plan` on its Optimization Goal, largest effect first. `grids` are the
/// plan's CPP and OAS timing grids (the app already runs them in the background); each grid's best
/// cell is re-projected for its exact effect. Costs an optimizer run per change tried, so the app runs
/// it off the main thread.
///
/// A different Withdrawal Strategy, an RRSP meltdown ceiling or another goal's choice never beats the
/// optimized plan on its own goal, because the optimizer already ranks those candidates; they show up
/// only where Withdrawal Overrides keep the optimizer from choosing, as `optimizerWithdrawals`.
public func opportunities(_ plan: Plan, rules: Rules, grids: [TimingGrid]) -> [Opportunity] {
    let goal = plan.optimizationGoal
    var tries: [(Opportunity.Change, String, Plan)] = []
    for grid in grids {
        guard let best = grid.best?.startAges, plan.spouses.indices.contains(grid.spouse),
              best != plan.startAges(ofSpouse: grid.spouse) else { continue }
        tries.append((.startAges(best, spouse: grid.spouse),
                      "Start \(plan.spouses[grid.spouse].name)'s CPP at \(best.cpp) and OAS at \(best.oas)",
                      plan.withStartAges(best, forSpouse: grid.spouse)))
    }
    if !plan.withdrawalOverrides.isEmpty {
        tries.append((.optimizerWithdrawals, "", plan.withoutWithdrawalOverrides))
    }
    guard !tries.isEmpty else { return [] }

    let plans = [plan] + tries.map(\.2)
    let results = Slots<Projection>(count: plans.count)
    DispatchQueue.concurrentPerform(iterations: plans.count) { i in
        results.set(i, Optimizer.project(Optimizer.Context(plans[i], rules: rules), goal: goal))
    }
    let projections = results.values
    let base = projections[0]

    let found = zip(tries, projections.dropFirst()).compactMap { attempt, alt -> Opportunity? in
        guard Optimizer.isBetter(alt, than: base, for: goal) else { return nil }
        let (change, title, changed) = attempt
        let measure = Opportunities.measure(alt, base, goal: goal)
        let today = Opportunities.effect(alt.valued(in: .today), base.valued(in: .today), measure)
        let future = Opportunities.effect(alt, base, measure)
        guard today > 0, future > 0 else { return nil }
        return Opportunity(change: change,
                           title: change == .optimizerWithdrawals
                               ? "Clear your withdrawal overrides and use \u{201C}\(alt.strategy.name)\u{201D}" : title,
                           plan: changed, measure: measure, today: today, future: future)
    }
    return found.sorted { a, b in
        // Funding the spending first, as the optimizer ranks it; then the larger effect.
        if (a.measure == .shortfall) != (b.measure == .shortfall) { return a.measure == .shortfall }
        return a.today > b.today
    }
}

enum Opportunities {
    /// What decided that `alt` beats `base`, in the order `Optimizer.isBetter` checks.
    static func measure(_ alt: Projection, _ base: Projection, goal: OptimizationGoal) -> Opportunity.Measure {
        if goal == .highestSpending, let fa = alt.fundedPercent, let fb = base.fundedPercent,
           abs(fa - fb) > Optimizer.percentTolerance {
            return .yearlySpending
        }
        if abs(alt.totalShortfall - base.totalShortfall) > Optimizer.dollarTolerance { return .shortfall }
        switch goal {
        case .largestEstate, .highestSpending: return .estate
        case .leastLifetimeTax: return .lifetimeTax
        }
    }

    /// The gain from `base` to `alt` in `measure`, in the dollars both are valued in.
    static func effect(_ alt: Projection, _ base: Projection, _ measure: Opportunity.Measure) -> Double {
        switch measure {
        case .estate: alt.afterTaxEstate - base.afterTaxEstate
        case .lifetimeTax: base.lifetimeTaxWithFinalReturn - alt.lifetimeTaxWithFinalReturn
        case .shortfall: base.totalShortfall - alt.totalShortfall
        case .yearlySpending:
            ((alt.fundedPercent ?? 0) - (base.fundedPercent ?? 0)) * (base.years.first { $0.target > 0 }?.target ?? 0)
        }
    }
}
