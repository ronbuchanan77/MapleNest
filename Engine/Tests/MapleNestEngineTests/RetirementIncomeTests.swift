import Testing
import MapleNestEngine

// Retirement income: benefits, the default Withdrawal Strategy, Shortfalls and the headline answer.
// Returns and inflation are zero unless a test says otherwise, so amounts can be checked by hand.

private let maximumOAS = 9_150.0 // $762.50 a month, from the 2026 rules file

private func alex(born: CalendarDate = CalendarDate(1958, 6, 10), retires: CalendarDate = CalendarDate(2020, 1, 1),
                 cpp: Double = 0, cppAge: Int = 65, oasAge: Int = 65, residence: Int = 0,
                 pension: WorkplacePension? = nil) -> Spouse {
    Spouse(name: "Alex", birthDate: born, retirementDate: retires, planEndAge: 95, cppEstimate: cpp,
           cppStartAge: cppAge, oasStartAge: oasAge, oasResidenceYears: residence, workplacePension: pension)
}

/// Spouse is younger than Alex with no benefits, so only Alex's show up.
private func spouse(retires: CalendarDate = CalendarDate(2020, 1, 1)) -> Spouse {
    Spouse(name: "Spouse", birthDate: CalendarDate(1960, 3, 1), retirementDate: retires, planEndAge: 90,
           oasResidenceYears: 0)
}

private func plan(_ alex: Spouse, _ spouse: Spouse = spouse(), accounts: [Account] = [],
                  phases: [SpendingPhase] = [], inflation: Double = 0) -> Plan {
    Plan(startYear: 2026, spouses: [alex, spouse], accounts: accounts, inflationRate: inflation,
         spendingPhases: phases)
}

private func year(_ projection: Projection, _ year: Int) -> ProjectionYear {
    projection.years.first { $0.year == year }!
}

private func ronsBenefits(_ projection: Projection, _ y: Int) -> SpouseBenefits {
    year(projection, y).benefits[0]
}

private func expectCents(_ actual: Double, _ expected: Double, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(abs(actual - expected) < 0.01, "\(actual) is not \(expected)", sourceLocation: sourceLocation)
}

// MARK: - Benefits start at their entered ages

/// Alex, born 10 June 1958, turns 68 in 2026. CPP starting at 70 begins in July 2028.
@Test func cppStartsTheMonthAfterTheBirthdayAtItsStartAgeWithTheDeferralIncrease() {
    let projection = project(plan(alex(cpp: 12_000, cppAge: 70)), rules: .rules2026, goal: .largestEstate)

    #expect(ronsBenefits(projection, 2027).cpp == 0)
    // 60 months late × 0.7% = 42% more: 17,040 a year, six months of it in 2028.
    expectCents(ronsBenefits(projection, 2028).cpp, 8_520)
    expectCents(ronsBenefits(projection, 2029).cpp, 17_040)
    #expect(year(projection, 2029).benefits[1].cpp == 0)
}

@Test func cppStartedEarlyIsReduced() {
    // Born 10 June 1966, Alex is 60 in 2026 and starts CPP at 61 in July 2027.
    let early = alex(born: CalendarDate(1966, 6, 10), cpp: 12_000, cppAge: 61)
    let projection = project(plan(early), rules: .rules2026, goal: .largestEstate)

    // 48 months early × 0.6% = 28.8% less: 8,544 a year.
    #expect(ronsBenefits(projection, 2026).cpp == 0)
    expectCents(ronsBenefits(projection, 2027).cpp, 4_272)
    expectCents(ronsBenefits(projection, 2028).cpp, 8_544)
}

@Test func cppGrowsWithInflationFromTodaysDollars() {
    let projection = project(plan(alex(cpp: 12_000, cppAge: 65), inflation: 0.02), rules: .rules2026, goal: .largestEstate)
    // Already past 65, so the full Estimate grown by 2% a year: 12,000 × 1.02².
    expectCents(ronsBenefits(projection, 2028).cpp, 12_484.80)
}

