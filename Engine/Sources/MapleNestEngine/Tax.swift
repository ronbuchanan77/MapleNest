import Foundation

/// What one Spouse's tax for one year depends on. In retirement, net income and taxable income
/// are the same amount apart from the OAS recovery tax, which is deducted from both.
public struct TaxableIncome: Sendable, Equatable {
    /// Income for the year before the OAS recovery tax is deducted (net income before line 23500),
    /// after pension splitting and Spousal RRSP attribution.
    public var amount: Double
    /// The part of `amount` that qualifies for the pension income amount (for example RRIF income at 65 or over,
    /// or a Workplace Pension). The caller decides what qualifies.
    public var eligiblePensionIncome: Double
    /// The OAS pension included in `amount`: the most the OAS recovery tax can take back.
    public var oas: Double
    /// The Spouse's age at the end of the year; 65 or over earns the age amount.
    public var age: Int

    public init(amount: Double, eligiblePensionIncome: Double = 0, oas: Double = 0, age: Int) {
        self.amount = amount
        self.eligiblePensionIncome = eligiblePensionIncome
        self.oas = oas
        self.age = age
    }

    public static func none(age: Int) -> TaxableIncome { TaxableIncome(amount: 0, age: age) }
}

/// One Spouse's income tax for one year.
public struct TaxBreakdown: Sendable, Equatable {
    /// Net federal tax (Schedule 1).
    public var federal: Double
    /// Basic provincial tax after non-refundable credits, before surtax.
    public var provincialBasic: Double
    /// Ontario only.
    public var provincialSurtax: Double
    public var provincialTaxReduction: Double
    /// Ontario only.
    public var healthPremium: Double
    /// The OAS recovery tax (clawback): OAS repaid because net income is above the threshold.
    public var oasRecovery: Double = 0
    /// The part of federal and provincial tax caused by taxable capital gains on Non-registered withdrawals.
    /// Already inside `federal` and `provincial`; shown as its own tax line.
    public var capitalGains: Double = 0

    /// Provincial tax including Ontario's surtax and Health Premium, less the provincial tax reduction.
    public var provincial: Double { provincialBasic + provincialSurtax - provincialTaxReduction + healthPremium }
    /// Federal and provincial tax plus the OAS recovery tax.
    public var total: Double { federal + provincial + oasRecovery }

    public static let zero = TaxBreakdown(federal: 0, provincialBasic: 0, provincialSurtax: 0, provincialTaxReduction: 0, healthPremium: 0)

    func scaled(by factor: Double) -> TaxBreakdown {
        TaxBreakdown(
            federal: federal * factor,
            provincialBasic: provincialBasic * factor,
            provincialSurtax: provincialSurtax * factor,
            provincialTaxReduction: provincialTaxReduction * factor,
            healthPremium: healthPremium * factor,
            oasRecovery: oasRecovery * factor,
            capitalGains: capitalGains * factor
        )
    }
}

/// Federal and provincial tax for one Spouse in one year, in the province of `rules`. Years after the
/// rules file's tax year use its values indexed by the Inflation Rate.
public func incomeTax(on income: TaxableIncome, in year: Int, rules: Rules, inflationRate: Double) -> TaxBreakdown {
    incomeTax(on: income, indexedRules: rules.indexed(to: year, inflationRate: inflationRate))
}

/// Tax with rules already indexed to the year, so the Projection indexes once per year, not once per call.
///
/// The OAS recovery tax is 15% of income above the threshold, never more than the OAS received. It is
/// deducted (line 23500) before net income, credits, taxable income and the Health Premium are worked out.
func incomeTax(on gross: TaxableIncome, indexedRules rules: Rules) -> TaxBreakdown {
    let b = rules.benefits
    let oasRecovery = min(max(0, gross.oas), b.oasRecoveryRate.value * max(0, gross.amount - b.oasRecoveryThreshold.value))
    var income = gross
    income.amount -= oasRecovery
    var tax = TaxBreakdown.zero
    tax.federal = federalTax(income, rules.federal)
    tax.oasRecovery = oasRecovery
    switch rules.province {
    case .ontario:
        let o = rules.ontario
        tax.provincialBasic = ontarioBasicTax(income, o)
        tax.provincialSurtax = surtax(tax.provincialBasic, o.surtax)
        tax.provincialTaxReduction = ontarioTaxReduction(tax.provincialBasic + tax.provincialSurtax, o.taxReductionBasicAmount)
        tax.healthPremium = healthPremium(income.amount, o.healthPremium)
    case .britishColumbia:
        tax.provincialBasic = britishColumbiaBasicTax(income, rules.britishColumbia)
        tax.provincialTaxReduction = britishColumbiaTaxReduction(tax.provincialBasic, netIncome: income.amount, rules.britishColumbia)
    }
    return tax
}

