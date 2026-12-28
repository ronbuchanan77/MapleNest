import Testing
import MapleNestEngine

/// Alex (born 1970) retires on 1 July 2030; Spouse (born 1976) on 1 April 2032.
/// Returns are zero unless a test says otherwise, so balances can be checked by hand. Alex has
/// plenty of RRSP room, and Spouse none, so Alex's savings land in his RRSP; One-time Events are
/// placed with Non-registered first, so these tests are about timing, not Allocation.
private func savingPlan(contributions: [RecurringContribution] = [], events: [OneTimeEvent] = []) -> Plan {
    var plan = Plan(
        startYear: 2026,
        spouses: [
            Spouse(name: "Alex", birthDate: CalendarDate(1970, 5, 10), retirementDate: CalendarDate(2030, 7, 1)),
            Spouse(name: "Spouse", birthDate: CalendarDate(1976, 9, 3), retirementDate: CalendarDate(2032, 4, 1)),
        ],
        accounts: [
            Account(name: "Alex RRSP", owner: "Alex", type: .rrsp, balance: 100_000, expectedReturn: 0),
            Account(name: "Spouse TFSA", owner: "Spouse", type: .tfsa, balance: 50_000, expectedReturn: 0),
            Account(name: "Joint cash", owner: "Alex", type: .nonRegistered, balance: 10_000, expectedReturn: 0),
        ],
        inflationRate: 0.02,
        recurringContributions: contributions,
        oneTimeEvents: events
    )
    plan.contributionRoom = [ContributionRoom(spouse: "Alex", rrspDeductionLimit: 1_000_000)]
    if !events.isEmpty { plan.allocationOrder = [.nonRegistered] }
    return plan
}

private func balance(_ projection: Projection, _ year: Int, _ account: String) -> Double {
    projection.years.first { $0.year == year }!.balances.first { $0.accountName == account }!.amount
}

@Test func aMonthlyContributionStopsAtTheSpousesRetirementDate() {
    let plan = savingPlan(contributions: [
        RecurringContribution(name: "Alex's savings", amount: 1_000, frequency: .monthly, spouse: "Alex")
    ])
    let projection = project(plan, rules: .rules2026, strategy: .nonRegisteredFirst)

    // The Snapshot year shows the Snapshot. Each later year adds 12 × 1,000 until 2030.
    #expect(balance(projection, 2026, "Alex RRSP") == 100_000)
    #expect(balance(projection, 2027, "Alex RRSP") == 112_000)
    #expect(balance(projection, 2029, "Alex RRSP") == 136_000)
    // Alex retires on 1 July 2030: January to June is six months of saving.
    #expect(balance(projection, 2030, "Alex RRSP") == 142_000)
    // Nothing after the Retirement Date.
    #expect(balance(projection, 2031, "Alex RRSP") == 142_000)
    #expect(balance(projection, 2040, "Alex RRSP") == 142_000)
    #expect(projection.years.first { $0.year == 2030 }!.contributions == 6_000)
    #expect(projection.years.first { $0.year == 2031 }!.contributions == 0)
}

@Test func eachSpousesContributionStopsAtTheirOwnRetirementDate() {
    let plan = savingPlan(contributions: [
        RecurringContribution(name: "Alex's savings", amount: 12_000, frequency: .yearly, spouse: "Alex"),
        RecurringContribution(name: "Spouse's savings", amount: 6_000, frequency: .yearly, spouse: "Spouse"),
    ])
    let projection = project(plan, rules: .rules2026, goal: .largestEstate)
    let saved = { (year: Int) in projection.years.first { $0.year == year }!.contributions }

    // Both save 18,000 a year in 2027 to 2029.
    #expect(saved(2029) == 18_000)
    // Alex retires on 1 July 2030: half of his 12,000 plus Spouse's 6,000.
    #expect(saved(2030) == 12_000)
    // Between the two Retirement Dates only Spouse is saving.
    #expect(saved(2031) == 6_000)
    // Spouse retires on 1 April 2032: January to March.
    #expect(saved(2032) == 1_500)
    #expect(saved(2033) == 0)
    #expect(projection.years.first { $0.year == 2033 }!.netWorth == 160_000 + 3 * 18_000 + 12_000 + 6_000 + 1_500)
}

@Test func aYearlyIncreaseGrowsTheContributionEachYear() {
    let plan = savingPlan(contributions: [
        RecurringContribution(name: "Alex's savings", amount: 1_000, frequency: .monthly, yearlyIncrease: 0.10,
                              spouse: "Alex")
    ])
    let projection = project(plan, rules: .rules2026, goal: .largestEstate)
    let saved = { (year: Int) in projection.years.first { $0.year == year }!.contributions }

    // 1,000 a month in the Snapshot year, 10% more each year after: hand-calculated.
    #expect(abs(saved(2027) - 13_200) < 0.005)  // 12,000 × 1.1
    #expect(abs(saved(2028) - 14_520) < 0.005)  // 12,000 × 1.21
    #expect(abs(saved(2029) - 15_972) < 0.005)  // 12,000 × 1.331
    #expect(abs(saved(2030) - 8_784.60) < 0.005)  // 12,000 × 1.4641 × 6/12
}

@Test func contributionsGrowWithTheAccountFromTheYearAfterTheyAreSaved() {
    var plan = savingPlan(contributions: [
        RecurringContribution(name: "Alex's savings", amount: 10_000, frequency: .yearly, spouse: "Alex")
    ])
    plan.accounts[0].expectedReturn = 0.05
    let projection = project(plan, rules: .rules2026, goal: .largestEstate)

    // 2027: 100,000 × 1.05 + 10,000 = 115,000. 2028: 115,000 × 1.05 + 10,000 = 130,750.
    #expect(abs(balance(projection, 2027, "Alex RRSP") - 115_000) < 0.005)
    #expect(abs(balance(projection, 2028, "Alex RRSP") - 130_750) < 0.005)
}