/// Born 10 June 1962, Alex turns 65 in 2027 and 70 in 2032.
@Test func oasStartsAtItsStartAgeWithTheDeferralIncreaseAndResidenceShare() {
    let born = CalendarDate(1962, 6, 10)
    let at65 = project(plan(alex(born: born, oasAge: 65, residence: 40)), rules: .rules2026, goal: .largestEstate)
    #expect(ronsBenefits(at65, 2026).oas == 0)
    expectCents(ronsBenefits(at65, 2027).oas, maximumOAS / 2) // July to December
    expectCents(ronsBenefits(at65, 2028).oas, maximumOAS)

    // Starting at 70: 60 months × 0.6% = 36% more, from July 2032.
    let at70 = project(plan(alex(born: born, oasAge: 70, residence: 40)), rules: .rules2026, goal: .largestEstate)
    #expect(ronsBenefits(at70, 2031).oas == 0)
    expectCents(ronsBenefits(at70, 2032).oas, maximumOAS * 1.36 / 2)
    expectCents(ronsBenefits(at70, 2033).oas, maximumOAS * 1.36)

    // 20 years in Canada after 18 earn half; fewer than 10 earn none.
    let partial = project(plan(alex(born: born, residence: 20)), rules: .rules2026, goal: .largestEstate)
    expectCents(ronsBenefits(partial, 2028).oas, maximumOAS / 2)
    let none = project(plan(alex(born: born, residence: 9)), rules: .rules2026, goal: .largestEstate)
    #expect(ronsBenefits(none, 2028).oas == 0)
}

@Test func oasRisesTenPercentAfterThe75thBirthday() {
    // Born 10 June 1952, Alex turns 75 in 2027.
    let projection = project(plan(alex(born: CalendarDate(1952, 6, 10), residence: 40)), rules: .rules2026, goal: .largestEstate)
    expectCents(ronsBenefits(projection, 2027).oas, maximumOAS * 1.05) // the 10% for July to December
    expectCents(ronsBenefits(projection, 2028).oas, maximumOAS * 1.10)
}

@Test func aWorkplacePensionStartsAtItsAgeAndFollowsItsIndexing() {
    let born = CalendarDate(1966, 6, 10) // 62 in 2028
    let indexed = project(plan(alex(born: born, pension: WorkplacePension(yearlyAmount: 24_000, startAge: 62)), inflation: 0.02),
                          rules: .rules2026, goal: .largestEstate)
    #expect(ronsBenefits(indexed, 2027).workplacePension == 0)
    expectCents(ronsBenefits(indexed, 2028).workplacePension, 24_000 * 1.02 * 1.02 / 2)
    expectCents(ronsBenefits(indexed, 2029).workplacePension, 24_000 * 1.02 * 1.02 * 1.02)

    let flat = project(plan(alex(born: born, pension: WorkplacePension(yearlyAmount: 24_000, startAge: 62, indexed: false)),
                            inflation: 0.02),
                       rules: .rules2026, goal: .largestEstate)
    expectCents(ronsBenefits(flat, 2029).workplacePension, 24_000)
}

/// Benefits are taxable income for the Spouse who receives them; a Workplace Pension earns the
/// pension income amount (CoupleTaxTests covers splitting it).
@Test func benefitsFillTaxableIncome() {
    let projection = project(plan(alex(cpp: 12_000, residence: 40, pension: WorkplacePension(yearlyAmount: 20_000, startAge: 60))),
                             rules: .rules2026, goal: .largestEstate)
    let taxes = year(projection, 2028).taxes
    let income = 12_000 + maximumOAS + 20_000
    expectCents(taxes[0].taxableIncome + taxes[1].taxableIncome, income)
    let expected = householdTax(on: [TaxableIncome(amount: income, eligiblePensionIncome: 20_000, oas: maximumOAS, age: 70),
                                     TaxableIncome(amount: 0, age: 68)],
                                in: 2028, rules: .rules2026, inflationRate: 0)
    #expect(taxes.map(\.tax) == expected.taxes)
    #expect(taxes[0].tax.total > 0)
}

// MARK: - Withdrawals are grossed up to meet the after-tax target

private let flat40k = [SpendingPhase(name: "Go-go", fromAge: 60, toAge: 100, yearlyTarget: 40_000)]

@Test func rrspWithdrawalsAreGrossedUpSoAfterTaxIncomeMeetsTheTarget() {
    let rrsp = Account(name: "Alex RRSP", owner: "Alex", type: .rrsp, balance: 1_000_000, expectedReturn: 0)
    let projection = project(plan(alex(), accounts: [rrsp], phases: flat40k), rules: .rules2026, goal: .largestEstate)

    let y = year(projection, 2027)
    #expect(y.withdrawals.count == 1)
    let drawn = y.withdrawals[0].amount
    // From 65 an RRSP withdrawal counts as RRIF income: it earns the pension income credit and part
    // of it can be taxed as the Spouse's, so the tax is the Household's.
    let tax = y.taxes.reduce(0) { $0 + $1.tax.total }
    #expect(tax > 0)
    // The withdrawal less its tax is the target, to the cent.
    expectCents(drawn - tax, 40_000)
    #expect(drawn > 40_000)
    expectCents(y.taxes[0].taxableIncome + y.taxes[1].taxableIncome, drawn)
    expectCents(y.afterTaxIncome, 40_000)
    #expect(y.target == 40_000)
    #expect(y.shortfall == 0)
    expectCents(y.balances[0].amount, 1_000_000 - drawn)
}

