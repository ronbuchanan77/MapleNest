import Foundation

/// The yearly tax and benefit rules, read from a versioned rules file (Rules/rules-YYYY.json).
/// Updating to a new tax year means adding a file, not changing code.
public struct Rules: Sendable, Equatable, Codable {
    /// The tax year the file's values were published for.
    public var taxYear: Int
    public var federal: FederalRules
    public var ontario: OntarioRules
    public var britishColumbia: BritishColumbiaRules
    /// CPP and OAS amounts and adjustment rates.
    public var benefits: BenefitRules
    /// RRSP, TFSA and FHSA limits used to project Contribution Room.
    public var contributionLimits: ContributionLimits
    /// RRIF and LIF minimums, the LIF maximum, conversion ages and the capital gains inclusion rate.
    public var withdrawals: WithdrawalRules
    /// Pension income splitting and Spousal RRSP attribution.
    public var couple: CoupleRules
    /// The province whose tax these rules charge. Not in the file: `applying(_:)` sets it from the plan.
    public internal(set) var province: Province = .ontario

    private enum CodingKeys: String, CodingKey {
        case taxYear, federal, ontario, britishColumbia, benefits, contributionLimits, withdrawals, couple
    }

    /// The 2026 rules file shipped with the engine.
    public static let rules2026: Rules = load(taxYear: 2026)

    /// Reads a rules file shipped with the engine. A missing or malformed file is a build error, so it traps.
    public static func load(taxYear: Int) -> Rules {
        guard let url = Bundle.module.url(forResource: "rules-\(taxYear)", withExtension: "json", subdirectory: "Rules") else {
            fatalError("No rules file for \(taxYear) in the engine bundle")
        }
        do {
            return try decode(Data(contentsOf: url))
        } catch {
            fatalError("Rules file for \(taxYear) is malformed: \(error)")
        }
    }

    public static func decode(_ data: Data) throws -> Rules {
        try JSONDecoder().decode(Rules.self, from: data)
    }

    /// The rules for a later year: every value marked indexed grows by the Inflation Rate for each
    /// year after the file's tax year. Values the law fixes (rates, the Health Premium, Ontario's
    /// $150,000 and $220,000 thresholds, the federal pension amount) stay as published. British
    /// Columbia's indexed values also stay as published until its indexing pause ends.
    public func indexed(to year: Int, inflationRate: Double) -> Rules {
        let factor = pow(1 + inflationRate, Double(max(0, year - taxYear)))
        guard factor != 1 else { return self }
        var copy = self
        copy.federal = federal.mapValues { $0.indexed(by: factor) }
        copy.ontario = ontario.mapValues { $0.indexed(by: factor) }
        let bcStart = max(taxYear, Int(britishColumbia.indexingPausedThrough.value))
        let bcFactor = pow(1 + inflationRate, Double(max(0, year - bcStart)))
        copy.britishColumbia = britishColumbia.mapValues { $0.indexed(by: bcFactor) }
        copy.benefits = benefits.mapValues { $0.indexed(by: factor) }
        copy.contributionLimits = contributionLimits.mapValues { $0.indexed(by: factor) }
        copy.withdrawals = withdrawals.mapValues { $0.indexed(by: factor) }
        return copy
    }
}

/// One number from a rules file, with where it came from and whether it is indexed to inflation.
public struct RuleValue: Sendable, Equatable, Codable {
    public var value: Double
    public var indexed: Bool
    public var source: String
    public var note: String?

    func indexed(by factor: Double) -> RuleValue {
        guard indexed else { return self }
        var copy = self
        copy.value *= factor
        return copy
    }
}

/// A marginal rate that applies to the part of an amount above a threshold.
public struct Bracket: Sendable, Equatable, Codable {
    public var threshold: RuleValue
    public var rate: RuleValue

    func mapValues(_ transform: (RuleValue) -> RuleValue) -> Bracket {
        Bracket(threshold: transform(threshold), rate: transform(rate))
    }
}

