/// The province the Household lives in. It sets the provincial income tax and the LIF rules; federal tax, CPP,
/// OAS and contribution limits are the same everywhere.
public enum Province: String, Sendable, CaseIterable, Codable {
    case ontario = "ON"
    case britishColumbia = "BC"

    public var name: String {
        switch self {
        case .ontario: "Ontario"
        case .britishColumbia: "British Columbia"
        }
    }

    /// The name of its income tax, for charts, tables and exports.
    public var taxLabel: String {
        switch self {
        case .ontario: "Ontario tax"
        case .britishColumbia: "BC tax"
        }
    }
}

/// British Columbia's income tax (Form BC428) and its LIF rules.
public struct BritishColumbiaRules: Sendable, Equatable, Codable {
    /// The last tax year BC leaves its indexed amounts at the rules file's values. Indexing resumes the year after.
    public var indexingPausedThrough: RuleValue
    public var brackets: [Bracket]
    public var creditRate: RuleValue
    public var basicPersonalAmount: RuleValue
    public var ageAmount: RuleValue
    public var ageAmountThreshold: RuleValue
    public var ageAmountReductionRate: RuleValue
    public var pensionIncomeAmount: RuleValue
    /// The BC tax reduction: this amount, less `taxReductionRate` of net income above `taxReductionThreshold`.
    public var taxReductionAmount: RuleValue
    public var taxReductionThreshold: RuleValue
    public var taxReductionRate: RuleValue
    /// A BC LIRA can become a LIF from this age.
    public var lifEarliestAge: RuleValue
    /// BC's LIF maximum by age at the start of the year; the last applies to every older age.
    public var lifMaximumFactors: [AgeFactor]

    /// Every value, for checking that each has a source.
    public var allValues: [RuleValue] {
        brackets.flatMap { [$0.threshold, $0.rate] }
            + [indexingPausedThrough, creditRate, basicPersonalAmount, ageAmount, ageAmountThreshold, ageAmountReductionRate,
               pensionIncomeAmount, taxReductionAmount, taxReductionThreshold, taxReductionRate, lifEarliestAge]
            + lifMaximumFactors.map(\.factor)
    }

    func mapValues(_ t: (RuleValue) -> RuleValue) -> BritishColumbiaRules {
        BritishColumbiaRules(
            indexingPausedThrough: t(indexingPausedThrough),
            brackets: brackets.map { $0.mapValues(t) },
            creditRate: t(creditRate),
            basicPersonalAmount: t(basicPersonalAmount),
            ageAmount: t(ageAmount),
            ageAmountThreshold: t(ageAmountThreshold),
            ageAmountReductionRate: t(ageAmountReductionRate),
            pensionIncomeAmount: t(pensionIncomeAmount),
            taxReductionAmount: t(taxReductionAmount),
            taxReductionThreshold: t(taxReductionThreshold),
            taxReductionRate: t(taxReductionRate),
            lifEarliestAge: t(lifEarliestAge),
            lifMaximumFactors: lifMaximumFactors.map { $0.mapValues(t) }
        )
    }
}

extension Rules {
    /// These rules for a Household in `province`: its income tax, and its LIF rules in `withdrawals`.
    /// Everything that takes a Plan does this itself; call it before asking about one income or the marginal rates.
    public func applying(_ province: Province) -> Rules {
        guard province != self.province else { return self }
        // The file's `withdrawals` are Ontario's, so the way back from BC would need them kept.
        precondition(self.province == .ontario, "Start from the rules file, not from another province's rules")
        var copy = self
        copy.province = province
        copy.withdrawals.lifEarliestAge = britishColumbia.lifEarliestAge
        copy.withdrawals.lifMaximumFactors = britishColumbia.lifMaximumFactors
        return copy
    }

    /// The incomes at which the provincial marginal rate changes.
    var provincialThresholds: [Double] {
        switch province {
        case .ontario:
            return ontario.brackets.map(\.threshold.value)
        case .britishColumbia:
            // The tax reduction adds its rate to every dollar between where it starts to shrink and where it is gone.
            // Below that no BC tax is due, so the first rate starts with federal tax.
            let b = britishColumbia
            let start = b.taxReductionThreshold.value
            return b.brackets.map(\.threshold.value)
                + [federal.basicPersonalAmountMaximum.value, start, start + b.taxReductionAmount.value / b.taxReductionRate.value]
        }
    }
}
