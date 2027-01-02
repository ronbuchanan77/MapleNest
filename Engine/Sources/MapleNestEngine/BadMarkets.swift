import Foundation

/// A bad stretch of market returns that starts the year spending does.
public enum BadMarket: Sendable, Hashable, CaseIterable, Identifiable {
    /// The US markets that followed the start of the given year, in order.
    case from1929, from1966, from1973, from2000, from2008
    /// Stocks lose `crashDrop` in the first year, while bonds earn nothing, and never bounce back: returns are
    /// normal from then on.
    case earlyCrash
    /// `lostYears` years of no growth at all, then normal returns.
    case lostDecade

    public static let crashDrop = 0.40
    public static let lostYears = 10

    public var id: Self { self }

    /// The first year of market history replayed, or nil for a made-up market.
    public var firstYear: Int? {
        switch self {
        case .from1929: 1929
        case .from1966: 1966
        case .from1973: 1973
        case .from2000: 2000
        case .from2008: 2008
        case .earlyCrash, .lostDecade: nil
        }
    }

    /// The return in the year `index` years after spending starts for a portfolio with `stockShare` in stocks
    /// and the rest in bonds, rebalanced every year, or nil once the bad stretch is over (or history runs out).
    ///
    /// Replayed years keep their return after inflation and swap in the plan's own `inflationRate`, since every
    /// other amount in the plan grows by that rate.
    func portfolioReturn(year index: Int, stockShare: Double, inflationRate: Double) -> Double? {
        if let firstYear {
            let i = firstYear + index - MarketYear.history[0].year
            guard MarketYear.history.indices.contains(i) else { return nil }
            let market = MarketYear.history[i]
            let blended = stockShare * market.stocks + (1 - stockShare) * market.bonds
            return (1 + blended) / (1 + market.inflation) * (1 + inflationRate) - 1
        }
        if self == .earlyCrash { return index == 0 ? -stockShare * Self.crashDrop : nil }
        return index < Self.lostYears ? 0 : nil
    }
}

/// How the plan fares in one Bad Market.
public struct BadMarketResult: Sendable, Equatable, Identifiable {
    public var market: BadMarket
    /// The first year spending is not fully funded, or nil if it always is.
    public var firstShortYear: Int?
    /// The Reference Spouse's age in `firstShortYear`.
    public var firstShortAge: Int?
    /// Net worth in each year of the Projection.
    public var years: [BadMarketYear]
    /// True when every Account is empty at the end of the plan, so the net worth left is only the Home.
    public var endsWithOnlyHome: Bool
    public var inflationRate: Double

    public var id: BadMarket { market }
    public var isFunded: Bool { firstShortYear == nil }

    /// Net worth in today's or future (nominal) dollars. A view setting, not an engine input.
    public func valued(in dollars: Dollars) -> BadMarketResult {
        guard dollars == .today, let startYear = years.first?.year else { return self }
        var copy = self
        for i in copy.years.indices {
            copy.years[i].netWorth /= pow(1 + inflationRate, Double(copy.years[i].year - startYear))
        }
        return copy
    }
}

extension [BadMarketResult] {
    /// The market hardest on the plan: the first to leave spending short, or if none does, the one that ends
    /// with the least.
    public var worst: BadMarketResult? {
        self.min {
            let (a, b) = ($0.firstShortYear ?? .max, $1.firstShortYear ?? .max)
            return a == b ? ($0.years.last?.netWorth ?? 0) < ($1.years.last?.netWorth ?? 0) : a < b
        }
    }
}

public struct BadMarketYear: Sendable, Equatable, Identifiable {
    public var year: Int
    /// The Reference Spouse's age in this year.
    public var age: Int
    public var netWorth: Double

    public var id: Int { year }
}

/// Runs the plan once through each Bad Market. Every Account but Cash, which has no market risk, earns the
/// market's return for the plan's Stock Share during the bad stretch, and its Expected Return before and
/// after. The Withdrawal Strategy and every other input stay as in the Projection, like the Stress Test.
public func badMarkets(_ plan: Plan, rules: Rules, strategy: WithdrawalStrategy = .nonRegisteredFirst,
                       spendingScale: Double = 1) -> [BadMarketResult] {
    let endYear = plan.spouses.map(\.planEndYear).max() ?? plan.startYear
    let rules = rules.applying(plan.province)
    let yearRules = (plan.startYear...endYear).map { rules.indexed(to: $0, inflationRate: plan.inflationRate) }
    // The Snapshot year has already happened, so the earliest a market can turn bad is the year after.
    let firstBadYear = max(plan.firstSpendingYear, plan.startYear + 1)
    return BadMarket.allCases.map { market in
        let returns = yearRules.indices.map { y in
            let index = plan.startYear + y - firstBadYear
            let bad = index < 0 ? nil : market.portfolioReturn(year: index, stockShare: plan.stockShare,
                                                               inflationRate: plan.inflationRate)
            return plan.accounts.map { $0.type == .cash ? $0.expectedReturn : bad ?? $0.expectedReturn }
        }
        let years = projectYears(plan, rules: rules, yearRules: yearRules, spendingScale: spendingScale,
                                 strategy: strategy, returns: returns)
        let short = years.first { !$0.isFunded }
        return BadMarketResult(market: market, firstShortYear: short?.year, firstShortAge: short?.ages.first,
                               years: years.map { BadMarketYear(year: $0.year, age: $0.ages.first ?? 0, netWorth: $0.netWorth) },
                               endsWithOnlyHome: years.last?.hasOnlyHome ?? false,
                               inflationRate: plan.inflationRate)
    }
}
