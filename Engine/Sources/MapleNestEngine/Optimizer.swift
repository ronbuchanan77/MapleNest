import Foundation

/// Every candidate Withdrawal Strategy projected on one plan, ranked by each Optimization Goal, so the
/// results of all three goals can be shown side by side.
public struct Optimization: Sendable, Equatable {
    /// One Projection per fixed strategy, in `WithdrawalStrategy.candidates(for:)` order, each with its Funded Percent.
    public var projections: [Projection]
    /// The steady-income Projection that best meets each goal, with its Funded Percent.
    public var steady: [OptimizationGoal: Projection]
    /// The highest-spending goal's candidates with spending raised to the most each supports, in the
    /// order of `ranked(for:)`: what that goal does with them.
    public var raised: [Projection]

    /// Every candidate as `goal` would use it.
    public func candidates(for goal: OptimizationGoal) -> [Projection] {
        goal == .highestSpending ? raised : ranked(for: goal)
    }

    /// The candidates `goal` chooses from, at the planned spending: the fixed strategies, then its steady income.
    func ranked(for goal: OptimizationGoal) -> [Projection] {
        projections + [steady[goal]].compactMap { $0 }
    }

    /// What the plan becomes under `goal`: the best strategy, with spending raised for the highest-spending goal.
    public func result(for goal: OptimizationGoal) -> Projection {
        let strategy = best(for: goal).strategy
        return candidates(for: goal).first { $0.strategy == strategy }!
    }

    /// The Projection of the strategy that best meets `goal`.
    public func best(for goal: OptimizationGoal) -> Projection {
        Optimizer.best(of: ranked(for: goal), for: goal)
    }

    /// Why the three goals show the same results, for the UI; nil when they pick different strategies.
    /// Also nil when Withdrawal Overrides are the reason (`everyStrategyTies`), which the app says itself.
    /// `plan` is the plan these Projections were made from.
    public func sameResultsNote(for plan: Plan) -> String? {
        let winners = Set(OptimizationGoal.allCases.map { best(for: $0).strategy })
        guard winners.count == 1, let winner = winners.first else { return nil }
        guard everyStrategyTies else { return "\(winner.name) is best for all three goals." }
        return plan.overriddenPhases.isEmpty ? "Every strategy gives the same results for this plan." : nil
    }

    /// Whether no goal can tell any two strategies apart, so choosing a goal changes nothing.
    public var everyStrategyTies: Bool {
        (projections + steady.values).allSatisfy { Optimizer.tie($0, projections[0]) }
    }
}

/// Projects `plan` with every fixed Withdrawal Strategy and searches for each goal's steady income. Candidates run in parallel. Costs a
/// Funded Percent search per candidate, so the app runs it off the main thread.
public func optimize(_ plan: Plan, rules: Rules) -> Optimization {
    let context = Optimizer.Context(plan, rules: rules)
    let projections = Optimizer.evaluateAll(WithdrawalStrategy.candidates(for: plan), context, withFundedPercent: true)
    var result = Optimization(projections: projections,
                              steady: SteadyIncome.best(for: OptimizationGoal.allCases, context, withFundedPercent: true),
                              raised: [])
    result.raised = result.ranked(for: .highestSpending).map { Optimizer.raised($0, context) }
    return result
}

extension Projection {
    /// Every year's tax for both Spouses plus the tax on the final return: what the least-lifetime-tax
    /// goal minimizes. In whichever dollars the Projection is valued in.
    public var lifetimeTaxWithFinalReturn: Double { lifetimeTotals(for: nil).tax + estateTax }
}

