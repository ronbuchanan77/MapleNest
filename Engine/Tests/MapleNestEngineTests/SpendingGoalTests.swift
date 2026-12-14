import Testing
import Foundation
import MapleNestEngine

// Spending Goals on top of the Spending Phases, and the Legacy Target against the after-tax estate.
// Returns and inflation are zero unless a test says otherwise, so amounts can be checked by hand.

/// Alex turns 69 in 2027 and is already retired; the plan runs to 2053 (his 95).
private let alex = Spouse(name: "Alex", birthDate: CalendarDate(1958, 6, 10), retirementDate: CalendarDate(2020, 1, 1),
                         planEndAge: 95, oasResidenceYears: 0)
private let spouse = Spouse(name: "Spouse", birthDate: CalendarDate(1960, 3, 1), retirementDate: CalendarDate(2020, 1, 1),
                            planEndAge: 90, oasResidenceYears: 0)
private let flat40k = [SpendingPhase(name: "Go-go", fromAge: 60, toAge: 100, yearlyTarget: 40_000)]

private func plan(accounts: [Account], goals: [SpendingGoal] = [], legacy: Double? = nil, inflation: Double = 0) -> Plan {
    var plan = Plan(startYear: 2026, spouses: [alex, spouse], accounts: accounts, inflationRate: inflation,
                    spendingPhases: flat40k)
    plan.spendingGoals = goals
    plan.legacyTarget = legacy
    return plan
}

private let bigTFSA = Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 5_000_000, expectedReturn: 0)

private func year(_ projection: Projection, _ year: Int) -> ProjectionYear {
    projection.years.first { $0.year == year }!
}

private func expectCents(_ actual: Double, _ expected: Double, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(abs(actual - expected) < 0.01, "\(actual) is not \(expected)", sourceLocation: sourceLocation)
}

// MARK: - Spending Goals land in the right years

/// A car every 8 years from 70 to 90: ages 70, 78, 86 (2028, 2036, 2044), and not at 94.
@Test func aRepeatingSpendingGoalLandsEveryNYearsBetweenItsAgesBothIncluded() {
    let car = SpendingGoal(name: "Car", amount: 45_000, fromAge: 70, toAge: 90, everyYears: 8)
    let projection = project(plan(accounts: [bigTFSA], goals: [car]), rules: .rules2026, goal: .largestEstate)

    let goalYears = projection.years.filter { $0.spendingGoals > 0 }.map(\.year)
    #expect(goalYears == [2028, 2036, 2044])
    #expect(year(projection, 2036).spendingGoals == 45_000)
    #expect(year(projection, 2036).target == 85_000)
    #expect(year(projection, 2037).target == 40_000)
}

@Test func aOneOffSpendingGoalLandsOnceAtItsAge() {
    let trip = SpendingGoal(name: "Big trip", amount: 30_000, fromAge: 72)
    let projection = project(plan(accounts: [bigTFSA], goals: [trip]), rules: .rules2026, goal: .largestEstate)

    #expect(projection.years.filter { $0.spendingGoals > 0 }.map(\.year) == [2030])
}

/// Goals in the same year add up, and every year from 70 to 72 means an every-year goal.
@Test func spendingGoalsInTheSameYearAddUp() {
    let goals = [
        SpendingGoal(name: "Travel", amount: 10_000, fromAge: 70, toAge: 72, everyYears: 1),
        SpendingGoal(name: "Gift", amount: 5_000, fromAge: 71),
    ]
    let projection = project(plan(accounts: [bigTFSA], goals: goals), rules: .rules2026, goal: .largestEstate)

    #expect(year(projection, 2028).spendingGoals == 10_000)
    #expect(year(projection, 2029).spendingGoals == 15_000)
    #expect(year(projection, 2030).spendingGoals == 10_000)
    #expect(year(projection, 2031).spendingGoals == 0)
}

/// Goal amounts are today's dollars, grown by the Inflation Rate like the phase targets.
@Test func spendingGoalsGrowWithInflation() {
    let trip = SpendingGoal(name: "Big trip", amount: 10_000, fromAge: 70)
    let projection = project(plan(accounts: [bigTFSA], goals: [trip], inflation: 0.02), rules: .rules2026,
                             goal: .largestEstate)

    expectCents(year(projection, 2028).spendingGoals, 10_000 * 1.02 * 1.02)
}

