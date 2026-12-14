import Foundation

/// An optional pension for a Spouse, typed in because InvestmentTracker cannot see it.
public struct WorkplacePension: Sendable, Equatable, Codable {
    /// Yearly pension before tax. In today's dollars if it is indexed to inflation, otherwise the fixed
    /// dollar amount it will pay.
    public var yearlyAmount: Double
    /// The Spouse's age when it starts.
    public var startAge: Int
    /// Whether payments rise with the Inflation Rate.
    public var indexed: Bool
    /// Set when the pension starts at a retirement: `startAge` then follows it.
    public var startRetirement: RetirementLink?

    public init(yearlyAmount: Double, startAge: Int, indexed: Bool = true) {
        self.yearlyAmount = yearlyAmount
        self.startAge = startAge
        self.indexed = indexed
    }
}

extension Spouse {
    /// Yearly CPP once it starts, in today's dollars: the CPP Estimate less 0.6% for each month before
    /// 65 or plus 0.7% for each month after (rates from the rules file).
    public func yearlyCPP(rules: BenefitRules) -> Double {
        let start = Benefits.clamp(cppStartAge, rules.cppEarliestStartAge, rules.cppLatestStartAge)
        let months = Double((start - 65) * 12)
        let adjustment = months < 0
            ? 1 + months * rules.cppEarlyReductionPerMonth.value
            : 1 + months * rules.cppLateIncreasePerMonth.value
        return cppEstimate * adjustment
    }

    /// Yearly OAS from its start age until 75, in the rules' dollars: the maximum times the residence
    /// share (none under the minimum), plus 0.6% for each month it starts after 65.
    public func yearlyOAS(rules: BenefitRules) -> Double {
        let start = Benefits.clamp(oasStartAge, rules.oasEarliestStartAge, rules.oasLatestStartAge)
        let residence = Double(oasResidenceYears)
        guard residence >= rules.oasMinimumResidenceYears.value else { return 0 }
        let residenceShare = min(1, residence / rules.oasFullResidenceYears.value)
        let deferral = 1 + Double((start - 65) * 12) * rules.oasDeferralIncreasePerMonth.value
        return rules.oasMaximumAt65.value * residenceShare * deferral
    }
}

/// How the engine turns a Spouse's benefit inputs into yearly amounts. Internal to the engine.
///
/// Each benefit starts the month after the Spouse's birthday in the year they reach its start age,
/// so that year gets the remaining months; later years get all twelve.
enum Benefits {
    /// CPP in nominal dollars: the CPP Estimate (today's dollars, at 65) adjusted for the start age,
    /// then grown by the Inflation Rate since the Snapshot year.
    static func cpp(for spouse: Spouse, in year: Int, plan: Plan, rules: BenefitRules) -> Double {
        let start = clamp(spouse.cppStartAge, rules.cppEarliestStartAge, rules.cppLatestStartAge)
        let inflation = pow(1 + plan.inflationRate, Double(year - plan.startYear))
        return spouse.yearlyCPP(rules: rules) * inflation * share(of: year, from: start, for: spouse)
    }

    /// OAS in nominal dollars: the indexed maximum, times the residence share, raised for a start
    /// after 65, and by 10% from the month after the 75th birthday. `rules` are indexed to `year`.
    static func oas(for spouse: Spouse, in year: Int, rules: BenefitRules) -> Double {
        let start = clamp(spouse.oasStartAge, rules.oasEarliestStartAge, rules.oasLatestStartAge)
        let at75 = 1 + rules.oasIncreaseAt75.value * share(of: year, from: 75, for: spouse)
        return spouse.yearlyOAS(rules: rules) * at75 * share(of: year, from: start, for: spouse)
    }

    /// The Workplace Pension in nominal dollars.
    static func workplacePension(for spouse: Spouse, in year: Int, plan: Plan) -> Double {
        guard let pension = spouse.workplacePension else { return 0 }
        let inflation = pension.indexed ? pow(1 + plan.inflationRate, Double(year - plan.startYear)) : 1
        return pension.yearlyAmount * inflation * share(of: year, from: pension.startAge, for: spouse)
    }

    /// The share of `year` a benefit starting at `age` pays: none before, the months after the
    /// birthday in the year that age is reached, and all of every later year.
    static func share(of year: Int, from age: Int, for spouse: Spouse) -> Double {
        let startYear = spouse.birthYear + age
        if year < startYear { return 0 }
        if year > startYear { return 1 }
        return Double(12 - spouse.birthDate.month) / 12
    }

    static func clamp(_ age: Int, _ low: RuleValue, _ high: RuleValue) -> Int {
        min(max(age, Int(low.value)), Int(high.value))
    }
}