/// The optimizer behind `project(plan, rules:, goal:)`. Internal to the engine. It ranks the
/// fixed strategies and the steady income that best meets the goal (SteadyIncome.swift).
///
/// A strategy that funds every Spending Phase and Spending Goal (a smaller total Shortfall) always
/// beats one that does not. Among those, the goal decides:
/// - largest estate: the highest after-tax estate at the end of the plan;
/// - least lifetime tax: the lowest tax over every year plus the final return, in today's dollars;
/// - highest spending: the highest Funded Percent (uniform scaling of every Spending Phase). The plan
///   then spends that much, unless it would miss the Legacy Target.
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
            let rules = rules.applying(plan.province)
            self.plan = plan
            self.rules = rules
            endYear = plan.spouses.map(\.planEndYear).max() ?? plan.startYear
            yearRules = (plan.startYear...endYear).map { rules.indexed(to: $0, inflationRate: plan.inflationRate) }
        }
    }

    /// `winner` as `goal` uses it: with spending raised for the highest-spending goal, unchanged otherwise.
    static func meeting(_ goal: OptimizationGoal, _ winner: Projection, _ context: Context) -> Projection {
        goal == .highestSpending ? raised(winner, context) : winner
    }

    /// `planned` with spending raised to the most its strategy supports while still leaving the Legacy
    /// Target. Never lowers spending: a plan that falls short keeps its targets and shows the Shortfall.
    static func raised(_ planned: Projection, _ context: Context) -> Projection {
        guard let most = planned.fundedPercent, most > 1, planned.legacyTargetMet != false else { return planned }
        let at = { (scale: Double) in
            var projection = evaluate(context, strategy: planned.strategy, withFundedPercent: false, spendingScale: scale)
            projection.fundedPercent = most
            return projection
        }
        var best = at(most)
        guard best.legacyTargetMet == false else { return best }
        best = planned
        var low = 1.0, high = most
        while high - low > percentTolerance {
            let middle = at((low + high) / 2)
            if middle.legacyTargetMet == false { high = middle.spendingScale } else { (low, best) = (middle.spendingScale, middle) }
        }
        return best
    }

    /// The Projection with the strategy that best meets `goal`, at the planned spending, which is where
    /// strategies are ranked (see `meeting` for what the goal then does). The Funded Percent search runs for every
    /// candidate only when the goal needs it, otherwise just for the winner.
    static func project(_ context: Context, goal: OptimizationGoal) -> Projection {
        let needsFunded = goal == .highestSpending
        let fixed = evaluateAll(WithdrawalStrategy.candidates(for: context.plan), context, withFundedPercent: needsFunded)
        let steady = SteadyIncome.best(for: [goal], context, withFundedPercent: false)
        var winner = best(of: fixed + steady.values, for: goal)
        if !needsFunded {
            winner.fundedPercent = FundedPercent.search(context, strategy: winner.strategy, planned: winner.years)
        }
        return winner
    }

    static func evaluateAll(_ candidates: [WithdrawalStrategy], _ context: Context, withFundedPercent: Bool) -> [Projection] {
        let results = Slots<Projection>(count: candidates.count)
        DispatchQueue.concurrentPerform(iterations: candidates.count) { i in
            results.set(i, evaluate(context, strategy: candidates[i], withFundedPercent: withFundedPercent))
        }
        return results.values
    }

    static func evaluate(_ context: Context, strategy: WithdrawalStrategy, withFundedPercent: Bool,
                         spendingScale: Double = 1) -> Projection {
        let plan = context.plan
        let years = projectYears(plan, rules: context.rules, yearRules: context.yearRules, spendingScale: spendingScale,
                                 strategy: strategy)
        return Projection(
            years: years, inflationRate: plan.inflationRate,
            fundedPercent: withFundedPercent ? FundedPercent.search(context, strategy: strategy, planned: years) : nil,
            estateTax: Estate.finalTax(years, plan: plan, rules: context.yearRules[context.yearRules.count - 1]),
            legacyTarget: plan.legacyTarget.map { $0 * pow(1 + plan.inflationRate, Double(context.endYear - plan.startYear)) },
            strategy: strategy, spendingScale: spendingScale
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
