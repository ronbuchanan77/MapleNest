import Testing
import MapleNestEngine

// Couple tax rules: the OAS recovery tax, pension income splitting and Spousal RRSP attribution.
// Expected values are hand calculations from the 2026 rules file unless a test says otherwise.

private func expectCents(_ actual: Double, _ expected: Double, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(abs(actual - expected) < 0.01, "got \(actual), expected \(expected)", sourceLocation: sourceLocation)
}

private func tax(_ amount: Double, eligible: Double = 0, oas: Double = 0, age: Int, year: Int = 2026,
                 inflation: Double = 0) -> TaxBreakdown {
    incomeTax(on: TaxableIncome(amount: amount, eligiblePensionIncome: eligible, oas: oas, age: age), in: year,
              rules: .rules2026, inflationRate: inflation)
}

// MARK: - OAS recovery tax

@Test func noOASIsRecoveredBelowTheThreshold() {
    #expect(tax(95_323, oas: 9_150, age: 70).oasRecovery == 0)
    // Nor from someone who gets no OAS, however high their income.
    #expect(tax(300_000, age: 70).oasRecovery == 0)
}

/// $110,000 of net income with $9,150 of OAS: 15% × (110,000 − 95,323) = 2,201.55 is repaid. The
/// repayment is deducted (line 23500), so income tax is on 107,798.45, and the total includes it.
@Test func oasRecoveryIsFifteenPercentOfIncomeAboveTheThresholdAndIsDeducted() {
    let withOAS = tax(110_000, oas: 9_150, age: 70)
    expectCents(withOAS.oasRecovery, 2_201.55)

    let onReducedIncome = tax(107_798.45, age: 70)
    expectCents(withOAS.federal, onReducedIncome.federal)
    expectCents(withOAS.provincial, onReducedIncome.provincial)
    expectCents(withOAS.total, onReducedIncome.total + 2_201.55)
    // Federal on 107,798.45: 8,193.22 + 20.5% × 49,275.45 = 18,294.69 less credits
    // (16,452 + age 9,208 − 15% × 61,366.45 = 3.03) × 14% = 2,303.70.
    expectCents(withOAS.federal, 15_990.98)
}

/// 15% × (200,000 − 95,323) = 15,701.55, but no more than the 9,150 of OAS received is repaid.
@Test func oasRecoveryNeverExceedsTheOASReceived() {
    expectCents(tax(200_000, oas: 9_150, age: 70).oasRecovery, 9_150)
}

@Test func theOASRecoveryThresholdIsIndexed() {
    // In 2030 at 2% inflation: 95,323 × 1.02⁴ = 103,180.68; 15% of the 6,819.32 above it.
    expectCents(tax(110_000, oas: 10_000, age: 70, year: 2030, inflation: 0.02).oasRecovery, 1_022.90)
}

// MARK: - Pension income splitting

private func household(_ incomes: [TaxableIncome]) -> HouseholdTax {
    householdTax(on: incomes, in: 2026, rules: .rules2026, inflationRate: 0)
}

/// Combined tax if `moved` dollars of eligible pension income go from the first Spouse to the second.
private func taxIfSplit(_ incomes: [TaxableIncome], moving moved: Double) -> Double {
    let from = incomes[0], to = incomes[1]
    return tax(from.amount - moved, eligible: from.eligiblePensionIncome - moved, oas: from.oas, age: from.age).total
        + tax(to.amount + moved, eligible: to.eligiblePensionIncome + moved, oas: to.oas, age: to.age).total
}

/// No split within reach (every $250 up to half the eligible pension income) costs less, to the dollar.
private func expectLowestCombinedTax(_ result: HouseholdTax, _ incomes: [TaxableIncome],
                                     sourceLocation: SourceLocation = #_sourceLocation) {
    for moved in stride(from: 0.0, through: incomes[0].eligiblePensionIncome / 2, by: 250) {
        let other = taxIfSplit(incomes, moving: moved)
        #expect(result.total <= other + 1, "moving \(moved) costs \(other), less than \(result.total)",
                sourceLocation: sourceLocation)
    }
}

