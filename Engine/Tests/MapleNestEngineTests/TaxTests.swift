import Testing
import MapleNestEngine

/// Single-year tax for one Spouse, worked line by line the way CRA's Schedule 1 (federal)
/// and Form ON428 (Ontario) do it, using the 2026 rules file. Expected values are hand
/// calculations, not output of the engine.

private func expectCents(_ actual: Double, _ expected: Double, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(abs(actual - expected) < 0.005, "got \(actual), expected \(expected)", sourceLocation: sourceLocation)
}

/// Alex at 67 with $60,000 of taxable income, $40,000 of it RRIF income (eligible pension income).
@Test func retireeWith60kOfIncomeIncludingRRIF() {
    let tax = incomeTax(on: TaxableIncome(amount: 60_000, eligiblePensionIncome: 40_000, age: 67), in: 2026, rules: .rules2026, inflationRate: 0.021)

    // Federal (Schedule 1)
    //   14% × 58,523 = 8,193.22; 20.5% × 1,477 = 302.785; tax on income 8,496.005
    //   credits: BPA 16,452 + age 9,208 − 15% × (60,000 − 46,432) = 7,172.80 + pension 2,000
    //            = 25,624.80 × 14% = 3,587.472
    //   federal tax 8,496.005 − 3,587.472 = 4,908.533
    expectCents(tax.federal, 4_908.53)

    // Ontario (ON428)
    //   5.05% × 53,891 = 2,721.4955; 9.15% × 6,109 = 558.9735; tax on income 3,280.469
    //   credits: BPA 12,989 + age 6,342 − 15% × (60,000 − 47,210) = 4,423.50 + pension 1,796
    //            = 19,208.50 × 5.05% = 970.02925
    //   basic Ontario tax 2,310.43975, below the 5,818 surtax threshold, above the tax reduction
    //   Health Premium for income over 48,600 up to 72,000: 600
    expectCents(tax.provincialSurtax, 0)
    expectCents(tax.provincialTaxReduction, 0)
    expectCents(tax.healthPremium, 600)
    expectCents(tax.provincial, 2_910.44)
    expectCents(tax.total, 7_818.97)
}

/// At 70 with $150,000 of income ($20,000 of it pension income), both Ontario surtax tiers apply
/// and the age amounts are fully clawed back.
@Test func highIncomePaysBothOntarioSurtaxTiers() {
    let tax = incomeTax(on: TaxableIncome(amount: 150_000, eligiblePensionIncome: 20_000, age: 70), in: 2026, rules: .rules2026, inflationRate: 0.021)

    // Federal
    //   8,193.22 + 20.5% × 58,522 = 11,997.01 + 26% × 32,955 = 8,568.30; tax on income 28,758.53
    //   credits: BPA 16,452 + age 0 (gone above 107,819) + pension 2,000 = 18,452 × 14% = 2,583.28
    //   federal tax 26,175.25
    expectCents(tax.federal, 26_175.25)

    // Ontario
    //   2,721.4955 + 9.15% × 53,894 = 4,931.301 + 11.16% × 42,215 = 4,711.194; tax on income 12,363.9905
    //   credits: BPA 12,989 + age 0 + pension 1,796 = 14,785 × 5.05% = 746.6425
    //   basic Ontario tax 11,617.348
    //   surtax 20% × (11,617.348 − 5,818) = 1,159.8696 + 36% × (11,617.348 − 7,446) = 1,501.68528
    //          = 2,661.55488
    //   Health Premium over 72,600 up to 200,000: 750
    expectCents(tax.provincialBasic, 11_617.35)
    expectCents(tax.provincialSurtax, 2_661.55)
    expectCents(tax.healthPremium, 750)
    expectCents(tax.provincial, 15_028.90)
    expectCents(tax.total, 41_204.15)
}

/// At 62 with $24,000 of RRSP withdrawals (no age or pension amounts before 65), basic Ontario tax
/// is small enough for the Ontario tax reduction to cut it.
@Test func lowIncomeGetsTheOntarioTaxReduction() {
    let tax = incomeTax(on: TaxableIncome(amount: 24_000, age: 62), in: 2026, rules: .rules2026, inflationRate: 0.021)

    // Federal
    //   14% × 24,000 = 3,360; credits BPA 16,452 × 14% = 2,303.28; federal tax 1,056.72
    expectCents(tax.federal, 1_056.72)

    // Ontario
    //   5.05% × 24,000 = 1,212; credits BPA 12,989 × 5.05% = 655.9445; basic Ontario tax 556.0555
    //   no surtax; tax reduction: 2 × 300 = 600 − 556.0555 = 43.9445
    //   Health Premium 6% × (24,000 − 20,000) = 240
    expectCents(tax.provincialBasic, 556.06)
    expectCents(tax.provincialTaxReduction, 43.94)
    expectCents(tax.healthPremium, 240)
    expectCents(tax.provincial, 752.11)
    expectCents(tax.total, 1_808.83)
}

/// The tax reduction can only bring Ontario tax to zero, never below. The Health Premium is not
/// reduced by it. At 66 with $22,000 of RRIF income, credits wipe out both basic taxes.
@Test func creditsCanWipeOutIncomeTaxButNotTheHealthPremium() {
    let tax = incomeTax(on: TaxableIncome(amount: 22_000, eligiblePensionIncome: 22_000, age: 66), in: 2026, rules: .rules2026, inflationRate: 0.021)

    // Federal: 14% × 22,000 = 3,080 less credits (16,452 + 9,208 + 2,000) × 14% = 3,872.40 → 0
    // Ontario: 5.05% × 22,000 = 1,111 less credits (12,989 + 6,342 + 1,796) × 5.05% = 1,066.91 → 44.09,
    //   fully removed by the tax reduction (600 − 44.09 is more than 44.09)
    // Health Premium 6% × 2,000 = 120
    expectCents(tax.federal, 0)
    expectCents(tax.provincialTaxReduction, tax.provincialBasic)
    expectCents(tax.healthPremium, 120)
    expectCents(tax.total, 120)
}

