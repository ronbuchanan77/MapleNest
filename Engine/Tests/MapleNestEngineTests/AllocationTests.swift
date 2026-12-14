import Testing
import MapleNestEngine

/// Alex (born 1970) retires on 1 July 2030; Spouse (born 1976) on 1 April 2032. Returns are zero and
/// inflation is 2%, so balances can be checked by hand. Each test enters the Contribution Room it needs.
private func roomPlan(
    contributions: [RecurringContribution] = [],
    events: [OneTimeEvent] = [],
    room: [ContributionRoom] = []
) -> Plan {
    var plan = Plan(
        startYear: 2026,
        spouses: [
            Spouse(name: "Alex", birthDate: CalendarDate(1970, 5, 10), retirementDate: CalendarDate(2030, 7, 1)),
            Spouse(name: "Spouse", birthDate: CalendarDate(1976, 9, 3), retirementDate: CalendarDate(2032, 4, 1)),
        ],
        accounts: [
            Account(name: "Alex RRSP", owner: "Alex", type: .rrsp, balance: 0, expectedReturn: 0),
            Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 0, expectedReturn: 0),
            Account(name: "Spouse RRSP", owner: "Spouse", type: .rrsp, balance: 0, expectedReturn: 0),
            Account(name: "Spouse TFSA", owner: "Spouse", type: .tfsa, balance: 0, expectedReturn: 0),
            Account(name: "Joint cash", owner: "Alex", type: .nonRegistered, balance: 0, expectedReturn: 0),
        ],
        inflationRate: 0.02,
        recurringContributions: contributions,
        oneTimeEvents: events
    )
    plan.contributionRoom = room
    return plan
}

/// Allocation tests pin the default Withdrawal Strategy: what the optimizer draws is not what they check.
private func run(_ plan: Plan) -> Projection { project(plan, rules: .rules2026, strategy: .nonRegisteredFirst) }

private func balance(_ projection: Projection, _ year: Int, _ account: String) -> Double {
    projection.years.first { $0.year == year }!.balances.first { $0.accountName == account }!.amount
}

@Test func aContributionFillsRoomInTheAllocationOrderAndTheRestGoesToNonRegistered() {
    let plan = roomPlan(
        contributions: [RecurringContribution(name: "Savings", amount: 40_000, frequency: .yearly, spouse: "Alex")],
        room: [
            ContributionRoom(spouse: "Alex", rrspDeductionLimit: 10_000, tfsaRoom: 3_000),
            ContributionRoom(spouse: "Spouse", rrspDeductionLimit: 4_000, tfsaRoom: 0),
        ]
    )
    let projection = run(plan)

    // 2027 room: each Spouse's entered room plus the 2027 TFSA limit. 7,000 × 1.02 = 7,140, which
    // rounds to the nearest $500: 7,000. RRSPs first (Alex's own first), then TFSAs, then the rest.
    #expect(balance(projection, 2027, "Alex RRSP") == 10_000)
    #expect(balance(projection, 2027, "Spouse RRSP") == 4_000)
    #expect(balance(projection, 2027, "Alex TFSA") == 10_000)
    #expect(balance(projection, 2027, "Spouse TFSA") == 7_000)
    #expect(balance(projection, 2027, "Joint cash") == 9_000)
    #expect(projection.years.first { $0.year == 2027 }!.contributions == 40_000)
}

@Test func futureTFSARoomAddsTheIndexedLimitAndReAddsWithdrawalsTheNextJanuary() {
    let plan = roomPlan(
        contributions: [RecurringContribution(name: "Savings", amount: 100_000, frequency: .yearly, spouse: "Alex")],
        events: [
            OneTimeEvent(name: "Trip", date: CalendarDate(2028, 6, 1), amount: 5_000, direction: .moneyOut,
                         account: "Alex TFSA"),
            OneTimeEvent(name: "Bonus", date: CalendarDate(2028, 9, 1), amount: 3_000, direction: .moneyIn),
        ]
    )
    let projection = run(plan)

    // The TFSA limit grows 2% a year and rounds to the nearest $500:
    // 2027 7,140 → 7,000; 2028 7,282.80 → 7,500; 2029 7,428.46 → 7,500; 2030 7,577.03 → 7,500.
    #expect(balance(projection, 2027, "Alex TFSA") == 7_000)
    #expect(balance(projection, 2027, "Spouse TFSA") == 7_000)
    // 2028: 7,500 more, then 5,000 out. The bonus finds no TFSA room: the withdrawal comes back only in January.
    #expect(balance(projection, 2028, "Alex TFSA") == 9_500)
    #expect(balance(projection, 2028, "Spouse TFSA") == 14_500)
    // 2029: the 7,500 limit plus the 5,000 withdrawn in 2028.
    #expect(balance(projection, 2029, "Alex TFSA") == 22_000)
    #expect(balance(projection, 2029, "Spouse TFSA") == 22_000)
    #expect(balance(projection, 2030, "Alex TFSA") == 29_500)
}

