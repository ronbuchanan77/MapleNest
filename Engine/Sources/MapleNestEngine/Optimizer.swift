import Foundation

/// Every candidate Withdrawal Strategy projected on one plan, ranked by each Optimization Goal, so the
/// results of all three goals can be shown side by side.
public struct Optimization: Sendable, Equatable {
    /// One Projection per candidate, in `WithdrawalStrategy.candidates(for:)` order, each with its Funded Percent.
    public var projections: [Projection]

    /// The Projection of the strategy that best meets `goal`.
    public func best(for goal: OptimizationGoal) -> Projection {
        Optimizer.best(of: projections, for: goal)
    }

    /// Why the three goals show the same results, for the UI; nil when they pick different strategies.
    /// `plan` is the plan these Projections were made from.
    public func sameResultsNote(for plan: Plan) -> String? {
        let winners = Set(OptimizationGoal.allCases.map { best(for: $0).strategy })
        guard winners.count == 1, let winner = winners.first else { return nil }
        guard projections.allSatisfy({ Optimizer.tie($0, projections[0]) }) else {
            return "\(winner.name) does best on all three goals, so the three cards show the same figures and switching goals changes nothing. The table below shows how the other strategies compare."
        }
        let reason = plan.withdrawalOverrides.isEmpty
            ? "the plan leaves them no choice that changes the result, for example when there is only one kind of account to draw on, or nothing to draw"
            : "your Withdrawal Overrides below decide what is drawn. Clear them to compare the strategies"
        return "Every strategy gives the same results, because \(reason)."
    }
}

/// Projects `plan` with every candidate Withdrawal Strategy. Candidates run in parallel. Costs a
/// Funded Percent search per candidate, so the app runs it off the main thread.
public func optimize(_ plan: Plan, rules: Rules) -> Optimization {
    let context = Optimizer.Context(plan, rules: rules)
    return Optimization(projections: Optimizer.evaluateAll(context, withFundedPercent: true))
}

extension Projection {
    /// Every year's tax for both Spouses plus the tax on the final return: what the least-lifetime-tax
    /// goal minimizes. In whichever dollars the Projection is valued in.
    public var lifetimeTaxWithFinalReturn: Double { lifetimeTotals(for: nil).tax + estateTax }
}

/// The optimizer behind `project(plan, rules:, goal:)`. Internal to the engine; a smarter search can
/// replace the candidate family here without changing the seam.
///
/// A strategy that funds every Spending Phase and Spending Goal (a smaller total Shortfall) always
/// beats one that does not. Among those, the goal decides:
/// - largest estate: the highest after-tax estate at the end of the plan;
/// - least lifetime tax: the lowest tax over every year plus the final return, in today's dollars;
/// - highest spending: the highest Funded Percent (uniform scaling of every Spending Phase).
/// When two strategies are within a dollar (or a tenth of a percent) the earlier candidate wins.
enum Optimizer {
    /// Differences smaller than these are ties.
    static let dollarTolerance = 1.0
    static let percentTolerance = 0.0005

    /// The plan with its rules indexed to every year, worked out once for all candidates.
    struct Context: Sendable {
        let plan: Plan
        let rules: Rules
        let yearRules: [Rules]
        let endYear: Int

        init(_ plan: Plan, rules: Rules) {
            self.plan = plan
            self.rules = rules
            endYear = plan.spouses.map(\.planEndYear).max() ?? plan.startYear
            yearRules = (plan.startYear...endYear).map { rules.indexed(to: $0, inflationRate: plan.inflationRate) }
        }
    }

    /// The Projection with the strategy that best meets `goal`. The Funded Percent search runs for every
    /// candidate only when the goal needs it, otherwise just for the winner.
    static func project(_ context: Context, goal: OptimizationGoal) -> Projection {
        let needsFunded = goal == .highestSpending
        var winner = best(of: evaluateAll(context, withFundedPercent: needsFunded), for: goal)
        if !needsFunded {
            winner.fundedPercent = FundedPercent.search(context, strategy: winner.strategy, planned: winner.years)
        }
        return winner
    }

    static func evaluateAll(_ context: Context, withFundedPercent: Bool) -> [Projection] {
        let candidates = WithdrawalStrategy.candidates(for: context.plan)
        let results = Slots<Projection>(count: candidates.count)
        DispatchQueue.concurrentPerform(iterations: candidates.count) { i in
            results.set(i, evaluate(context, strategy: candidates[i], withFundedPercent: withFundedPercent))
        }
        return results.values
    }

    static func evaluate(_ context: Context, strategy: WithdrawalStrategy, withFundedPercent: Bool) -> Projection {
        let plan = context.plan
        let years = projectYears(plan, rules: context.rules, yearRules: context.yearRules, spendingScale: 1,
                                 strategy: strategy)
        return Projection(
            years: years, inflationRate: plan.inflationRate,
            fundedPercent: withFundedPercent ? FundedPercent.search(context, strategy: strategy, planned: years) : nil,
            estateTax: Estate.finalTax(years, plan: plan, rules: context.yearRules[context.yearRules.count - 1]),
            legacyTarget: plan.legacyTarget.map { $0 * pow(1 + plan.inflationRate, Double(context.endYear - plan.startYear)) },
            strategy: strategy
        )
    }

    static func best(of projections: [Projection], for goal: OptimizationGoal) -> Projection {
        projections.dropFirst().reduce(projections[0]) { best, next in isBetter(next, than: best, for: goal) ? next : best }
    }

    /// Whether no goal can tell `a` and `b` apart.
    static func tie(_ a: Projection, _ b: Projection) -> Bool {
        OptimizationGoal.allCases.allSatisfy { !isBetter(a, than: b, for: $0) && !isBetter(b, than: a, for: $0) }
    }

    /// Whether `a` meets `goal` better than `b` by more than the tolerances.
    /// Shortfall, estate and tax are compared in today's dollars, so a dollar of tax at 90 weighs the
    /// same as a dollar at 60 once inflation is taken out, as the app shows them.
    static func isBetter(_ a: Projection, than b: Projection, for goal: OptimizationGoal) -> Bool {
        let a = a.valued(in: .today), b = b.valued(in: .today)
        if goal == .highestSpending, let fa = a.fundedPercent, let fb = b.fundedPercent,
           abs(fa - fb) > percentTolerance {
            return fa > fb
        }
        if abs(a.totalShortfall - b.totalShortfall) > dollarTolerance { return a.totalShortfall < b.totalShortfall }
        switch goal {
        case .largestEstate, .highestSpending:
            // Equal spending power: the larger estate breaks the tie.
            return a.afterTaxEstate - b.afterTaxEstate > dollarTolerance
        case .leastLifetimeTax:
            return b.lifetimeTaxWithFinalReturn - a.lifetimeTaxWithFinalReturn > dollarTolerance
        }
    }
}

/// Each candidate writes only its own slot, so they can fill it in parallel.
final class Slots<Value: Sendable>: @unchecked Sendable {
    private var slots: [Value?]
    private let lock = NSLock()

    init(count: Int) { slots = Array(repeating: nil, count: count) }

    func set(_ index: Int, _ value: Value) {
        lock.withLock { slots[index] = value }
    }

    var values: [Value] { slots.compactMap { $0 } }
}