// MARK: - Spending Goals are funded after tax and count in Shortfall and Funded Percent

/// An RRSP withdrawal is grossed up so the goal arrives after tax, on top of the phase target.
@Test func spendingGoalsAreFundedAfterTax() {
    let rrsp = Account(name: "Alex RRSP", owner: "Alex", type: .rrsp, balance: 2_000_000, expectedReturn: 0)
    let trip = SpendingGoal(name: "Big trip", amount: 30_000, fromAge: 70)
    let projection = project(plan(accounts: [rrsp], goals: [trip]), rules: .rules2026, goal: .largestEstate)

    let y = year(projection, 2028)
    let drawn = y.withdrawals[0].amount
    let tax = incomeTax(on: TaxableIncome(amount: drawn, age: 70), in: 2028, rules: .rules2026, inflationRate: 0)
    expectCents(drawn - tax.total, 70_000)
    expectCents(y.afterTaxIncome, 70_000)
    #expect(y.shortfall == 0)
}

/// 100,000 in a TFSA funds the 40,000 phase target in 2027 and 2028, leaving 20,000 against 2029's
/// 70,000 (the phase plus the 30,000 goal): 50,000 short, and the money runs out at 71.
@Test func anUnfundedSpendingGoalIsAShortfall() {
    let tfsa = Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 100_000, expectedReturn: 0)
    let trip = SpendingGoal(name: "Big trip", amount: 30_000, fromAge: 71)
    let projection = project(plan(accounts: [tfsa], goals: [trip]), rules: .rules2026, goal: .largestEstate)

    expectCents(year(projection, 2029).shortfall, 50_000)
    #expect(projection.runOutAge == 71)
}

/// A plan exactly funded without the goal is less than fully funded with it: the Funded Percent
/// scales the goals along with the phases.
@Test func spendingGoalsCountInTheFundedPercent() {
    // 2027 to 2053 is 27 years of 40,000: 1,080,000. A 120,000 goal makes 1,200,000 planned.
    let tfsa = Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 1_080_000, expectedReturn: 0)
    let goal = SpendingGoal(name: "Gift", amount: 120_000, fromAge: 94)
    let without = project(plan(accounts: [tfsa]), rules: .rules2026, goal: .largestEstate)
    let with = project(plan(accounts: [tfsa], goals: [goal]), rules: .rules2026, goal: .largestEstate)

    #expect(abs((without.fundedPercent ?? 0) - 1) < 0.001)
    #expect(abs((with.fundedPercent ?? 0) - 0.9) < 0.001)
}

/// Spending starts at the Reference Spouse's Retirement Date, so a goal before it is not funded.
@Test func spendingGoalsBeforeRetirementAreLeftOut() {
    var p = plan(accounts: [bigTFSA], goals: [SpendingGoal(name: "Car", amount: 45_000, fromAge: 69)])
    p.spouses[0].retirementDate = CalendarDate(2028, 7, 1)
    let projection = project(p, rules: .rules2026, goal: .largestEstate)

    #expect(year(projection, 2027).spendingGoals == 0)
    #expect(year(projection, 2027).target == 0)
}

// MARK: - The after-tax estate and the Legacy Target

/// A TFSA passes on tax-free, so the after-tax estate is what is left in it.
@Test func aTFSALeftAtTheEndIsAllEstate() {
    let tfsa = Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 1_500_000, expectedReturn: 0)
    let projection = project(plan(accounts: [tfsa]), rules: .rules2026, goal: .largestEstate)

    // 27 years of 40,000 is 1,080,000 drawn.
    expectCents(projection.endingBalance, 420_000)
    expectCents(projection.afterTaxEstate, 420_000)
}