/// Benefits come first; only the rest is drawn, grossed up at the marginal rate on top of the benefits.
@Test func withdrawalsTopUpBenefitsToTheTarget() {
    let rrsp = Account(name: "Alex RRSP", owner: "Alex", type: .rrsp, balance: 1_000_000, expectedReturn: 0)
    let projection = project(plan(alex(cpp: 15_000, residence: 40), accounts: [rrsp], phases: flat40k),
                             rules: .rules2026, goal: .largestEstate)

    let y = year(projection, 2028)
    let benefits = 15_000 + maximumOAS
    let drawn = y.withdrawals[0].amount
    let tax = y.taxes.reduce(0) { $0 + $1.tax.total }
    expectCents(benefits + drawn - tax, 40_000)
    expectCents(y.afterTaxIncome, 40_000)
}

@Test func theDrawOrderIsNonRegisteredThenRRSPThenTFSA() {
    let accounts = [
        Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 100_000, expectedReturn: 0),
        Account(name: "Alex RRSP", owner: "Alex", type: .rrsp, balance: 20_000, expectedReturn: 0),
        Account(name: "Joint cash", owner: "Alex", type: .nonRegistered, balance: 15_000, expectedReturn: 0),
    ]
    let projection = project(plan(alex(), accounts: accounts, phases: flat40k), rules: .rules2026, goal: .largestEstate)

    let y = year(projection, 2027)
    #expect(y.withdrawals.map(\.accountName) == ["Joint cash", "Alex RRSP", "Alex TFSA"])
    #expect(y.withdrawals[0].amount == 15_000)
    #expect(y.withdrawals[1].amount == 20_000)
    // 20,000 of RRSP income at 69 pays no tax (credits cover it), so the TFSA tops up the last 5,000.
    #expect(y.taxes[0].tax.total == 0)
    expectCents(y.withdrawals[2].amount, 5_000)
    expectCents(y.afterTaxIncome, 40_000)
}

@Test func onlyAccountsOfRetiredSpousesAreDrawnAndSpendingStartsAtTheReferenceSpousesRetirement() {
    // Alex retires on 1 October 2028; Spouse on 1 January 2031.
    let accounts = [
        Account(name: "Spouse TFSA", owner: "Spouse", type: .tfsa, balance: 500_000, expectedReturn: 0),
        Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 500_000, expectedReturn: 0),
    ]
    let p = plan(alex(retires: CalendarDate(2028, 10, 1)), spouse(retires: CalendarDate(2031, 1, 1)),
                 accounts: accounts, phases: flat40k)
    let projection = project(p, rules: .rules2026, goal: .largestEstate)

    #expect(year(projection, 2027).target == 0)
    #expect(year(projection, 2027).withdrawals.isEmpty)
    // October to December 2028: a quarter of the year's target, from Alex's TFSA only.
    #expect(year(projection, 2028).target == 10_000)
    #expect(year(projection, 2028).withdrawals.map(\.accountName) == ["Alex TFSA"])
    // Once Spouse retires, her Account comes first in plan order.
    #expect(year(projection, 2031).withdrawals.map(\.accountName) == ["Spouse TFSA"])
}

@Test func benefitsAboveTheTargetAreSaved() {
    let cash = Account(name: "Joint cash", owner: "Alex", type: .nonRegistered, balance: 0, expectedReturn: 0)
    let phases = [SpendingPhase(name: "No-go", fromAge: 60, toAge: 100, yearlyTarget: 10_000)]
    let projection = project(plan(alex(cpp: 15_000), accounts: [cash], phases: phases), rules: .rules2026, goal: .largestEstate)

    let y = year(projection, 2027)
    #expect(y.taxes[0].tax.total == 0)
    expectCents(y.surplus, 5_000)
    expectCents(y.balances[0].amount, 5_000)
}

