/// A combined federal and provincial marginal rate and the range of taxable income it applies to.
public struct MarginalRate: Sendable, Equatable, Hashable {
    /// The lowest taxable income in the range.
    public var from: Double
    /// Where the next range starts, or nil for the top rate.
    public var to: Double?
    /// The tax on one more dollar of income in this range, e.g. 0.2965 for 29.65%.
    public var rate: Double
}

/// The combined marginal rates for a working-age Spouse in `year`, one for each range between the
/// federal and provincial bracket thresholds, for Alex to pick each Spouse's rate from. Each rate is
/// measured in the middle of its range, so it includes the surtax, Health Premium or tax reduction there.
/// The province is the one `rules` are applied to (`Rules.applying(_:)`).
public func marginalRates(in year: Int, rules: Rules, inflationRate: Double) -> [MarginalRate] {
    let indexed = rules.indexed(to: year, inflationRate: inflationRate)
    let thresholds = Set([0] + indexed.federal.brackets.map(\.threshold.value) + indexed.provincialThresholds)
        .sorted()
    func tax(_ amount: Double) -> Double {
        incomeTax(on: TaxableIncome(amount: amount, age: 50), in: year, rules: rules, inflationRate: inflationRate).total
    }
    var rates: [MarginalRate] = []
    for (i, from) in thresholds.enumerated() {
        let to = i + 1 < thresholds.count ? thresholds[i + 1] : nil
        let sample = to.map { (from + $0) / 2 } ?? from + 100_000
        let rate = ((tax(sample + 100) - tax(sample)) / 100 * 10_000).rounded() / 10_000
        if let last = rates.last, last.rate == rate {
            rates[rates.count - 1].to = to
        } else {
            rates.append(MarginalRate(from: from, to: to, rate: rate))
        }
    }
    return rates
}

extension Plan {
    /// Whether a Spouse's Marginal Rate is one of another Province's rates and not this one's, as it is after the
    /// Province changes. A rate in neither was typed on purpose or comes from an earlier year.
    public func hasMarginalRateFromAnotherProvince(rules: Rules) -> Bool {
        let picked = Set(contributionRoom.compactMap(\.marginalRate))
        guard !picked.isEmpty else { return false }
        func rates(_ province: Province) -> Set<Double> {
            Set(marginalRates(in: startYear, rules: rules.applying(province), inflationRate: inflationRate).map(\.rate))
        }
        let strangers = picked.subtracting(rates(province))
        return Province.allCases.contains { $0 != province && !strangers.isDisjoint(with: rates($0)) }
    }
}