@Test func rrspContributionsStopAtTheRetirementDate() {
    var plan = roomPlan(
        events: [
            OneTimeEvent(name: "Before", date: CalendarDate(2030, 5, 1), amount: 2_000, direction: .moneyIn),
            OneTimeEvent(name: "After", date: CalendarDate(2030, 8, 1), amount: 3_000, direction: .moneyIn),
        ],
        room: [ContributionRoom(spouse: "Alex", rrspDeductionLimit: 50_000)]
    )
    plan.allocationOrder = [.rrsp, .nonRegistered, .tfsa, .spousalRRSP, .fhsa]
    let projection = run(plan)

    // Alex retires on 1 July 2030: May's money goes to his RRSP, August's does not, room or not.
    #expect(balance(projection, 2030, "Alex RRSP") == 2_000)
    #expect(balance(projection, 2030, "Joint cash") == 3_000)
}

@Test func rrspContributionsStopInTheYearTheSpouseTurns71() {
    var plan = roomPlan(
        contributions: [RecurringContribution(name: "Savings", amount: 1_000, frequency: .yearly, spouse: "Spouse")],
        room: [ContributionRoom(spouse: "Spouse", rrspDeductionLimit: 1_000_000)]
    )
    // Spouse (born 1976) works past 71, which she reaches in 2047.
    plan.spouses[1].retirementDate = CalendarDate(2050, 1, 1)
    plan.allocationOrder = [.rrsp, .nonRegistered, .tfsa, .spousalRRSP, .fhsa]
    let projection = run(plan)
    let into = { (year: Int, account: String) in
        projection.years.first { $0.year == year }!.balances.first { $0.accountName == account }!.contributed
    }

    #expect(into(2047, "Spouse RRSP") == 1_000)
    #expect(into(2048, "Spouse RRSP") == 0)
    #expect(into(2048, "Joint cash") == 1_000)
}

@Test func newRRSPRoomComesForEachYearWorkedAndNeverExceedsTheDollarLimit() {
    var plan = roomPlan(
        contributions: [RecurringContribution(name: "Savings", amount: 100_000, frequency: .yearly, spouse: "Alex")],
        room: [
            ContributionRoom(spouse: "Alex", rrspDeductionLimit: 5_000, newRRSPRoomPerYear: 18_000),
            // More than the 2026 RRSP dollar limit of 33,810: capped at the limit indexed 2% a year.
            ContributionRoom(spouse: "Spouse", newRRSPRoomPerYear: 50_000),
        ]
    )
    plan.allocationOrder = [.rrsp, .nonRegistered, .tfsa, .spousalRRSP, .fhsa]
    let projection = run(plan)
    let into = { (year: Int, account: String) in
        projection.years.first { $0.year == year }!.balances.first { $0.accountName == account }!.contributed
    }

    // 2027: Alex's 5,000 left from 2026 plus 18,000 new room from working all of 2026.
    #expect(into(2027, "Alex RRSP") == 23_000)
    #expect(abs(into(2027, "Spouse RRSP") - 34_486.20) < 0.005)  // 33,810 × 1.02
    #expect(into(2030, "Alex RRSP") == 18_000)
    // Alex retires on 1 July 2030, so contributions stop; his half year of work in 2030 earns 9,000
    // of 2031 room, which nothing uses. Nothing over-contributes in any year.
    #expect(into(2031, "Alex RRSP") == 0)
    for year in projection.years {
        #expect(year.contributions + year.oneTimeEvents == year.balances.reduce(0) { $0 + $1.contributed })
    }
}

@Test func aMarginalRateReinvestsTheRRSPRefundTheNextYear() {
    var plan = roomPlan(
        contributions: [RecurringContribution(name: "Savings", amount: 10_000, frequency: .yearly, spouse: "Alex")],
        room: [ContributionRoom(spouse: "Alex", rrspDeductionLimit: 10_000, marginalRate: 0.40)]
    )
    plan.allocationOrder = [.rrsp, .nonRegistered, .tfsa, .spousalRRSP, .fhsa]
    let projection = run(plan)
    let into = { (year: Int, account: String) in
        projection.years.first { $0.year == year }!.balances.first { $0.accountName == account }!.contributed
    }

    // 2027: 10,000 into the RRSP earns a 4,000 refund, reinvested in 2028. No new RRSP room was
    // entered, so the 2028 savings and refund go to Non-registered.
    #expect(into(2027, "Alex RRSP") == 10_000)
    #expect(projection.years.first { $0.year == 2027 }!.contributions == 10_000)
    #expect(projection.years.first { $0.year == 2028 }!.contributions == 14_000)
    #expect(into(2028, "Joint cash") == 14_000)
    // Without a marginal rate there is no refund.
    plan.contributionRoom[0].marginalRate = nil
    #expect(run(plan).years.first { $0.year == 2028 }!.contributions == 10_000)
}

