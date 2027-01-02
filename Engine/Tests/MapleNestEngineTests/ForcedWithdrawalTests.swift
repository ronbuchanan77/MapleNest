import Testing
import MapleNestEngine

// Forced withdrawals (RRIF and LIF minimums, the LIF maximum, RRSP and LIRA conversion) and capital
// gains tax on Non-registered withdrawals. Returns and inflation are zero unless a test says otherwise.

private func person(_ name: String, born: Int, retires: Int = 2020) -> Spouse {
    Spouse(name: name, birthDate: CalendarDate(born, 6, 1), retirementDate: CalendarDate(retires, 1, 1),
           planEndAge: 95, oasResidenceYears: 0)
}

private func plan(alex: Spouse, accounts: [Account], phases: [SpendingPhase] = []) -> Plan {
    Plan(startYear: 2026, spouses: [alex, person("Spouse", born: 1975)], accounts: accounts, inflationRate: 0,
         spendingPhases: phases)
}

private func year(_ projection: Projection, _ year: Int) -> ProjectionYear {
    projection.years.first { $0.year == year }!
}

private func withdrawn(from account: String, _ y: ProjectionYear) -> Double {
    y.withdrawals.filter { $0.accountName == account }.reduce(0) { $0 + $1.amount }
}

private func expectCents(_ actual: Double, _ expected: Double, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(abs(actual - expected) < 0.01, "\(actual) is not \(expected)", sourceLocation: sourceLocation)
}

private let cash = Account(name: "Joint cash", owner: "Alex", type: .nonRegistered, balance: 0, expectedReturn: 0)

// MARK: - RRIF minimums

/// CRA's prescribed factor for age 75 at the start of the year is 5.82%: $5,820 on a $100,000 RRIF.
@Test func aRRIFPaysAtLeastItsMinimumFromThePrescribedFactor() {
    // Born June 1951, Alex is 75 on 1 January 2027.
    let rrif = Account(name: "Alex RRIF", owner: "Alex", type: .rrif, balance: 100_000, expectedReturn: 0)
    let projection = project(plan(alex: person("Alex", born: 1951), accounts: [rrif, cash]),
                             rules: .rules2026, goal: .largestEstate)

    let y = year(projection, 2027)
    expectCents(withdrawn(from: "Alex RRIF", y), 5_820)
    expectCents(y.taxes[0].taxableIncome, 5_820)
    expectCents(y.balances[0].amount, 94_180)
}

/// Below 71 the factor is 1 / (90 − age): 4% at 65.
@Test func aRRIFMinimumBelow71Is1Over90LessTheAge() {
    // Born June 1961, Alex is 65 on 1 January 2027.
    let rrif = Account(name: "Alex RRIF", owner: "Alex", type: .rrif, balance: 100_000, expectedReturn: 0)
    let projection = project(plan(alex: person("Alex", born: 1961), accounts: [rrif, cash]),
                             rules: .rules2026, goal: .largestEstate)

    expectCents(withdrawn(from: "Alex RRIF", year(projection, 2027)), 4_000)
}

/// The minimum is a share of the 1 January balance, before the year's growth.
@Test func theRRIFMinimumIsAShareOfTheJanuaryBalance() {
    let rrif = Account(name: "Alex RRIF", owner: "Alex", type: .rrif, balance: 100_000, expectedReturn: 0.10)
    let projection = project(plan(alex: person("Alex", born: 1951), accounts: [rrif, cash]),
                             rules: .rules2026, goal: .largestEstate)

    // 2027: 5.82% of 100,000; the balance grows to 110,000 first.
    expectCents(withdrawn(from: "Alex RRIF", year(projection, 2027)), 5_820)
    expectCents(year(projection, 2027).balances[0].amount, 104_180)
    // 2028: Alex is 76 on 1 January, 5.98% of 104,180.
    expectCents(withdrawn(from: "Alex RRIF", year(projection, 2028)), 104_180 * 0.0598)
}

@Test func anRRSPBecomesARRIFAfterTheYearItsOwnerTurns71() {
    // Born June 1956, Alex turns 71 in 2027.
    let rrsp = Account(name: "Alex RRSP", owner: "Alex", type: .rrsp, balance: 100_000, expectedReturn: 0)
    let projection = project(plan(alex: person("Alex", born: 1956), accounts: [rrsp, cash]),
                             rules: .rules2026, goal: .largestEstate)

    #expect(year(projection, 2027).balances[0].type == .rrsp)
    #expect(year(projection, 2027).withdrawals.isEmpty)
    #expect(year(projection, 2028).balances[0].type == .rrif)
    // The first minimum uses the factor for 71, his age on 1 January 2028.
    expectCents(withdrawn(from: "Alex RRSP", year(projection, 2028)), 5_280)
    #expect(year(projection, 2028).withdrawals.first?.type == .rrif)
}