/// One step of the Ontario Health Premium: `rate` of income above `from`, up to `maximum`.
public struct PremiumStep: Sendable, Equatable, Codable {
    public var from: RuleValue
    public var rate: RuleValue
    public var maximum: RuleValue

    func mapValues(_ transform: (RuleValue) -> RuleValue) -> PremiumStep {
        PremiumStep(from: transform(from), rate: transform(rate), maximum: transform(maximum))
    }
}

public struct FederalRules: Sendable, Equatable, Codable {
    public var brackets: [Bracket]
    public var creditRate: RuleValue
    public var basicPersonalAmountMaximum: RuleValue
    public var basicPersonalAmountMinimum: RuleValue
    public var basicPersonalAmountPhaseOutStart: RuleValue
    public var basicPersonalAmountPhaseOutEnd: RuleValue
    public var ageAmount: RuleValue
    public var ageAmountThreshold: RuleValue
    public var ageAmountReductionRate: RuleValue
    public var pensionIncomeAmount: RuleValue

    func mapValues(_ t: (RuleValue) -> RuleValue) -> FederalRules {
        FederalRules(
            brackets: brackets.map { $0.mapValues(t) },
            creditRate: t(creditRate),
            basicPersonalAmountMaximum: t(basicPersonalAmountMaximum),
            basicPersonalAmountMinimum: t(basicPersonalAmountMinimum),
            basicPersonalAmountPhaseOutStart: t(basicPersonalAmountPhaseOutStart),
            basicPersonalAmountPhaseOutEnd: t(basicPersonalAmountPhaseOutEnd),
            ageAmount: t(ageAmount),
            ageAmountThreshold: t(ageAmountThreshold),
            ageAmountReductionRate: t(ageAmountReductionRate),
            pensionIncomeAmount: t(pensionIncomeAmount)
        )
    }
}

public struct OntarioRules: Sendable, Equatable, Codable {
    public var brackets: [Bracket]
    public var creditRate: RuleValue
    public var basicPersonalAmount: RuleValue
    public var ageAmount: RuleValue
    public var ageAmountThreshold: RuleValue
    public var ageAmountReductionRate: RuleValue
    public var pensionIncomeAmount: RuleValue
    /// Rates applied to basic Ontario tax above each threshold, added together.
    public var surtax: [Bracket]
    public var taxReductionBasicAmount: RuleValue
    public var healthPremium: [PremiumStep]

    func mapValues(_ t: (RuleValue) -> RuleValue) -> OntarioRules {
        OntarioRules(
            brackets: brackets.map { $0.mapValues(t) },
            creditRate: t(creditRate),
            basicPersonalAmount: t(basicPersonalAmount),
            ageAmount: t(ageAmount),
            ageAmountThreshold: t(ageAmountThreshold),
            ageAmountReductionRate: t(ageAmountReductionRate),
            pensionIncomeAmount: t(pensionIncomeAmount),
            surtax: surtax.map { $0.mapValues(t) },
            taxReductionBasicAmount: t(taxReductionBasicAmount),
            healthPremium: healthPremium.map { $0.mapValues(t) }
        )
    }
}

/// CPP and OAS: the published maximums, the start-age limits and the monthly adjustments.
public struct BenefitRules: Sendable, Equatable, Codable {
    /// Yearly maximum CPP retirement pension starting at 65. A guide only: the plan uses each Spouse's CPP Estimate.
    public var cppMaximumAt65: RuleValue
    public var cppEarliestStartAge: RuleValue
    public var cppLatestStartAge: RuleValue
    /// The fraction CPP falls for each month it starts before 65.
    public var cppEarlyReductionPerMonth: RuleValue
    /// The fraction CPP rises for each month it starts after 65.
    public var cppLateIncreasePerMonth: RuleValue
    /// Yearly maximum OAS pension for ages 65 to 74, with full residence, starting at 65.
    public var oasMaximumAt65: RuleValue
    public var oasEarliestStartAge: RuleValue
    public var oasLatestStartAge: RuleValue
    /// The fraction OAS rises for each month it starts after 65.
    public var oasDeferralIncreasePerMonth: RuleValue
    /// The fraction OAS rises from the month after the 75th birthday.
    public var oasIncreaseAt75: RuleValue
    /// Years of Canadian residence after 18 that earn a full OAS pension.
    public var oasFullResidenceYears: RuleValue
    /// Fewer years than this earn no OAS.
    public var oasMinimumResidenceYears: RuleValue
    /// Net income above this repays OAS through the OAS recovery tax.
    public var oasRecoveryThreshold: RuleValue
    /// The share of net income above the threshold that is repaid.
    public var oasRecoveryRate: RuleValue

