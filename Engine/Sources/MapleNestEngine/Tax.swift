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
    /// Basic Ontario tax after non-refundable credits, before surtax.
    public var ontarioBasic: Double
    public var ontarioSurtax: Double
    public var ontarioTaxReduction: Double
    public var healthPremium: Double
    /// The OAS recovery tax (clawback): OAS repaid because net income is above the threshold.
    public var oasRecovery: Double = 0
    /// The part of federal and Ontario tax caused by taxable capital gains on Non-registered withdrawals.
    /// Already inside `federal` and `ontario`; shown as its own tax line.
    public var capitalGains: Double = 0

    /// Ontario tax including surtax and Health Premium, less the Ontario tax reduction.
    public var ontario: Double { ontarioBasic + ontarioSurtax - ontarioTaxReduction + healthPremium }
    /// Federal and Ontario tax plus the OAS recovery tax.
    public var total: Double { federal + ontario + oasRecovery }

    public static let zero = TaxBreakdown(federal: 0, ontarioBasic: 0, ontarioSurtax: 0, ontarioTaxReduction: 0, healthPremium: 0)

    func scaled(by factor: Double) -> TaxBreakdown {
        TaxBreakdown(
            federal: federal * factor,
            ontarioBasic: ontarioBasic * factor,
            ontarioSurtax: ontarioSurtax * factor,
            ontarioTaxReduction: ontarioTaxReduction * factor,
            healthPremium: healthPremium * factor,
            oasRecovery: oasRecovery * factor,
            capitalGains: capitalGains * factor
        )
    }
}

/// Federal and Ontario tax for one Spouse in one year. Years after the rules file's tax year use its
/// values indexed by the Inflation Rate.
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
    let ontarioBasic = ontarioBasicTax(income, rules.ontario)
    let ontarioSurtax = surtax(ontarioBasic, rules.ontario.surtax)
    return TaxBreakdown(
        federal: federalTax(income, rules.federal),
        ontarioBasic: ontarioBasic,
        ontarioSurtax: ontarioSurtax,
        ontarioTaxReduction: ontarioTaxReduction(ontarioBasic + ontarioSurtax, rules.ontario.taxReductionBasicAmount),
        healthPremium: healthPremium(income.amount, rules.ontario.healthPremium),
        oasRecovery: oasRecovery
    )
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