@Test func aSpousalRRSPAlsoBecomesARRIF() {
    let spousal = Account(name: "Alex Spousal RRSP", owner: "Alex", type: .spousalRRSP, balance: 100_000, expectedReturn: 0)
    let projection = project(plan(alex: person("Alex", born: 1956), accounts: [spousal, cash]),
                             rules: .rules2026, goal: .largestEstate)

    #expect(year(projection, 2028).balances[0].type == .rrif)
    expectCents(withdrawn(from: "Alex Spousal RRSP", year(projection, 2028)), 5_280)
}

private let flat40k = [SpendingPhase(name: "Go-go", fromAge: 60, toAge: 100, yearlyTarget: 40_000)]

/// A minimum larger than the target needs is taxed and the rest saved as surplus.
@Test func aMinimumAboveTheTargetIsSavedAsSurplus() {
    let rrif = Account(name: "Alex RRIF", owner: "Alex", type: .rrif, balance: 1_000_000, expectedReturn: 0)
    let projection = project(plan(alex: person("Alex", born: 1951), accounts: [rrif, cash], phases: flat40k),
                             rules: .rules2026, goal: .largestEstate)

    let y = year(projection, 2027)
    #expect(y.withdrawals.count == 1)
    expectCents(y.withdrawals[0].amount, 58_200)
    // RRIF income at 65 or over is eligible pension income, so part of it is split to Spouse.
    #expect(y.taxes[0].pensionSplit < 0)
    #expect(y.taxes[1].pensionSplit > 0)
    let tax = y.taxes.reduce(0) { $0 + $1.tax.total }
    let alone = incomeTax(on: TaxableIncome(amount: 58_200, eligiblePensionIncome: 58_200, age: 76), in: 2027,
                          rules: .rules2026, inflationRate: 0)
    #expect(tax < alone.total)
    expectCents(y.afterTaxIncome, 58_200 - tax)
    expectCents(y.surplus, 58_200 - tax - 40_000)
    expectCents(y.balances[1].amount, y.surplus)
}

/// A minimum below the target counts towards it; the rest comes from the same RRIF, shown as one withdrawal.
@Test func aMinimumBelowTheTargetCountsTowardsIt() {
    let rrif = Account(name: "Alex RRIF", owner: "Alex", type: .rrif, balance: 200_000, expectedReturn: 0)
    let projection = project(plan(alex: person("Alex", born: 1951), accounts: [rrif], phases: flat40k),
                             rules: .rules2026, goal: .largestEstate)

    let y = year(projection, 2027)
    #expect(y.withdrawals.count == 1)
    #expect(y.withdrawals[0].amount > 11_640)
    expectCents(y.afterTaxIncome, 40_000)
    expectCents(y.surplus, 0)
}

// MARK: - LIRAs and LIFs

@Test func aLIRATakesNoContributions() {
    // Alex is 50 and still working, with plenty of RRSP and TFSA room he isn't given.
    let alex = person("Alex", born: 1976, retires: 2040)
    let lira = Account(name: "Alex LIRA", owner: "Alex", type: .lira, balance: 50_000, expectedReturn: 0)
    var p = plan(alex: alex, accounts: [lira, cash])
    p.recurringContributions = [RecurringContribution(name: "Savings", amount: 10_000, frequency: .yearly, spouse: "Alex")]
    p.oneTimeEvents = [OneTimeEvent(name: "Gift", date: CalendarDate(2027, 3, 1), amount: 5_000, direction: .moneyIn,
                                    account: "Alex LIRA")]
    let projection = project(p, rules: .rules2026, goal: .largestEstate)

    let y = year(projection, 2027)
    #expect(y.balances[0].amount == 50_000)
    #expect(y.balances[0].contributed == 0)
    #expect(y.balances[1].amount == 15_000)
}

