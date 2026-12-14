/// The headline numbers a Scenario is compared on, and each one's change against the baseline.

/// One headline number, and which way is better.
public enum HeadlineMeasure: String, Sendable, CaseIterable {
    case fundedPercent, successRate, estate, lifetimeTax, yearsShort

    /// True when a larger value is better for the Household.
    public var higherIsBetter: Bool {
        switch self {
        case .fundedPercent, .successRate, .estate: true
        case .lifetimeTax, .yearsShort: false
        }
    }

    /// Changes smaller than this count as the same: a tenth of a percent, a dollar, or no years.
    var tolerance: Double {
        switch self {
        case .fundedPercent, .successRate: 0.0005
        case .estate, .lifetimeTax: 0.5
        case .yearsShort: 0
        }
    }
}

/// A plan's headline numbers, in the dollars of the Projection they came from. A number is nil until
/// the engine calculates it (the Success Rate needs the Stress Test).
public struct HeadlineNumbers: Sendable, Equatable {
    public var fundedPercent: Double?
    public var successRate: Double?
    /// What is left at the end of the plan after the final return: the after-tax estate.
    public var estate: Double?
    /// Every year's tax for both Spouses, added up: the lifetime total on the Taxes view.
    public var lifetimeTax: Double?
    /// The years with a Shortfall.
    public var yearsShort: Int

    public init(fundedPercent: Double?, successRate: Double?, estate: Double?, lifetimeTax: Double?, yearsShort: Int) {
        self.fundedPercent = fundedPercent
        self.successRate = successRate
        self.estate = estate
        self.lifetimeTax = lifetimeTax
        self.yearsShort = yearsShort
    }

    /// The headline numbers read from a Projection. Pass the Stress Test's Success Rate once there is one.
    public init(_ projection: Projection, successRate: Double? = nil) {
        self.init(
            fundedPercent: projection.fundedPercent,
            successRate: successRate,
            estate: projection.afterTaxEstate,
            lifetimeTax: projection.lifetimeTotals(for: nil).tax,
            yearsShort: projection.yearsShort
        )
    }

    public subscript(measure: HeadlineMeasure) -> Double? {
        switch measure {
        case .fundedPercent: fundedPercent
        case .successRate: successRate
        case .estate: estate
        case .lifetimeTax: lifetimeTax
        case .yearsShort: Double(yearsShort)
        }
    }

    /// Each headline number against the baseline's, in `HeadlineMeasure` order.
    public func compared(with baseline: HeadlineNumbers) -> [HeadlineChange] {
        HeadlineMeasure.allCases.map { measure in
            HeadlineChange(measure: measure, value: self[measure], baseline: baseline[measure])
        }
    }
}

/// One headline number of a Scenario against the baseline.
public struct HeadlineChange: Sendable, Equatable {
    public enum Verdict: Sendable, Equatable {
        case favourable, unfavourable, same
        /// One side has no value yet, so there is nothing to compare.
        case notCompared
    }

    public var measure: HeadlineMeasure
    public var value: Double?
    public var baseline: Double?

    public init(measure: HeadlineMeasure, value: Double?, baseline: Double?) {
        self.measure = measure
        self.value = value
        self.baseline = baseline
    }

    /// The Scenario's value less the baseline's, or nil when either is missing.
    public var change: Double? {
        guard let value, let baseline else { return nil }
        return value - baseline
    }

    public var verdict: Verdict {
        guard let change else { return .notCompared }
        if abs(change) <= measure.tolerance { return .same }
        return (change > 0) == measure.higherIsBetter ? .favourable : .unfavourable
    }
}