/// Alex gets an $80,000 Workplace Pension; his spouse has no income. Moving pension income to her
/// lowers their combined tax, and the part she receives earns her the pension amount.
@Test func pensionIncomeIsSplitWhenItLowersCombinedTax() {
    let incomes = [TaxableIncome(amount: 80_000, eligiblePensionIncome: 80_000, age: 70), TaxableIncome(amount: 0, age: 66)]
    let result = household(incomes)

    let moved = result.pensionSplit[1]
    #expect(moved > 0 && moved <= 40_000)
    #expect(result.pensionSplit[0] == -moved)
    #expect(result.incomes[0] == TaxableIncome(amount: 80_000 - moved, eligiblePensionIncome: 80_000 - moved, age: 70))
    #expect(result.incomes[1] == TaxableIncome(amount: moved, eligiblePensionIncome: moved, age: 66))
    expectCents(result.total, taxIfSplit(incomes, moving: moved))
    expectCents(result.total, result.taxes[0].total + result.taxes[1].total)
    expectLowestCombinedTax(result, incomes)
    // Hand check: an even split, 40,000 each at 65 or over, costs 3,130.69 each:
    //   federal 14% × 40,000 = 5,600 less (16,452 + 9,208 + 2,000) × 14% = 3,872.40 → 1,727.60
    //   Ontario 5.05% × 40,000 = 2,020 less (12,989 + 6,342 + 1,796) × 5.05% = 1,066.91 → 953.09,
    //   plus a Health Premium of 450 → 1,403.09
    // against 14,470.47 for Alex alone on 80,000. An uneven split does better still: the Health
    // Premium is 450 from 38,500 to 48,000 but 600 above 48,600, so the even split pays it twice.
    expectCents(taxIfSplit(incomes, moving: 40_000), 6_261.37)
    expectCents(taxIfSplit(incomes, moving: 0), 14_470.47)
    #expect(result.total < 6_261.37 - 100)
}

/// At most half of eligible pension income moves: of Alex's $60,000 RRIF income and $40,000 of CPP,
/// up to $30,000 can go to his spouse.
@Test func atMostHalfOfEligiblePensionIncomeIsSplit() {
    let incomes = [TaxableIncome(amount: 100_000, eligiblePensionIncome: 60_000, age: 70), TaxableIncome(amount: 0, age: 68)]
    let result = household(incomes)

    #expect(result.pensionSplit[1] > 0 && result.pensionSplit[1] <= 30_000)
    expectLowestCombinedTax(result, incomes)
}

/// Splitting is chosen only when it lowers combined tax: with equal incomes in the same tax bands, or
/// with no eligible pension income to move, each Spouse is taxed on their own income. (Equal incomes
/// of $50,000 would split: moving $2,000 brings one of them under the Health Premium's $48,000 step.)
@Test func pensionIncomeIsNotSplitWhenItDoesNotHelp() {
    let equal = [TaxableIncome(amount: 30_000, eligiblePensionIncome: 20_000, age: 70),
                 TaxableIncome(amount: 30_000, eligiblePensionIncome: 20_000, age: 70)]
    #expect(household(equal).pensionSplit == [0, 0])
    expectCents(household(equal).total, 2 * tax(30_000, eligible: 20_000, age: 70).total)
    expectLowestCombinedTax(household(equal), equal)

    let noPension = [TaxableIncome(amount: 120_000, age: 70), TaxableIncome(amount: 0, age: 70)]
    #expect(household(noPension).pensionSplit == [0, 0])
    #expect(household(noPension).taxes == [tax(120_000, age: 70), tax(0, age: 70)])
}

/// Splitting moves pension income only: OAS stays with the Spouse who receives it, and the
/// recovery tax is figured on income after the split. Here the split brings Alex under the threshold.
@Test func splittingCanAvoidTheOASRecoveryTax() {
    let alex = TaxableIncome(amount: 120_000, eligiblePensionIncome: 100_000, oas: 9_150, age: 70)
    let spouse = TaxableIncome(amount: 0, age: 70)
    let result = household([alex, spouse])

    #expect(tax(120_000, eligible: 100_000, oas: 9_150, age: 70).oasRecovery > 0)
    #expect(result.incomes[0].oas == 9_150)
    #expect(result.incomes[1].oas == 0)
    #expect(result.taxes[0].oasRecovery == 0)
}

// MARK: - In the Projection

private func alex(born: CalendarDate = CalendarDate(1958, 6, 10), retires: CalendarDate = CalendarDate(2020, 1, 1),
                 cpp: Double = 0, residence: Int = 0, pension: WorkplacePension? = nil) -> Spouse {
    Spouse(name: "Alex", birthDate: born, retirementDate: retires, planEndAge: 95, cppEstimate: cpp,
           cppStartAge: 65, oasStartAge: 65, oasResidenceYears: residence, workplacePension: pension)
}

private func spouse() -> Spouse {
    Spouse(name: "Spouse", birthDate: CalendarDate(1960, 3, 1), retirementDate: CalendarDate(2020, 1, 1),
           planEndAge: 90, oasResidenceYears: 0)
}

private func year(_ projection: Projection, _ year: Int) -> ProjectionYear {
    projection.years.first { $0.year == year }!
}

/// Alex's $100,000 of CPP plus $9,150 of OAS is $13,827 over the threshold: he repays 2,074.05,
/// and after-tax income counts it.
@Test func theProjectionShowsTheOASRecoveryTax() {
    let p = Plan(startYear: 2026, spouses: [alex(cpp: 100_000, residence: 40), spouse()], accounts: [], inflationRate: 0)
    let y = year(project(p, rules: .rules2026, goal: .largestEstate), 2028)

    let ronsTax = y.taxes[0]
    expectCents(ronsTax.tax.oasRecovery, 2_074.05)
    expectCents(ronsTax.taxableIncome, 109_150)
    expectCents(y.afterTaxIncome, 109_150 - ronsTax.tax.total - y.taxes[1].tax.total)
}

