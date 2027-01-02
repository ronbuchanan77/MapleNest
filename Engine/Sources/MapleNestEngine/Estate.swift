import Foundation

/// The after-tax estate at the end of the plan and the Legacy Target it is compared with.
extension Projection {
    /// What the Household leaves at the end of the plan after the final return: the ending net
    /// worth less `estateTax`.
    public var afterTaxEstate: Double { endingBalance - estateTax }

    /// True when the after-tax estate reaches the Legacy Target, false when it falls short, nil
    /// without a Legacy Target.
    public var legacyTargetMet: Bool? {
        legacyTarget.map { afterTaxEstate >= $0 - RetirementIncome.tolerance }
    }
}

/// What heirs would receive if the plan ended in `year`.
public struct YearlyEstate: Sendable, Equatable, Identifiable {
    public var year: Int
    public var amount: Double

    public var id: Int { year }
}

extension Projection {
    /// Each year's Estate Value: net worth at the end of the year less the tax on the final return if both
    /// Spouses died then. The last year's is `afterTaxEstate`. Call it on a Projection in future dollars, because
    /// tax brackets are in the dollars of each year; `dollars` is what the result is shown in.
    ///
    /// Before the First Spending Year there is no income to stack the final return on, since MapleNest never
    /// models work income (ADR 0003), so the tax in those years is low and the Estate Value high: by
    /// $25,000 to $40,000 for a $200,000 to $550,000 RRSP and a salary of $80,000 to $150,000.
    public func estateValues(of plan: Plan, rules: Rules, in dollars: Dollars) -> [YearlyEstate] {
        let rules = rules.applying(plan.province)
        return years.map { year in
            let indexed = rules.indexed(to: year.year, inflationRate: inflationRate)
            let amount = year.netWorth - Estate.finalTax(year, plan: plan, rules: indexed)
            let factor = dollars == .today ? pow(1 + inflationRate, Double(year.year - plan.startYear)) : 1
            return YearlyEstate(year: year.year, amount: amount / factor)
        }
    }
}

/// The tax on the final return. Internal to the engine.
///
/// Both Spouses are taken to die at the end of the year, so each files their own final return. A Spouse past
/// their Plan End Age has already died: their Accounts rolled over tax-free to the other, whose return they
/// are on. (If both are past it, as in no year of a Projection, everything is on the later one's.)
///
/// On each return, everything left in RRSPs, Spousal RRSPs, RRIFs, FHSAs, LIRAs and LIFs is income, on top of
/// that Spouse's income that year, so OAS recovery on it counts too. Non-registered Accounts are deemed sold:
/// the net gain above Cost Base, losses taken off gains, is a capital gain taxed at the inclusion rate.
/// TFSAs pass on tax-free, and so does the Home (the principal residence exemption), net of any Mortgage.
enum Estate {
    static func finalTax(_ years: [ProjectionYear], plan: Plan, rules: Rules) -> Double {
        years.last.map { finalTax($0, plan: plan, rules: rules) } ?? 0
    }

    /// The tax on the final returns if both Spouses died at the end of `last`, with `rules` indexed to that year.
    static func finalTax(_ last: ProjectionYear, plan: Plan, rules: Rules) -> Double {
        guard let latest = plan.spouses.map(\.planEndYear).max() else { return 0 }
        let survivor = plan.spouses.firstIndex { $0.planEndYear == latest }!
        let filer = { (balance: AccountBalance) -> Int in
            guard let owner = plan.spouses.firstIndex(where: { $0.name == balance.owner }),
                  plan.spouses[owner].planEndYear >= last.year else { return survivor }
            return owner
        }
        return plan.spouses.indices.reduce(0) { total, j in
            total + tax(on: last.balances.filter { filer($0) == j }, of: j, in: last, plan: plan, rules: rules)
        }
    }

    /// The tax that `balances` add to Spouse `j`'s final return.
    private static func tax(on balances: [AccountBalance], of j: Int, in last: ProjectionYear, plan: Plan,
                            rules: Rules) -> Double {
        let registered: Set<AccountType> = [.rrsp, .spousalRRSP, .rrif, .fhsa, .lira, .lif]
        let gain = balances.filter { $0.type == .nonRegistered }.reduce(0) { $0 + $1.amount - ($1.costBase ?? $1.amount) }
        let deemed = balances.filter { registered.contains($0.type) }.reduce(0) { $0 + max(0, $1.amount) }
            + max(0, gain) * rules.withdrawals.capitalGainsInclusionRate.value
        guard deemed > 0 else { return 0 }
        let income = last.taxes.indices.contains(j) ? last.taxes[j].taxableIncome : 0
        let oas = last.benefits.indices.contains(j) ? last.benefits[j].oas : 0
        let age = plan.spouses[j].age(in: last.year)
        let with = incomeTax(on: TaxableIncome(amount: income + deemed, oas: oas, age: age), indexedRules: rules)
        let without = incomeTax(on: TaxableIncome(amount: income, oas: oas, age: age), indexedRules: rules)
        return with.total - without.total
    }
}