@Test func targetsGrowWithInflationFromTodaysDollars() {
    let tfsa = Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 5_000_000, expectedReturn: 0)
    let projection = project(plan(alex(), accounts: [tfsa], phases: flat40k, inflation: 0.02), rules: .rules2026, goal: .largestEstate)
    expectCents(year(projection, 2028).target, 40_000 * 1.02 * 1.02)
    // Read in today's dollars, the target is back to 40,000.
    expectCents(year(projection.valued(in: .today), 2028).target, 40_000)
}

// MARK: - Shortfalls and the headline answer

/// 300,000 in a TFSA with nothing else. Alex is 69 in 2027 and the plan runs to 2053 (95), so
/// 27 years of spending after the Snapshot year.
private func tfsaPlan(target: Double) -> Plan {
    let tfsa = Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 300_000, expectedReturn: 0)
    return plan(alex(), accounts: [tfsa],
                phases: [SpendingPhase(name: "Go-go", fromAge: 60, toAge: 100, yearlyTarget: target)])
}

@Test func shortfallsShowEachYearAndTargetsAreNeverLowered() {
    let projection = project(tfsaPlan(target: 40_000), rules: .rules2026, goal: .largestEstate)

    // 7 full years (2027 to 2033) use 280,000; 2034 gets the last 20,000.
    #expect(year(projection, 2033).shortfall == 0)
    #expect(year(projection, 2034).shortfall == 20_000)
    #expect(year(projection, 2035).shortfall == 40_000)
    #expect(year(projection, 2035).target == 40_000)
    #expect(year(projection, 2053).target == 40_000)

    #expect(!projection.moneyLasts)
    #expect(projection.runOutYear?.year == 2034)
    #expect(projection.runOutAge == 76)
    #expect(projection.yearsShort == 20)
    expectCents(projection.totalShortfall, 27 * 40_000 - 300_000)
}

@Test func theHeadlineSaysTheMoneyLastsWithTheSurplusAndFundedPercent() {
    let projection = project(tfsaPlan(target: 10_000), rules: .rules2026, goal: .largestEstate)

    #expect(projection.moneyLasts)
    #expect(projection.runOutAge == nil)
    #expect(projection.totalShortfall == 0)
    expectCents(projection.endingBalance, 300_000 - 27 * 10_000)
    // The most it supports is 300,000 over 27 years: 11,111.11 a year, 111.1% of the plan.
    let funded = try! #require(projection.fundedPercent)
    #expect(abs(funded - 300_000.0 / 270_000) < 0.001)
    let phase = SpendingPhase(name: "Go-go", fromAge: 60, toAge: 100, yearlyTarget: 10_000)
    #expect(abs(projection.mostIncomeSupported(in: phase)! - 11_111.11) < 10)
}

@Test func anUnfundedPlanHasAFundedPercentBelowOne() {
    let projection = project(tfsaPlan(target: 40_000), rules: .rules2026, goal: .largestEstate)
    let funded = try! #require(projection.fundedPercent)
    #expect(abs(funded - 300_000.0 / (27 * 40_000)) < 0.001)
}

@Test func aPlanWithNoSpendingPhasesHasNoFundedPercent() {
    let projection = project(plan(alex()), rules: .rules2026, goal: .largestEstate)
    #expect(projection.fundedPercent == nil)
    #expect(projection.moneyLasts)
}

// MARK: - Spending Phases

private func phasesPlan(_ phases: [SpendingPhase]) -> Plan {
    // Alex is 69 in 2027, the first spending year, and 95 at the end.
    plan(alex(), phases: phases)
}

@Test func spendingPhasesThatCoverEveryRetirementYearExactlyOnceHaveNoIssues() {
    let p = phasesPlan([
        SpendingPhase(name: "Go-go", fromAge: 69, toAge: 74, yearlyTarget: 1),
        SpendingPhase(name: "Slow-go", fromAge: 75, toAge: 84, yearlyTarget: 1),
        SpendingPhase(name: "No-go", fromAge: 85, toAge: 95, yearlyTarget: 1),
    ])
    #expect(p.spendingPhaseIssues.isEmpty)
}

@Test func gapsAndOverlapsBetweenSpendingPhasesAreFlagged() {
    let p = phasesPlan([
        SpendingPhase(name: "Go-go", fromAge: 70, toAge: 76, yearlyTarget: 1),
        SpendingPhase(name: "Slow-go", fromAge: 75, toAge: 84, yearlyTarget: 1),
        SpendingPhase(name: "No-go", fromAge: 88, toAge: 93, yearlyTarget: 1),
    ])
    #expect(p.spendingPhaseIssues == [
        .gap(fromAge: 69, toAge: 69),
        .overlap(fromAge: 75, toAge: 76, phases: ["Go-go", "Slow-go"]),
        .gap(fromAge: 85, toAge: 87),
        .gap(fromAge: 94, toAge: 95),
    ])
    #expect(SpendingPhaseIssue.gap(fromAge: 85, toAge: 87).description == "No spending phase covers ages 85 to 87.")
}