    /// Every value, for checking that each has a source.
    public var allValues: [RuleValue] {
        [cppMaximumAt65, cppEarliestStartAge, cppLatestStartAge, cppEarlyReductionPerMonth, cppLateIncreasePerMonth,
         oasMaximumAt65, oasEarliestStartAge, oasLatestStartAge, oasDeferralIncreasePerMonth, oasIncreaseAt75,
         oasFullResidenceYears, oasMinimumResidenceYears, oasRecoveryThreshold, oasRecoveryRate]
    }

    func mapValues(_ t: (RuleValue) -> RuleValue) -> BenefitRules {
        BenefitRules(
            cppMaximumAt65: t(cppMaximumAt65),
            cppEarliestStartAge: t(cppEarliestStartAge),
            cppLatestStartAge: t(cppLatestStartAge),
            cppEarlyReductionPerMonth: t(cppEarlyReductionPerMonth),
            cppLateIncreasePerMonth: t(cppLateIncreasePerMonth),
            oasMaximumAt65: t(oasMaximumAt65),
            oasEarliestStartAge: t(oasEarliestStartAge),
            oasLatestStartAge: t(oasLatestStartAge),
            oasDeferralIncreasePerMonth: t(oasDeferralIncreasePerMonth),
            oasIncreaseAt75: t(oasIncreaseAt75),
            oasFullResidenceYears: t(oasFullResidenceYears),
            oasMinimumResidenceYears: t(oasMinimumResidenceYears),
            oasRecoveryThreshold: t(oasRecoveryThreshold),
            oasRecoveryRate: t(oasRecoveryRate)
        )
    }
}

/// The dollar limits behind Contribution Room. The TFSA limit and the RRSP dollar limit are indexed;
/// the FHSA limits and the age limits are fixed by law.
public struct ContributionLimits: Sendable, Equatable, Codable {
    /// The TFSA dollar limit added to every Spouse's TFSA room each January, before rounding.
    public var tfsaAnnualLimit: RuleValue
    /// The indexed TFSA limit is rounded to the nearest multiple of this.
    public var tfsaRoundingStep: RuleValue
    /// The most new RRSP room a Spouse can earn in one year.
    public var rrspDollarLimit: RuleValue
    /// RRSP contributions are allowed until the end of the year the annuitant reaches this age.
    public var rrspLastContributionAge: RuleValue
    public var fhsaAnnualLimit: RuleValue
    /// The most unused FHSA room that carries forward into the next year.
    public var fhsaCarryForwardMaximum: RuleValue
    public var fhsaLifetimeLimit: RuleValue
    /// An FHSA closes at the end of the year its holder reaches this age.
    public var fhsaLastContributionAge: RuleValue

    /// This year's TFSA dollar limit: the indexed amount rounded to the nearest step.
    var tfsaLimit: Double {
        let step = tfsaRoundingStep.value
        return (tfsaAnnualLimit.value / step).rounded(.toNearestOrAwayFromZero) * step
    }

