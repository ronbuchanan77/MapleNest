import Foundation

/// Many runs of the Projection with randomly varied yearly returns, from a fixed seed so results repeat.
public struct StressTest: Sendable, Equatable {
    /// The seed the app uses, so the same plan always gives the same Stress Test.
    public static let defaultSeed: UInt64 = 2026
    /// The number of runs the app uses.
    public static let defaultRuns = 1_000
    /// The percentiles of net worth each year holds, lowest first.
    public static let percentiles = [0.10, 0.25, 0.50, 0.75, 0.90]

    public var runs: Int
    /// The share of runs in which every year's spending target is funded to the Plan End Age.
    /// Nil without Spending Phases, because there is nothing to fund.
    public var successRate: Double?
    /// Net worth percentiles for each year of the Projection, for the fan chart.
    public var years: [StressTestYear]
    /// The plan's Inflation Rate, kept so the bands can be read in today's dollars.
    public var inflationRate: Double

    /// The bands in today's or future (nominal) dollars. A view setting, not an engine input.
    public func valued(in dollars: Dollars) -> StressTest {
        guard dollars == .today, let startYear = years.first?.year else { return self }
        var copy = self
        for i in copy.years.indices {
            let factor = pow(1 + inflationRate, Double(copy.years[i].year - startYear))
            copy.years[i].netWorth = copy.years[i].netWorth.map { $0 / factor }
        }
        return copy
    }
}

/// One year of the Stress Test's fan chart.
public struct StressTestYear: Sendable, Equatable, Identifiable {
    public var year: Int
    /// Each Spouse's age in this year, in the plan's Spouse order.
    public var ages: [Int]
    /// Net worth at each of `StressTest.percentiles`, lowest first.
    public var netWorth: [Double]

    public var id: Int { year }
    public var p10: Double { netWorth[0] }
    public var p25: Double { netWorth[1] }
    /// The typical (median) run.
    public var median: Double { netWorth[2] }
    public var p75: Double { netWorth[3] }
    public var p90: Double { netWorth[4] }
}

/// Runs the plan `runs` times. Each year every Account but Cash, which has no market risk, earns its Expected Return plus the same
/// market swing, drawn from a normal distribution with the plan's volatility as its standard
/// deviation, so Accounts rise and fall together. The Withdrawal Strategy and every other input
/// stay as in the Projection; pass its `spendingScale` for spending the goal raised. Run `n` draws from its own stream of `seed`, so the result does not
/// depend on the order runs finish in. The Home grows at its own rate in every run, and each run's net
/// worth (the fan chart) includes it less any Mortgage.
public func stressTest(_ plan: Plan, rules: Rules, strategy: WithdrawalStrategy = .nonRegisteredFirst,
                       spendingScale: Double = 1,
                       runs: Int = StressTest.defaultRuns, seed: UInt64 = StressTest.defaultSeed) -> StressTest {
    let endYear = plan.spouses.map(\.planEndYear).max() ?? plan.startYear
    let rules = rules.applying(plan.province)
    let yearRules = (plan.startYear...endYear).map { rules.indexed(to: $0, inflationRate: plan.inflationRate) }
    let results = UnsafeResults(count: runs)
    DispatchQueue.concurrentPerform(iterations: runs) { run in
        var random = SplitMix64(seed: seed &+ UInt64(run) &* 0x9E37_79B9_7F4A_7C15)
        let returns = yearRules.indices.map { _ in
            let swing = plan.volatility * random.nextNormal()
            // A year can lose everything but never more.
            return plan.accounts.map { max(-1, $0.expectedReturn + ($0.type == .cash ? 0 : swing)) }
        }
        let years = projectYears(plan, rules: rules, yearRules: yearRules, spendingScale: spendingScale, strategy: strategy,
                                returns: returns)
        results.set(run, RunResult(netWorth: years.map(\.netWorth), funded: years.allSatisfy(\.isFunded),
                                   hasTarget: years.contains { $0.target > 0 }))
    }
    let all = results.values
    let ages = yearRules.indices.map { y in plan.spouses.map { $0.age(in: plan.startYear + y) } }
    let years = yearRules.indices.map { y in
        let sorted = all.map { $0.netWorth[y] }.sorted()
        return StressTestYear(year: plan.startYear + y, ages: ages[y],
                              netWorth: StressTest.percentiles.map { percentile($0, of: sorted) })
    }
    let hasTarget = all.first?.hasTarget ?? false
    let successRate = hasTarget && runs > 0 ? Double(all.filter(\.funded).count) / Double(runs) : nil
    return StressTest(runs: runs, successRate: successRate, years: years, inflationRate: plan.inflationRate)
}

/// The value `p` of the way through `sorted`, interpolating between neighbours.
private func percentile(_ p: Double, of sorted: [Double]) -> Double {
    guard let first = sorted.first else { return 0 }
    guard sorted.count > 1 else { return first }
    let position = p * Double(sorted.count - 1)
    let below = Int(position.rounded(.down))
    let above = min(below + 1, sorted.count - 1)
    return sorted[below] + (sorted[above] - sorted[below]) * (position - Double(below))
}

private struct RunResult {
    var netWorth: [Double]
    var funded: Bool
    var hasTarget: Bool
}

/// Each run writes only its own slot, so the runs can fill it in parallel.
private final class UnsafeResults: @unchecked Sendable {
    private var slots: [RunResult?]
    private let lock = NSLock()

    init(count: Int) { slots = Array(repeating: nil, count: count) }

    func set(_ index: Int, _ value: RunResult) {
        lock.withLock { slots[index] = value }
    }

    var values: [RunResult] { slots.compactMap { $0 } }
}

/// A small, fast, seedable random number generator (SplitMix64), so runs repeat exactly on every Mac.
struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// A uniform value in (0, 1), never exactly 0.
    mutating func nextUnit() -> Double {
        (Double(next() >> 11) + 0.5) / Double(1 << 53)
    }

    /// A standard normal value (Box-Muller).
    mutating func nextNormal() -> Double {
        let u = nextUnit(), v = nextUnit()
        return (-2 * log(u)).squareRoot() * cos(2 * .pi * v)
    }
}
