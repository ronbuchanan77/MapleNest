import Testing
import MapleNestEngine

// The Stress Test: many runs of the Projection with yearly returns varied around each Account's
// Expected Return. Run counts stay small because debug-build Projections are slow.

/// Alex, retired, draws on one RRSP (a RRIF from 2030) from 2026 to 95; Spouse is younger with no benefits. With no
/// inflation, `target` a year is funded at the Expected Return when the RRSP is large enough.
private func retiredPlan(balance: Double, target: Double, volatility: Double) -> Plan {
    let alex = Spouse(name: "Alex", birthDate: CalendarDate(1958, 6, 10), retirementDate: CalendarDate(2020, 1, 1),
                     planEndAge: 95, oasResidenceYears: 0)
    let spouse = Spouse(name: "Spouse", birthDate: CalendarDate(1960, 3, 1), retirementDate: CalendarDate(2020, 1, 1),
                        planEndAge: 90, oasResidenceYears: 0)
    var plan = Plan(
        startYear: 2026, spouses: [alex, spouse],
        // The empty Non-registered Account keeps RRIF minimums beyond the target, rather than leaving them unplaced.
        accounts: [Account(name: "Alex RRSP", owner: "Alex", type: .rrsp, balance: balance, expectedReturn: 0.05),
                   Account(name: "Joint cash", owner: "Alex", type: .nonRegistered, balance: 0, expectedReturn: 0.05)],
        inflationRate: 0,
        spendingPhases: [SpendingPhase(name: "Go-go", fromAge: 68, toAge: 95, yearlyTarget: target)]
    )
    plan.volatility = volatility
    return plan
}

@Test func theSameInputsAndSeedGiveIdenticalResults() {
    let plan = retiredPlan(balance: 600_000, target: 40_000, volatility: 0.12)

    let first = stressTest(plan, rules: .rules2026, runs: 12, seed: 7)
    let second = stressTest(plan, rules: .rules2026, runs: 12, seed: 7)

    #expect(first == second)
    #expect(first.runs == 12)
    // Another seed draws other markets.
    #expect(stressTest(plan, rules: .rules2026, runs: 12, seed: 8) != first)
}

@Test func zeroVolatilityGivesTheDeterministicProjectionAndFullSuccessWhenFunded() {
    let plan = retiredPlan(balance: 1_000_000, target: 40_000, volatility: 0)
    let projection = project(plan, rules: .rules2026, goal: .largestEstate)
    #expect(projection.moneyLasts)

    let stress = stressTest(plan, rules: .rules2026, strategy: projection.strategy, runs: 5, seed: 7)

    #expect(stress.successRate == 1)
    #expect(stress.years.map(\.year) == projection.years.map(\.year))
    #expect(stress.years.map(\.ages) == projection.years.map(\.ages))
    for (band, year) in zip(stress.years, projection.years) {
        #expect(band.netWorth == Array(repeating: year.netWorth, count: 5))
    }
}

@Test func zeroVolatilityGivesNoSuccessWhenThePlanRunsShort() {
    let plan = retiredPlan(balance: 200_000, target: 40_000, volatility: 0)
    #expect(!project(plan, rules: .rules2026, goal: .largestEstate).moneyLasts)

    #expect(stressTest(plan, rules: .rules2026, runs: 5, seed: 7).successRate == 0)
}

@Test func volatilitySpreadsTheOutcomesAroundTheProjection() {
    // At 5% the RRSP funds the target with little to spare, so bad markets run short and good ones don't.
    let plan = retiredPlan(balance: 900_000, target: 40_000, volatility: 0.15)
    let projection = project(plan, rules: .rules2026, goal: .largestEstate)
    #expect(projection.moneyLasts)

    let stress = stressTest(plan, rules: .rules2026, runs: 40, seed: 7)

    let rate = try! #require(stress.successRate)
    #expect(rate > 0 && rate < 1)
    // The Snapshot year has already happened, so every run starts from the same balance.
    #expect(stress.years[0].netWorth == Array(repeating: 900_000, count: 5))
    let year20 = stress.years[20]
    #expect(year20.p10 < year20.p25 && year20.p25 < year20.median)
    #expect(year20.median < year20.p75 && year20.p75 < year20.p90)
    // Checked at year 10: later, taxed RRIF minimums trim the best runs' net worth, pushing the
    // Projection towards the top of the spread.
    let year10 = stress.years[10]
    #expect(year10.p10 < projection.years[10].netWorth && projection.years[10].netWorth < year10.p90)
}

@Test func theBandsCanBeReadInTodaysDollars() {
    var plan = retiredPlan(balance: 1_000_000, target: 40_000, volatility: 0)
    plan.inflationRate = 0.02
    let projection = project(plan, rules: .rules2026, goal: .largestEstate)
    // The Stress Test keeps the Projection's Withdrawal Strategy.
    let stress = stressTest(plan, rules: .rules2026, strategy: projection.strategy, runs: 3, seed: 7)

    let today = stress.valued(in: .today)

    #expect(abs(today.years[10].median - projection.valued(in: .today).years[10].netWorth) < 0.01)
    #expect(stress.valued(in: .future) == stress)
}

@Test func aPlanWithNoSpendingPhasesHasNoSuccessRate() {
    var plan = retiredPlan(balance: 500_000, target: 40_000, volatility: 0.1)
    plan.spendingPhases = []

    #expect(stressTest(plan, rules: .rules2026, runs: 3, seed: 7).successRate == nil)
}

@Test func aSpendingGoalThePlanCannotFundFailsEveryRun() {
    // The Spending Phase alone is funded; a one-off goal far bigger than the RRSP is not.
    var plan = retiredPlan(balance: 1_000_000, target: 40_000, volatility: 0)
    plan.spendingGoals = [SpendingGoal(name: "Cottage", amount: 5_000_000, fromAge: 80)]

    #expect(stressTest(plan, rules: .rules2026, runs: 3, seed: 7).successRate == 0)
}