/// A LIRA is locked until it becomes a LIF: never drawn on, even when the target falls short.
@Test func aLIRAIsNeverDrawnOn() {
    // Alex is 50, retired, and too young for a LIF.
    let lira = Account(name: "Alex LIRA", owner: "Alex", type: .lira, balance: 500_000, expectedReturn: 0)
    let projection = project(plan(alex: person("Alex", born: 1976), accounts: [lira], phases:
                                  [SpendingPhase(name: "All", fromAge: 50, toAge: 100, yearlyTarget: 40_000)]),
                             rules: .rules2026, goal: .largestEstate)

    let y = year(projection, 2027)
    #expect(y.withdrawals.isEmpty)
    #expect(y.balances[0].type == .lira)
    #expect(y.shortfall == 40_000)
}

/// Born June 1971, Alex turns 55 in 2026 and 56 in 2027; he retired in 2020, so his LIRA becomes a LIF
/// on 1 January 2027. A LIF pays no minimum in the year it opens, and never more than its maximum.
@Test func aLIRABecomesALIFOnceItsOwnerIsRetiredAnd55AndPaysUpToTheOntarioMaximum() {
    let lira = Account(name: "Alex LIRA", owner: "Alex", type: .lira, balance: 100_000, expectedReturn: 0)
    let projection = project(plan(alex: person("Alex", born: 1971), accounts: [lira], phases:
                                  [SpendingPhase(name: "All", fromAge: 50, toAge: 100, yearlyTarget: 40_000)]),
                             rules: .rules2026, goal: .largestEstate)

    let y = year(projection, 2027)
    #expect(y.balances[0].type == .lif)
    // Alex is 55 on 1 January 2027: Ontario's 2026 maximum is 6.5070% of the balance.
    expectCents(withdrawn(from: "Alex LIRA", y), 6_507)
    #expect(y.shortfall > 0)
}

@Test func aLIRAWaitsForItsOwnersRetirement() {
    // Alex is 60 but works until 2030.
    let lira = Account(name: "Alex LIRA", owner: "Alex", type: .lira, balance: 100_000, expectedReturn: 0)
    let projection = project(plan(alex: person("Alex", born: 1966, retires: 2030), accounts: [lira]),
                             rules: .rules2026, goal: .largestEstate)

    #expect(year(projection, 2029).balances[0].type == .lira)
    #expect(year(projection, 2030).balances[0].type == .lif)
}

@Test func aLIRABecomesALIFAfterTheYearItsOwnerTurns71EvenIfStillWorking() {
    let lira = Account(name: "Alex LIRA", owner: "Alex", type: .lira, balance: 100_000, expectedReturn: 0)
    let projection = project(plan(alex: person("Alex", born: 1956, retires: 2040), accounts: [lira, cash]),
                             rules: .rules2026, goal: .largestEstate)

    #expect(year(projection, 2027).balances[0].type == .lira)
    #expect(year(projection, 2028).balances[0].type == .lif)
    #expect(year(projection, 2028).withdrawals.isEmpty) // no minimum in the year it opens
    // Before the First Spending Year nothing is drawn or taxed, not even a minimum (ADR 0003).
    #expect(year(projection, 2029).withdrawals.isEmpty)
    // 2040, Alex's retirement year: the RRIF minimum for 83 on 1 January (7.71%).
    expectCents(withdrawn(from: "Alex LIRA", year(projection, 2040)), 7_710)
}

@Test func aLIFPaysAtLeastTheRRIFMinimum() {
    let lif = Account(name: "Alex LIF", owner: "Alex", type: .lif, balance: 100_000, expectedReturn: 0)
    let projection = project(plan(alex: person("Alex", born: 1951), accounts: [lif, cash]),
                             rules: .rules2026, goal: .largestEstate)

    expectCents(withdrawn(from: "Alex LIF", year(projection, 2027)), 5_820)
}

/// Ontario's maximum is the greater of the table share and last year's investment returns.
@Test func theLIFMaximumIsTheTableShareOrLastYearsReturnsIfMore() {
    // Alex is 70 on 1 January 2027: the table says 8.2250%.
    let modest = Account(name: "Alex LIF", owner: "Alex", type: .lif, balance: 100_000, expectedReturn: 0.03)
    let table = project(plan(alex: person("Alex", born: 1956), accounts: [modest], phases: flat40k),
                        rules: .rules2026, goal: .largestEstate)
    expectCents(withdrawn(from: "Alex LIF", year(table, 2027)), 8_225)

    let growth = Account(name: "Alex LIF", owner: "Alex", type: .lif, balance: 100_000, expectedReturn: 0.10)
    let returns = project(plan(alex: person("Alex", born: 1956), accounts: [growth], phases: flat40k),
                          rules: .rules2026, goal: .largestEstate)
    expectCents(withdrawn(from: "Alex LIF", year(returns, 2027)), 10_000)
}

