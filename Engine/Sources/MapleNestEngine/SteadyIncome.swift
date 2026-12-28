import Foundation

/// The search for the taxable income `WithdrawalStrategy.steadyIncome` should hold each Spouse at. Every
/// Optimization Goal has its own best level, so each goal gets its own search. Internal to the engine.
///
/// It tries a spread of levels, then the levels between every pair of neighbours where either comes close
/// to the best: results can peak between two levels that are not the best themselves, because a year's
/// tax jumps where credits and benefits run out. Levels are in today's dollars.
enum SteadyIncome {
    /// The first pass: close together where most Households land, further apart above.
    static let levels: [Double] = stride(from: 10_000.0, through: 100_000, by: 5_000) + [120_000, 150_000, 200_000, 250_000]

    /// How close to the best a first-pass level must come for the levels beside it to be tried.
    static let closeEnough = 0.02

    /// The levels to try next: four in each gap that has a level in `close` at either end, which is
    /// $1,000 apart below $100,000.
    static func between(_ close: Set<Double>) -> [Double] {
        zip(levels, levels.dropFirst()).filter { close.contains($0) || close.contains($1) }.flatMap { low, high in
            (1...4).map { low + (high - low) * Double($0) / 5 }
        }
    }

    /// The steady-income Projection that best meets each of `goals`, at the planned spending. The
    /// Funded Percent is filled in for every goal when `withFundedPercent` is true, and always for the
    /// highest-spending goal, which is ranked by it.
    static func best(for goals: [OptimizationGoal], _ context: Optimizer.Context,
                     withFundedPercent: Bool) -> [OptimizationGoal: Projection] {
        let first = evaluate(levels, context)
        var found: [OptimizationGoal: Projection] = [:]
        for goal in goals {
            var winner: Projection
            if goal == .highestSpending {
                winner = mostSpending(first, context)
            } else {
                winner = Optimizer.best(of: first, for: goal)
                let close = first.filter { isClose($0, to: winner, for: goal) }.map(level(of:))
                winner = Optimizer.best(of: [winner] + evaluate(between(Set(close)), context), for: goal)
                if withFundedPercent {
                    winner.fundedPercent = FundedPercent.search(context, strategy: winner.strategy, planned: winner.years)
                }
            }
            found[goal] = winner
        }
        return found
    }

    /// The level that supports the most spending. A Funded Percent search for every level would be slow, so
    /// all of them are tried at once at ever higher spending, and a level drops out when it falls short.
    private static func mostSpending(_ first: [Projection], _ context: Optimizer.Context) -> Projection {
        /// The levels still funded at the highest spending any of them supports, looking up from `low` in
        /// steps that start at `step`, and that spending.
        func climb(_ levels: [Projection], from low: Double, step: Double) -> (levels: [Projection], spending: Double) {
            var left = levels, low = low, high = FundedPercent.ceiling, step = step
            func anyFunded(at scale: Double) -> Bool {
                let funded = Slots<Bool>(count: left.count)
                DispatchQueue.concurrentPerform(iterations: left.count) { [left] i in
                    funded.set(i, FundedPercent.isFunded(context, strategy: left[i].strategy, at: scale))
                }
                let passed = zip(left, funded.values).filter(\.1).map(\.0)
                if !passed.isEmpty { left = passed }
                return !passed.isEmpty
            }
            while low < FundedPercent.ceiling {
                let next = min(FundedPercent.ceiling, low + step)
                guard anyFunded(at: next) else { high = next; break }
                low = next
                step *= 2
            }
            while high - low > Optimizer.percentTolerance {
                let middle = (low + high) / 2
                if anyFunded(at: middle) { low = middle } else { high = middle }
            }
            return (left, low)
        }
        // Levels that support the same spending are told apart by what they leave.
        let funded = first.filter { $0.years.allSatisfy(\.isFunded) }
        var (left, spending) = funded.isEmpty ? climb(first, from: 0, step: 0.5) : climb(funded, from: 1, step: 0.1)
        var winner = Optimizer.best(of: left, for: .largestEstate)
        (left, spending) = climb([winner] + evaluate(between([level(of: winner)]), context), from: spending, step: 0.005)
        winner = Optimizer.best(of: left, for: .largestEstate)
        // Nil without spending to fund, as in a Funded Percent search.
        winner.fundedPercent = winner.years.contains { $0.target > 0 } ? spending : nil
        return winner
    }

    private static func isClose(_ a: Projection, to best: Projection, for goal: OptimizationGoal) -> Bool {
        let a = a.valued(in: .today), best = best.valued(in: .today)
        // A Shortfall outranks the goal, so its size is what has to be close.
        guard best.totalShortfall < Optimizer.dollarTolerance else {
            return a.totalShortfall <= best.totalShortfall * (1 + closeEnough)
        }
        guard a.totalShortfall < Optimizer.dollarTolerance else { return false }
        return goal == .leastLifetimeTax
            ? a.lifetimeTaxWithFinalReturn <= best.lifetimeTaxWithFinalReturn * (1 + closeEnough)
            : a.afterTaxEstate >= best.afterTaxEstate * (1 - closeEnough)
    }

    private static func level(of projection: Projection) -> Double {
        if case .steadyIncome(let level) = projection.strategy { level } else { 0 }
    }

    private static func evaluate(_ levels: [Double], _ context: Optimizer.Context) -> [Projection] {
        Optimizer.evaluateAll(levels.map { .steadyIncome($0) }, context, withFundedPercent: false)
    }
}