@Test func aOneTimeEventLandsInTheYearOfItsDate() {
    let plan = savingPlan(events: [
        OneTimeEvent(name: "Inheritance", date: CalendarDate(2034, 11, 20), amount: 200_000, direction: .moneyIn),
        OneTimeEvent(name: "New roof", date: CalendarDate(2029, 3, 1), amount: 25_000, direction: .moneyOut),
    ])
    let projection = project(plan, rules: .rules2026, strategy: .nonRegisteredFirst)
    let year = { (y: Int) in projection.years.first { $0.year == y }! }

    // Without a pinned Account, money lands by the Allocation order: here Non-registered first.
    #expect(balance(projection, 2028, "Joint cash") == 10_000)
    #expect(balance(projection, 2029, "Joint cash") == -15_000)
    #expect(balance(projection, 2033, "Joint cash") == -15_000)
    #expect(balance(projection, 2034, "Joint cash") == 185_000)
    #expect(year(2029).oneTimeEvents == -25_000)
    #expect(year(2034).oneTimeEvents == 200_000)
    #expect(year(2033).oneTimeEvents == 0)
    // Other Accounts are untouched.
    #expect(balance(projection, 2034, "Alex RRSP") == 100_000)
    #expect(balance(projection, 2034, "Spouse TFSA") == 50_000)
}

@Test func aOneTimeEventPinnedToAnAccountGoesThere() {
    let plan = savingPlan(events: [
        OneTimeEvent(name: "Bonus to TFSA", date: CalendarDate(2028, 6, 1), amount: 7_000, direction: .moneyIn,
                     account: "Spouse TFSA")
    ])
    let projection = project(plan, rules: .rules2026, goal: .largestEstate)

    #expect(balance(projection, 2027, "Spouse TFSA") == 50_000)
    #expect(balance(projection, 2028, "Spouse TFSA") == 57_000)
    #expect(balance(projection, 2028, "Joint cash") == 10_000)
}

@Test func aOneTimeEventInTheSnapshotYearShowsInTheFirstYear() {
    let plan = savingPlan(events: [
        OneTimeEvent(name: "Car sale", date: CalendarDate(2026, 12, 15), amount: 8_000, direction: .moneyIn)
    ])
    let projection = project(plan, rules: .rules2026, goal: .largestEstate)

    #expect(balance(projection, 2026, "Joint cash") == 18_000)
    #expect(balance(projection, 2027, "Joint cash") == 18_000)
}

@Test func aOneTimeEventLandsAfterThatYearsGrowth() {
    var plan = savingPlan(events: [
        OneTimeEvent(name: "Inheritance", date: CalendarDate(2027, 1, 5), amount: 50_000, direction: .moneyIn)
    ])
    plan.accounts[2].expectedReturn = 0.10
    let projection = project(plan, rules: .rules2026, goal: .largestEstate)

    // 2027: 10,000 × 1.1 + 50,000 = 61,000. 2028: 61,000 × 1.1 = 67,100.
    #expect(abs(balance(projection, 2027, "Joint cash") - 61_000) < 0.005)
    #expect(abs(balance(projection, 2028, "Joint cash") - 67_100) < 0.005)
}

@Test func theProjectionRunsUntilBothSpousesReachTheirPlanEndAge() {
    var plan = savingPlan()
    plan.spouses[0].planEndAge = 90  // Alex reaches 90 in 2060
    plan.spouses[1].planEndAge = 95  // Spouse reaches 95 in 2071
    let projection = project(plan, rules: .rules2026, goal: .largestEstate)

    #expect(projection.years.last?.year == 2071)
    #expect(projection.years.last?.ages == [101, 95])

    plan.spouses[0].planEndAge = 104  // Alex reaches 104 in 2074
    #expect(project(plan, rules: .rules2026, goal: .largestEstate).years.last?.ages == [104, 98])
}

@Test func todaysDollarsDeflateContributionsAndOneTimeEvents() {
    let plan = savingPlan(
        contributions: [RecurringContribution(name: "Savings", amount: 10_200, frequency: .yearly, spouse: "Alex")],
        events: [OneTimeEvent(name: "Gift", date: CalendarDate(2027, 6, 1), amount: 5_100, direction: .moneyIn)]
    )
    let today = project(plan, rules: .rules2026, goal: .largestEstate).valued(in: .today)
    let year2027 = today.years.first { $0.year == 2027 }!

    // Inflation is 2%: 10,200 / 1.02 = 10,000 and 5,100 / 1.02 = 5,000.
    #expect(abs(year2027.contributions - 10_000) < 0.005)
    #expect(abs(year2027.oneTimeEvents - 5_000) < 0.005)
}

@Test func accountsUsingTheDefaultReturnFollowItWhenItChanges() {
    var plan = savingPlan()
    plan.setUsesDefaultReturn(true, forAccountAt: 0)
    #expect(plan.accounts[0].expectedReturn == 0.05)

    plan.defaultReturn = 0.06
    #expect(plan.accounts[0].expectedReturn == 0.06)
    // An Account with its own rate keeps it.
    #expect(plan.accounts[1].expectedReturn == 0)

    plan.setUsesDefaultReturn(false, forAccountAt: 0)
    plan.defaultReturn = 0.04
    #expect(plan.accounts[0].expectedReturn == 0.06)
}
