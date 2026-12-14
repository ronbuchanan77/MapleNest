/// A combined federal and Ontario marginal rate and the range of taxable income it applies to.
public struct MarginalRate: Sendable, Equatable, Hashable {
    /// The lowest taxable income in the range.
    public var from: Double
    /// Where the next range starts, or nil for the top rate.
    public var to: Double?
    /// The tax on one more dollar of income in this range, e.g. 0.2965 for 29.65%.
    public var rate: Double
}

/// The combined marginal rates for a working-age Spouse in `year`, one for each range between the
/// federal and Ontario bracket thresholds, for Alex to pick each Spouse's rate from. Each rate is
/// measured in the middle of its range, so it includes the Ontario surtax and Health Premium there.
public func marginalRates(in year: Int, rules: Rules, inflationRate: Double) -> [MarginalRate] {
    let indexed = rules.indexed(to: year, inflationRate: inflationRate)
    let thresholds = Set([0] + indexed.federal.brackets.map(\.threshold.value) + indexed.ontario.brackets.map(\.threshold.value))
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