/// At 72 with $300,000, the federal basic personal amount is down to its minimum and the
/// Health Premium is at its $900 maximum.
@Test func topBracketGetsTheMinimumBasicPersonalAmount() {
    let tax = incomeTax(on: TaxableIncome(amount: 300_000, age: 72), in: 2026, rules: .rules2026, inflationRate: 0.021)

    // Federal
    //   8,193.22 + 11,997.01 + 26% × 64,395 = 16,742.70 + 29% × 77,042 = 22,342.18
    //   + 33% × 41,518 = 13,700.94; tax on income 72,976.05
    //   credits: BPA minimum 14,829 × 14% = 2,076.06 (age amount gone); federal tax 70,899.99
    expectCents(tax.federal, 70_899.99)

    // Ontario
    //   12,363.9905 + 12.16% × 70,000 = 8,512 + 13.16% × 80,000 = 10,528; tax on income 31,403.9905
    //   credits 655.9445; basic Ontario tax 30,748.046
    //   surtax 20% × 24,930.046 = 4,986.0092 + 36% × 23,302.046 = 8,388.73656 = 13,374.74576
    //   Health Premium maximum 900
    expectCents(tax.provincialSurtax, 13_374.75)
    expectCents(tax.healthPremium, 900)
    expectCents(tax.provincial, 45_022.79)
    expectCents(tax.total, 115_922.78)
}

// MARK: Years after the rules file

/// With 2% inflation, 2027's federal brackets and basic personal amount are 2% higher, so federal
/// tax on an income 2% higher is exactly 2% higher (under 65, no pension amount, which is not indexed).
@Test func federalAmountsAreIndexedByTheInflationRate() {
    let tax2026 = incomeTax(on: TaxableIncome(amount: 100_000, age: 60), in: 2026, rules: .rules2026, inflationRate: 0.02)
    let tax2027 = incomeTax(on: TaxableIncome(amount: 102_000, age: 60), in: 2027, rules: .rules2026, inflationRate: 0.02)

    // 2026 by hand: 8,193.22 + 20.5% × 41,477 = 8,502.785 = 16,696.005 − 2,303.28 = 14,392.725
    expectCents(tax2026.federal, 14_392.73)
    expectCents(tax2027.federal, 14_392.725 * 1.02)
}

/// Ontario's $150,000 and $220,000 thresholds and the Health Premium are fixed in law, so they do
/// not move with inflation, while the other Ontario amounts do.
@Test func ontarioFixedAmountsAreNotIndexed() {
    let tax = incomeTax(on: TaxableIncome(amount: 160_000, age: 60), in: 2027, rules: .rules2026, inflationRate: 0.02)

    // 2027 thresholds: 53,891 × 1.02 = 54,968.82; 107,785 × 1.02 = 109,940.70; 150,000; 220,000
    //   5.05% × 54,968.82 = 2,775.92541 + 9.15% × 54,971.88 = 5,029.92702
    //   + 11.16% × 40,059.30 = 4,470.61788 + 12.16% × 10,000 = 1,216; tax on income 13,492.47031
    //   credits 12,989 × 1.02 = 13,248.78 × 5.05% = 669.06339; basic Ontario tax 12,823.40692
    expectCents(tax.provincialBasic, 12_823.41)

    // The Health Premium on $60,000 is still $600 in 2040.
    let later = incomeTax(on: TaxableIncome(amount: 60_000, age: 60), in: 2040, rules: .rules2026, inflationRate: 0.02)
    expectCents(later.healthPremium, 600)
}

/// Every value in the rules file names its source.
@Test func everyRuleValueHasASource() throws {
    let r = Rules.rules2026
    let values: [RuleValue] =
        r.federal.brackets.flatMap { [$0.threshold, $0.rate] }
        + [r.federal.creditRate, r.federal.basicPersonalAmountMaximum, r.federal.basicPersonalAmountMinimum,
           r.federal.basicPersonalAmountPhaseOutStart, r.federal.basicPersonalAmountPhaseOutEnd,
           r.federal.ageAmount, r.federal.ageAmountThreshold, r.federal.ageAmountReductionRate, r.federal.pensionIncomeAmount]
        + r.ontario.brackets.flatMap { [$0.threshold, $0.rate] }
        + [r.ontario.creditRate, r.ontario.basicPersonalAmount, r.ontario.ageAmount, r.ontario.ageAmountThreshold,
           r.ontario.ageAmountReductionRate, r.ontario.pensionIncomeAmount, r.ontario.taxReductionBasicAmount]
        + r.ontario.surtax.flatMap { [$0.threshold, $0.rate] }
        + r.ontario.healthPremium.flatMap { [$0.from, $0.rate, $0.maximum] }
        + r.britishColumbia.allValues
        + r.benefits.allValues
        + r.couple.allValues
    #expect(r.taxYear == 2026)
    #expect(values.count == 136)
    for value in values {
        #expect(value.source.hasPrefix("https://"), "\(value.value) has no source link")
    }
}
