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

/// The tax on the final return. Internal to the engine.
///
/// Registered money rolls over to the surviving Spouse tax-free, so everything left in RRSPs,
/// Spousal RRSPs, RRIFs, FHSAs, LIRAs and LIFs at the end is income on the final return of the Spouse
/// who reaches their Plan End Age last (the Reference Spouse if both end the same year), on top of
/// their income that year, so OAS recovery on it counts too. Non-registered Accounts are deemed sold:
/// the gain above Cost Base is a capital gain on the same return, taxed at the inclusion rate.
/// TFSAs pass on tax-free, and so does the Home (the principal residence exemption), net of any Mortgage.
enum Estate {
    static func finalTax(_ years: [ProjectionYear], plan: Plan, rules: Rules) -> Double {
        guard let last = years.last, !plan.spouses.isEmpty else { return 0 }
        let registered: Set<AccountType> = [.rrsp, .spousalRRSP, .rrif, .fhsa, .lira, .lif]
        let gains = last.balances.filter { $0.type == .nonRegistered }
            .reduce(0) { $0 + max(0, $1.amount - ($1.costBase ?? $1.amount)) }
        let deemed = last.balances.filter { registered.contains($0.type) }.reduce(0) { $0 + max(0, $1.amount) }
            + gains * rules.withdrawals.capitalGainsInclusionRate.value
        guard deemed > 0 else { return 0 }
        let latest = plan.spouses.map(\.planEndYear).max()!
        let survivor = plan.spouses.firstIndex { $0.planEndYear == latest }!
        let income = last.taxes.indices.contains(survivor) ? last.taxes[survivor].taxableIncome : 0
        let oas = last.benefits.indices.contains(survivor) ? last.benefits[survivor].oas : 0
        let age = plan.spouses[survivor].age(in: last.year)
        let with = incomeTax(on: TaxableIncome(amount: income + deemed, oas: oas, age: age), indexedRules: rules)
        let without = incomeTax(on: TaxableIncome(amount: income, oas: oas, age: age), indexedRules: rules)
        return with.total - without.total
    }
}