// MARK: - Capital gains on Non-registered withdrawals

private let all10k = [SpendingPhase(name: "All", fromAge: 60, toAge: 100, yearlyTarget: 10_000)]

/// $100,000 with a $60,000 Cost Base is 40% gain: a $10,000 withdrawal realizes $4,000 of gain, and half
/// of that, $2,000, is taxable income.
@Test func nonRegisteredWithdrawalsAreTaxedOnTheGainAboveCostBaseAtTheInclusionRate() {
    let account = Account(name: "Joint cash", owner: "Alex", type: .nonRegistered, balance: 100_000, expectedReturn: 0,
                          costBase: 60_000)
    let projection = project(plan(alex: person("Alex", born: 1958), accounts: [account], phases: all10k),
                             rules: .rules2026, goal: .largestEstate)

    let y = year(projection, 2027)
    // $2,000 of income is under the basic personal amount, so no tax and no gross-up.
    expectCents(y.withdrawals[0].amount, 10_000)
    expectCents(y.withdrawals[0].capitalGain, 4_000)
    expectCents(y.taxes[0].taxableIncome, 2_000)
    // Average cost: the withdrawal takes 60% of its amount out of the Cost Base.
    expectCents(y.balances[0].costBase ?? -1, 54_000)
}

@Test func growthIsGainAndNewMoneyAddsToCostBase() {
    // All Cost Base at the Snapshot, growing 10%: 2027 opens at 110,000 with a 100,000 Cost Base.
    let account = Account(name: "Joint cash", owner: "Alex", type: .nonRegistered, balance: 100_000, expectedReturn: 0.10,
                          costBase: 100_000)
    var p = plan(alex: person("Alex", born: 1958), accounts: [account], phases: all10k)
    p.oneTimeEvents = [OneTimeEvent(name: "Gift", date: CalendarDate(2027, 3, 1), amount: 10_000, direction: .moneyIn)]
    let projection = project(p, rules: .rules2026, goal: .largestEstate)

    let y = year(projection, 2027)
    // The gift lands first: 120,000 with a 110,000 Cost Base, so 1/12 of the withdrawal is gain.
    expectCents(y.withdrawals[0].capitalGain, 10_000 / 12)
    expectCents(y.taxes[0].taxableIncome, 10_000 / 24)
    expectCents(y.balances[0].costBase ?? -1, 110_000 - 10_000 * 11 / 12)
}

/// Large gains are taxed, so the withdrawal is grossed up to leave the target after tax.
@Test func taxableGainsAreGrossedUp() {
    // Almost all gain, a $100,000 target: about $50,000 of taxable income.
    let account = Account(name: "Joint cash", owner: "Alex", type: .nonRegistered, balance: 2_000_000, expectedReturn: 0,
                          costBase: 0)
    let phases = [SpendingPhase(name: "All", fromAge: 60, toAge: 100, yearlyTarget: 100_000)]
    let projection = project(plan(alex: person("Alex", born: 1958), accounts: [account], phases: phases),
                             rules: .rules2026, goal: .largestEstate)

    let y = year(projection, 2027)
    let drawn = y.withdrawals[0].amount
    let tax = incomeTax(on: TaxableIncome(amount: drawn / 2, age: 69), in: 2027, rules: .rules2026, inflationRate: 0)
    #expect(tax.total > 0)
    expectCents(drawn - tax.total, 100_000)
    expectCents(y.afterTaxIncome, 100_000)
}

/// Plan files from before Cost Base have none: the Snapshot balance counts as all Cost Base.
@Test func withoutACostBaseTheSnapshotBalanceIsAllCostBase() {
    let account = Account(name: "Joint cash", owner: "Alex", type: .nonRegistered, balance: 100_000, expectedReturn: 0)
    let projection = project(plan(alex: person("Alex", born: 1958), accounts: [account], phases: all10k),
                             rules: .rules2026, goal: .largestEstate)

    let y = year(projection, 2027)
    #expect(y.withdrawals[0].capitalGain == 0)
    #expect(y.taxes[0].taxableIncome == 0)
    #expect(year(projection, 2026).balances[0].costBase == 100_000)
}

@Test func onlyNonRegisteredAccountsHaveACostBase() {
    let tfsa = Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 100_000, expectedReturn: 0, costBase: 50_000)
    let projection = project(plan(alex: person("Alex", born: 1958), accounts: [tfsa]), rules: .rules2026, goal: .largestEstate)
    #expect(projection.years[0].balances[0].costBase == nil)
}