@Test func aPhaseThatEndsBeforeItStartsCoversNoAge() {
    // A "to" age below the "from" age is left over from editing; it must not count as one year.
    let p = phasesPlan([
        SpendingPhase(name: "Go-go", fromAge: 69, toAge: 79, yearlyTarget: 1),
        SpendingPhase(name: "Backwards", fromAge: 80, toAge: 75, yearlyTarget: 1),
        SpendingPhase(name: "No-go", fromAge: 80, toAge: 95, yearlyTarget: 1),
    ])
    #expect(!p.spendingPhases[1].covers(age: 80))
    #expect(p.spendingPhaseIssues.isEmpty)
}

@Test func theDefaultSpendingPhasesAreGoGoSlowGoAndNoGo() {
    let phases = phasesPlan([]).defaultSpendingPhases()
    #expect(phases.map(\.name) == ["Go-go", "Slow-go", "No-go"])
    #expect(phases.map(\.fromAge) == [69, 79, 89])
    #expect(phases.map(\.toAge) == [78, 88, 95])
    #expect(phasesPlan(phases).spendingPhaseIssues.isEmpty)
}

// MARK: - CSV export

@Test func theProjectionExportsToCSV() {
    let projection = project(tfsaPlan(target: 40_000), rules: .rules2026, goal: .largestEstate)
    let lines = projection.csv(spouseNames: ["Alex", "Spouse"], province: .ontario).split(separator: "\n").map(String.init)

    #expect(lines.count == 1 + projection.years.count)
    #expect(lines[0] == "Year,Alex age,Spouse age,Alex TFSA balance,Saved,One-time events,Alex CPP,Alex OAS,Alex workplace pension,"
        + "Spouse CPP,Spouse OAS,Spouse workplace pension,Alex TFSA withdrawal,Alex taxable income,Alex federal tax,"
        + "Alex Ontario tax,Alex OAS recovery,Spouse taxable income,Spouse federal tax,Spouse Ontario tax,Spouse OAS recovery,"
        + "Spending phase,Target,After-tax income,Shortfall,Surplus,Home,Mortgage,Mortgage payments,Net worth")
    #expect(lines[9] == "2034,76,74,0.00,0.00,0.00,0.00,0.00,0.00,0.00,0.00,0.00,20000.00,0.00,0.00,0.00,0.00,0.00,0.00,0.00,0.00,"
        + "Go-go,40000.00,20000.00,20000.00,0.00,0.00,0.00,0.00,0.00")
}

// MARK: - Amounts shown on CPP, OAS and pensions

@Test func theYearlyAmountsShownForASpouseFollowTheirStartAges() {
    let benefits = Rules.rules2026.benefits
    #expect(benefits.cppMaximumAt65.value == 18_091.80)
    expectCents(alex(cpp: 12_000, cppAge: 60).yearlyCPP(rules: benefits), 7_680)
    expectCents(alex(cpp: 12_000, cppAge: 70).yearlyCPP(rules: benefits), 17_040)
    expectCents(alex(oasAge: 68, residence: 30).yearlyOAS(rules: benefits), maximumOAS * 0.75 * 1.216)
}

/// Retirement withdrawals go through the Allocation, so TFSA withdrawals come back as room next January.
@Test func tfsaWithdrawalsComeBackAsRoomTheNextYear() {
    let tfsa = Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 300_000, expectedReturn: 0)
    var p = plan(alex(), accounts: [tfsa], phases: flat40k)
    p.oneTimeEvents = [OneTimeEvent(name: "Inheritance", date: CalendarDate(2028, 6, 1), amount: 100_000, direction: .moneyIn)]
    let projection = project(p, rules: .rules2026, goal: .largestEstate)

    #expect(year(projection, 2027).withdrawals.first?.amount == 40_000)
    // 2028 TFSA room: the unused 2027 limit (7,000), the 2028 limit (7,000) and the 40,000 withdrawn in
    // 2027. With no Non-registered Account, the rest of the inheritance has nowhere to go.
    expectCents(year(projection, 2028).unplaced, 100_000 - 54_000)
}