private func federalTax(_ income: TaxableIncome, _ f: FederalRules) -> Double {
    let phaseOut = (income.amount - f.basicPersonalAmountPhaseOutStart.value)
        / (f.basicPersonalAmountPhaseOutEnd.value - f.basicPersonalAmountPhaseOutStart.value)
    let enhancement = f.basicPersonalAmountMaximum.value - f.basicPersonalAmountMinimum.value
    let basicPersonal = f.basicPersonalAmountMaximum.value - enhancement * min(1, max(0, phaseOut))
    let age = ageAmount(income, f.ageAmount, f.ageAmountThreshold, f.ageAmountReductionRate)
    let pension = min(f.pensionIncomeAmount.value, income.eligiblePensionIncome)
    let credits = (basicPersonal + age + pension) * f.creditRate.value
    return max(0, bracketTax(income.amount, f.brackets) - credits)
}

private func ontarioBasicTax(_ income: TaxableIncome, _ o: OntarioRules) -> Double {
    let age = ageAmount(income, o.ageAmount, o.ageAmountThreshold, o.ageAmountReductionRate)
    let pension = min(o.pensionIncomeAmount.value, income.eligiblePensionIncome)
    let credits = (o.basicPersonalAmount.value + age + pension) * o.creditRate.value
    return max(0, bracketTax(income.amount, o.brackets) - credits)
}

private func britishColumbiaBasicTax(_ income: TaxableIncome, _ b: BritishColumbiaRules) -> Double {
    let age = ageAmount(income, b.ageAmount, b.ageAmountThreshold, b.ageAmountReductionRate)
    let pension = min(b.pensionIncomeAmount.value, income.eligiblePensionIncome)
    let credits = (b.basicPersonalAmount.value + age + pension) * b.creditRate.value
    return max(0, bracketTax(income.amount, b.brackets) - credits)
}

/// The BC tax reduction (Form BC428): it shrinks as net income rises, and is never more than the tax.
private func britishColumbiaTaxReduction(_ tax: Double, netIncome: Double, _ b: BritishColumbiaRules) -> Double {
    let clawback = b.taxReductionRate.value * max(0, netIncome - b.taxReductionThreshold.value)
    return min(tax, max(0, b.taxReductionAmount.value - clawback))
}

private func ageAmount(_ income: TaxableIncome, _ amount: RuleValue, _ threshold: RuleValue, _ reduction: RuleValue) -> Double {
    guard income.age >= 65 else { return 0 }
    return max(0, amount.value - reduction.value * max(0, income.amount - threshold.value))
}

/// Tax on `amount` at marginal rates: each bracket's rate applies from its threshold to the next one.
private func bracketTax(_ amount: Double, _ brackets: [Bracket]) -> Double {
    var tax = 0.0
    for (i, bracket) in brackets.enumerated() {
        let top = i + 1 < brackets.count ? brackets[i + 1].threshold.value : .infinity
        guard amount > bracket.threshold.value else { break }
        tax += (min(amount, top) - bracket.threshold.value) * bracket.rate.value
    }
    return tax
}

/// Each surtax rate applies to basic Ontario tax above its threshold; the tiers add up.
private func surtax(_ basicTax: Double, _ tiers: [Bracket]) -> Double {
    tiers.reduce(0) { $0 + $1.rate.value * max(0, basicTax - $1.threshold.value) }
}

/// ON428 line 80: twice the basic reduction, less Ontario tax after surtax, but never more than that tax.
private func ontarioTaxReduction(_ taxAfterSurtax: Double, _ basicAmount: RuleValue) -> Double {
    min(taxAfterSurtax, max(0, 2 * basicAmount.value - taxAfterSurtax))
}

private func healthPremium(_ amount: Double, _ steps: [PremiumStep]) -> Double {
    steps.reduce(0) { $0 + min($1.maximum.value, $1.rate.value * max(0, amount - $1.from.value)) }
}