// MARK: - Rules

@Test func everyWithdrawalRuleHasASourceAndTheTablesAreComplete() {
    let w = Rules.rules2026.withdrawals
    for value in w.allValues {
        #expect(value.source.hasPrefix("https://"), "\(value.value) has no source link")
        #expect(!value.indexed)
    }
    #expect(w.rrifMinimumFactors.map(\.age) == Array(71...95))
    #expect(w.lifMaximumFactors.map(\.age) == Array(55...89))
    #expect(w.lifMaximumFactors.last?.factor.value == 1)
    #expect(w.capitalGainsInclusionRate.value == 0.5)
}

// MARK: - Cash Flow and tax lines

@Test func aRRIFMinimumShowsInTheCashFlowApartFromTheRestOfTheWithdrawal() {
    let rrif = Account(name: "Alex RRIF", owner: "Alex", type: .rrif, balance: 200_000, expectedReturn: 0)
    let projection = project(plan(alex: person("Alex", born: 1951), accounts: [rrif], phases: flat40k),
                             rules: .rules2026, goal: .largestEstate)

    let y = year(projection, 2027)
    let minimum = y.cashFlow.moneyIn.filter { $0.kind == .minimumWithdrawal }
    let extra = y.cashFlow.moneyIn.filter { $0.kind == .withdrawal }
    #expect(minimum.map(\.label) == ["Alex RRIF"])
    #expect(minimum.first?.accountType == .rrif)
    expectCents(minimum.first?.amount ?? 0, 11_640) // 5.82% of 200,000
    expectCents((minimum.first?.amount ?? 0) + (extra.first?.amount ?? 0), y.withdrawals[0].amount)
    expectCents(y.withdrawals[0].minimum, 11_640)
}

/// When capital gains are the only income, all of the tax is tax on capital gains.
@Test func taxOnCapitalGainsIsItsOwnTaxLine() {
    let account = Account(name: "Joint cash", owner: "Alex", type: .nonRegistered, balance: 2_000_000, expectedReturn: 0,
                          costBase: 0)
    let phases = [SpendingPhase(name: "All", fromAge: 60, toAge: 100, yearlyTarget: 100_000)]
    let projection = project(plan(alex: person("Alex", born: 1958), accounts: [account], phases: phases),
                             rules: .rules2026, goal: .largestEstate)

    let y = year(projection, 2027)
    let lines = y.taxLines(for: nil)
    #expect(lines.map(\.kind) == [.federal, .provincial, .capitalGains, .oasRecovery])
    let total = y.taxes.reduce(0) { $0 + $1.tax.total }
    #expect(total > 0)
    expectCents(lines[2].amount, total)
    expectCents(lines[0].amount, 0)
    expectCents(lines[1].amount, 0)
    expectCents(lines.reduce(0) { $0 + $1.amount }, total)
}

// MARK: - The final return

/// Non-registered money left at the end is deemed sold: the gain above Cost Base is a capital gain on
/// the final return of the Spouse who lives longest (Spouse, to 2070), half of it taxable.
@Test func gainsLeftInNonRegisteredAccountsAreTaxedOnTheFinalReturn() {
    let account = Account(name: "Joint cash", owner: "Alex", type: .nonRegistered, balance: 300_000, expectedReturn: 0,
                          costBase: 100_000)
    let projection = project(plan(alex: person("Alex", born: 1958), accounts: [account]), rules: .rules2026,
                             goal: .largestEstate)

    #expect(projection.years.last?.year == 2070)
    let tax = incomeTax(on: TaxableIncome(amount: 100_000, age: 95), in: 2070, rules: .rules2026, inflationRate: 0)
    expectCents(projection.afterTaxEstate, 300_000 - tax.total)
}

@Test func lockedInMoneyLeftAtTheEndIsTaxedOnTheFinalReturn() {
    // Growing faster than its minimums, so money is still in it at the end.
    let lira = Account(name: "Alex LIRA", owner: "Alex", type: .lira, balance: 100_000, expectedReturn: 0.25)
    let projection = project(plan(alex: person("Alex", born: 1958), accounts: [lira, cash]), rules: .rules2026,
                             goal: .largestEstate)

    let left = projection.years.last!.balances[0].amount
    #expect(left > 0)
    #expect(projection.afterTaxEstate < projection.endingBalance)
}