@Test func aSpousalRRSPUsesTheContributingSpousesRoom() {
    var plan = roomPlan(
        contributions: [RecurringContribution(name: "Savings", amount: 20_000, frequency: .yearly, spouse: "Alex")],
        room: [
            ContributionRoom(spouse: "Alex", rrspDeductionLimit: 6_000),
            ContributionRoom(spouse: "Spouse", rrspDeductionLimit: 50_000),
        ]
    )
    plan.accounts = [
        Account(name: "Spouse spousal RRSP", owner: "Spouse", type: .spousalRRSP, balance: 0, expectedReturn: 0),
        Account(name: "Joint cash", owner: "Alex", type: .nonRegistered, balance: 0, expectedReturn: 0),
    ]
    let projection = run(plan)

    // Alex contributes to Spouse's Spousal RRSP with his own 6,000 of room, not her 50,000.
    #expect(balance(projection, 2027, "Spouse spousal RRSP") == 6_000)
    #expect(balance(projection, 2027, "Joint cash") == 14_000)
}

@Test func fhsaIsUsedOnlyWhenTheSpouseHasFHSARoom() {
    var plan = roomPlan(
        // Tied to Spouse, who keeps saving until 2032.
        contributions: [RecurringContribution(name: "Savings", amount: 20_000, frequency: .yearly, spouse: "Spouse")],
        room: [ContributionRoom(spouse: "Alex", fhsaRoom: 8_000)]
    )
    plan.accounts.append(Account(name: "Alex FHSA", owner: "Alex", type: .fhsa, balance: 0, expectedReturn: 0))
    plan.accounts.append(Account(name: "Spouse FHSA", owner: "Spouse", type: .fhsa, balance: 0, expectedReturn: 0))
    let projection = run(plan)

    // 2027: 8,000 unused from 2026 carries forward (at most 8,000) plus the 8,000 annual limit.
    #expect(balance(projection, 2027, "Alex FHSA") == 16_000)
    #expect(balance(projection, 2028, "Alex FHSA") == 24_000)
    // Lifetime limit 40,000: 8,000 a year more until it is reached in 2030, then nothing.
    #expect(balance(projection, 2030, "Alex FHSA") == 40_000)
    #expect(balance(projection, 2031, "Alex FHSA") == 40_000)
    // Spouse entered no FHSA room, so her FHSA never receives money.
    #expect(balance(projection, 2031, "Spouse FHSA") == 0)
}

@Test func aPinnedOneTimeEventFillsItsAccountsRoomAndTheRestIsAllocated() {
    var plan = roomPlan(
        events: [OneTimeEvent(name: "Gift", date: CalendarDate(2026, 12, 1), amount: 10_000, direction: .moneyIn,
                              account: "Spouse TFSA")],
        room: [ContributionRoom(spouse: "Spouse", tfsaRoom: 4_000)]
    )
    plan.allocationOrder = [.nonRegistered, .rrsp, .tfsa, .spousalRRSP, .fhsa]
    let projection = run(plan)

    #expect(balance(projection, 2026, "Spouse TFSA") == 4_000)
    #expect(balance(projection, 2026, "Joint cash") == 6_000)
    #expect(projection.years[0].oneTimeEvents == 10_000)
}

@Test func theAllocationOrderIsRonsToChange() {
    let room = [ContributionRoom(spouse: "Alex", rrspDeductionLimit: 50_000, tfsaRoom: 50_000)]
    var plan = roomPlan(
        contributions: [RecurringContribution(name: "Savings", amount: 10_000, frequency: .yearly, spouse: "Alex")],
        room: room
    )
    #expect(plan.allocationOrder == [.fhsa, .rrsp, .spousalRRSP, .tfsa, .nonRegistered])
    #expect(balance(run(plan), 2027, "Alex RRSP") == 10_000)

    plan.allocationOrder = [.tfsa, .rrsp, .spousalRRSP, .fhsa, .nonRegistered]
    #expect(balance(run(plan), 2027, "Alex RRSP") == 0)
    #expect(balance(run(plan), 2027, "Alex TFSA") == 10_000)
}

@Test func savingsWithNoRoomAndNoNonRegisteredAccountAreReportedAsUnplaced() {
    var plan = roomPlan(
        contributions: [RecurringContribution(name: "Savings", amount: 20_000, frequency: .yearly, spouse: "Alex")]
    )
    plan.accounts.removeAll { $0.type == .nonRegistered }
    let year2027 = run(plan).years.first { $0.year == 2027 }!

    // Only the two 7,000 TFSA limits have room.
    #expect(year2027.contributions == 14_000)
    #expect(year2027.unplaced == 6_000)
    #expect(year2027.netWorth == 14_000)
}