/// Alex's Workplace Pension is split with his spouse each year, as the household tax seam chooses.
@Test func theProjectionSplitsPensionIncome() {
    let p = Plan(startYear: 2026,
                 spouses: [alex(pension: WorkplacePension(yearlyAmount: 60_000, startAge: 60)), spouse()],
                 accounts: [], inflationRate: 0)
    let y = year(project(p, rules: .rules2026, goal: .largestEstate), 2028)

    let expected = householdTax(on: [TaxableIncome(amount: 60_000, eligiblePensionIncome: 60_000, age: 70),
                                     TaxableIncome(amount: 0, age: 68)],
                                in: 2028, rules: .rules2026, inflationRate: 0)
    #expect(y.taxes.map(\.pensionSplit) == expected.pensionSplit)
    #expect(y.taxes[1].pensionSplit > 0)
    expectCents(y.taxes[0].taxableIncome, expected.incomes[0].amount)
    expectCents(y.taxes[1].taxableIncome, expected.incomes[1].amount)
    #expect(y.taxes.map(\.tax) == expected.taxes)
    expectCents(y.afterTaxIncome, 60_000 - expected.total)
}

// MARK: - Spousal RRSP attribution

/// Alex, still working in 2027, puts $10,000 into his spouse's Spousal RRSP. Spending starts when Alex
/// retires on 1 January 2028 (or, with `spendingFrom`, at a later age of Alex's), drawn from that Spousal RRSP.
private func spousalPlan(spendingFrom age: Int = 60) -> Plan {
    let spousal = Account(name: "Spouse Spousal RRSP", owner: "Spouse", type: .spousalRRSP, balance: 500_000,
                          expectedReturn: 0)
    var p = Plan(startYear: 2026, spouses: [alex(retires: CalendarDate(2028, 1, 1)), spouse()],
                 accounts: [spousal], inflationRate: 0,
                 spendingPhases: [SpendingPhase(name: "Go-go", fromAge: age, toAge: 100, yearlyTarget: 30_000)])
    p.contributionRoom = [ContributionRoom(spouse: "Alex", rrspDeductionLimit: 20_000)]
    p.oneTimeEvents = [OneTimeEvent(name: "Bonus", date: CalendarDate(2027, 3, 1), amount: 10_000, direction: .moneyIn,
                                    account: "Spouse Spousal RRSP")]
    return p
}

/// A withdrawal in 2028, within three years of the 2027 contribution, is taxed to Alex up to the
/// $10,000 he contributed; the rest is his spouse's income.
@Test func spousalRRSPWithdrawalsWithinThreeYearsOfAContributionAreAttributedToTheContributor() {
    let y = year(project(spousalPlan(), rules: .rules2026, goal: .largestEstate), 2028)

    #expect(y.withdrawals.map(\.accountName) == ["Spouse Spousal RRSP"])
    let drawn = y.withdrawals[0].amount
    #expect(y.taxes[0].attributedIncome == 10_000)
    expectCents(y.taxes[0].taxableIncome, 10_000)
    expectCents(y.taxes[1].taxableIncome, drawn - 10_000)
    #expect(y.taxes[1].attributedIncome == 0)
    // Still grossed up so the money left after both Spouses' tax meets the target.
    let taxes = tax(10_000, age: 70, year: 2028).total + tax(drawn - 10_000, age: 68, year: 2028).total
    expectCents(drawn - taxes, 30_000)
    expectCents(y.afterTaxIncome, 30_000)
}

/// Each contribution is attributed once: in 2029 the 2027 contribution is still within three years
/// but was already taxed to Alex in 2028, so nothing more is attributed.
@Test func aContributionIsAttributedOnlyOnce() {
    let projection = project(spousalPlan(), rules: .rules2026, goal: .largestEstate)
    #expect(year(projection, 2029).taxes[0].attributedIncome == 0)
    // Alex's only income is the pension income the Spouse, over 65, chose to split with him.
    #expect(year(projection, 2029).taxes[0].taxableIncome == year(projection, 2029).taxes[0].pensionSplit)
}

/// With spending starting when Alex is 72 (2030), the first withdrawal is three calendar years after
/// the 2027 contribution, so it is all the spouse's income.
@Test func withdrawalsThreeCalendarYearsAfterTheLastContributionAreNotAttributed() {
    let projection = project(spousalPlan(spendingFrom: 72), rules: .rules2026, goal: .largestEstate)
    let y = year(projection, 2030)
    #expect(y.withdrawals.count == 1)
    #expect(y.taxes[0].attributedIncome == 0)
    // All of it is the spouse's income; from 65 they may split it with Alex as pension income.
    expectCents(y.taxes[1].taxableIncome - y.taxes[1].pensionSplit, y.withdrawals[0].amount)
}