    func mapValues(_ t: (RuleValue) -> RuleValue) -> ContributionLimits {
        ContributionLimits(
            tfsaAnnualLimit: t(tfsaAnnualLimit),
            tfsaRoundingStep: t(tfsaRoundingStep),
            rrspDollarLimit: t(rrspDollarLimit),
            rrspLastContributionAge: t(rrspLastContributionAge),
            fhsaAnnualLimit: t(fhsaAnnualLimit),
            fhsaCarryForwardMaximum: t(fhsaCarryForwardMaximum),
            fhsaLifetimeLimit: t(fhsaLifetimeLimit),
            fhsaLastContributionAge: t(fhsaLastContributionAge)
        )
    }
}

/// A share of a balance that depends on the owner's age, such as a RRIF minimum factor.
public struct AgeFactor: Sendable, Equatable, Codable {
    public var age: Int
    public var factor: RuleValue

    func mapValues(_ t: (RuleValue) -> RuleValue) -> AgeFactor {
        AgeFactor(age: age, factor: t(factor))
    }
}

/// Forced and capped withdrawals from registered Accounts, and the tax on Non-registered gains.
/// None of these are indexed.
public struct WithdrawalRules: Sendable, Equatable, Codable {
    /// An RRSP becomes a RRIF, and a LIRA a LIF, by the end of the year its owner reaches this age.
    public var rrifConversionAge: RuleValue
    /// Below the first age in `rrifMinimumFactors`, the minimum factor is 1 / (this − age).
    public var rrifMinimumAgeBase: RuleValue
    /// CRA's prescribed RRIF factors by age at the start of the year; the last applies to every older age.
    /// LIFs use the same minimums.
    public var rrifMinimumFactors: [AgeFactor]
    /// A LIRA can become a LIF from this age. Ontario's in the file; see `Rules.applying(_:)`.
    public var lifEarliestAge: RuleValue
    /// The LIF maximum by age at the start of the year; the last applies to every older age. Ontario's in the file.
    public var lifMaximumFactors: [AgeFactor]
    /// The share of a capital gain that is taxable income.
    public var capitalGainsInclusionRate: RuleValue

    /// Every value, for checking that each has a source.
    public var allValues: [RuleValue] {
        [rrifConversionAge, rrifMinimumAgeBase, lifEarliestAge, capitalGainsInclusionRate]
            + rrifMinimumFactors.map(\.factor) + lifMaximumFactors.map(\.factor)
    }

    /// The RRIF (and LIF) minimum as a share of the 1 January balance, for the owner's age on 1 January.
    func rrifMinimumFactor(age: Int) -> Double {
        if let first = rrifMinimumFactors.first, age < first.age {
            return 1 / max(1, rrifMinimumAgeBase.value - Double(age))
        }
        return rrifMinimumFactors.last { $0.age <= age }?.factor.value ?? 0
    }

    /// The LIF maximum table share for the owner's age on 1 January.
    func lifMaximumFactor(age: Int) -> Double {
        (lifMaximumFactors.last { $0.age <= age } ?? lifMaximumFactors.first)?.factor.value ?? 1
    }

    func mapValues(_ t: (RuleValue) -> RuleValue) -> WithdrawalRules {
        WithdrawalRules(
            rrifConversionAge: t(rrifConversionAge),
            rrifMinimumAgeBase: t(rrifMinimumAgeBase),
            rrifMinimumFactors: rrifMinimumFactors.map { $0.mapValues(t) },
            lifEarliestAge: t(lifEarliestAge),
            lifMaximumFactors: lifMaximumFactors.map { $0.mapValues(t) },
            capitalGainsInclusionRate: t(capitalGainsInclusionRate)
        )
    }
}

/// The rules that apply to a couple rather than one person. Fixed by law, so not indexed.
public struct CoupleRules: Sendable, Equatable, Codable {
    /// The most of a Spouse's eligible pension income that can be allocated to the other Spouse.
    public var pensionSplitMaximumShare: RuleValue
    /// A Spousal RRSP withdrawal is taxed to the contributor up to their Spousal RRSP contributions in
    /// this many calendar years: the year of the withdrawal and the ones before it.
    public var spousalAttributionYears: RuleValue

    public var allValues: [RuleValue] { [pensionSplitMaximumShare, spousalAttributionYears] }
}