/// What is left in a RRIF at the end is income on the final return of the Spouse who lives
/// longest (Alex, to 2053), on top of that year's income. Spouse's RRSP became a RRIF at 72 and paid
/// its minimums along the way (saved as surplus into the TFSA).
@Test func registeredMoneyLeftAtTheEndIsTaxedOnTheFinalReturn() {
    let tfsa = Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 1_080_000, expectedReturn: 0)
    let rrsp = Account(name: "Spouse RRSP", owner: "Spouse", type: .rrsp, balance: 3_000_000, expectedReturn: 0)
    let projection = project(plan(accounts: [tfsa, rrsp]), rules: .rules2026, goal: .largestEstate)

    let last = projection.years.last!
    #expect(last.year == 2053)
    let left = last.balances[1].amount
    #expect(last.balances[1].type == .rrif)
    #expect(left > 100_000)
    let ronsIncome = last.taxes[0].taxableIncome
    let with = incomeTax(on: TaxableIncome(amount: ronsIncome + left, age: 95), in: 2053, rules: .rules2026, inflationRate: 0)
    let without = incomeTax(on: TaxableIncome(amount: ronsIncome, age: 95), in: 2053, rules: .rules2026, inflationRate: 0)
    expectCents(projection.afterTaxEstate, projection.endingBalance - (with.total - without.total))
    #expect(with.total - without.total > 30_000)
}

@Test func theLegacyTargetIsMetWhenTheAfterTaxEstateReachesIt() {
    let tfsa = Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 1_500_000, expectedReturn: 0)

    #expect(project(plan(accounts: [tfsa], legacy: 420_000), rules: .rules2026, goal: .largestEstate).legacyTargetMet == true)
    #expect(project(plan(accounts: [tfsa], legacy: 420_001), rules: .rules2026, goal: .largestEstate).legacyTargetMet == false)
    #expect(project(plan(accounts: [tfsa]), rules: .rules2026, goal: .largestEstate).legacyTargetMet == nil)
}

/// The Legacy Target is in today's dollars; the estate at the end is in that year's dollars.
@Test func theLegacyTargetGrowsWithInflationToTheEndOfThePlan() {
    let tfsa = Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 3_000_000, expectedReturn: 0)
    let projection = project(plan(accounts: [tfsa], legacy: 100_000, inflation: 0.02), rules: .rules2026,
                             goal: .largestEstate)

    let grown = 100_000 * pow(1.02, 27.0)
    expectCents(projection.legacyTarget ?? 0, grown)
    expectCents(projection.valued(in: .today).legacyTarget ?? 0, 100_000)
    expectCents(projection.valued(in: .today).afterTaxEstate, projection.afterTaxEstate / pow(1.02, 27.0))
}

/// Scenarios compare the estate after the final return.
@Test func theHeadlineEstateIsAfterTax() {
    let cash = Account(name: "Joint cash", owner: "Alex", type: .nonRegistered, balance: 1_080_000, expectedReturn: 0)
    let rrsp = Account(name: "Spouse RRSP", owner: "Spouse", type: .rrsp, balance: 300_000, expectedReturn: 0)
    let projection = project(plan(accounts: [cash, rrsp]), rules: .rules2026, goal: .largestEstate)

    #expect(HeadlineNumbers(projection).estate == projection.afterTaxEstate)
}

// MARK: - Spending Goals in the Cash Flow

@Test func spendingGoalsAreTheirOwnMoneyOutInTheCashFlow() {
    let trip = SpendingGoal(name: "Big trip", amount: 30_000, fromAge: 70)
    let projection = project(plan(accounts: [bigTFSA], goals: [trip]), rules: .rules2026, goal: .largestEstate)

    let flow = year(projection, 2028).cashFlow
    #expect(flow.moneyOut == [
        CashFlowItem(kind: .spending, label: "Spending", amount: 40_000),
        CashFlowItem(kind: .spendingGoal, label: "Spending Goals", amount: 30_000),
    ])
    #expect(year(projection, 2029).cashFlow.moneyOut.map(\.kind) == [.spending])
    #expect(projection.lifetimeTotals(for: nil).spending == 27 * 40_000 + 30_000)
}

/// A short year funds the Spending Phase first; the Spending Goals take the Shortfall.
@Test func aShortYearShortchangesTheSpendingGoalsFirst() {
    let tfsa = Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 100_000, expectedReturn: 0)
    let trip = SpendingGoal(name: "Big trip", amount: 30_000, fromAge: 71)
    let projection = project(plan(accounts: [tfsa], goals: [trip]), rules: .rules2026, goal: .largestEstate)

    // 20,000 is left for 2029: all of it goes to the phase target.
    #expect(year(projection, 2029).cashFlow.moneyOut == [CashFlowItem(kind: .spending, label: "Spending", amount: 20_000)])
}
