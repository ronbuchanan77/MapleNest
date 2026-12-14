import Testing
import MapleNestEngine

// This year's Actions: what to do in the first year after the Snapshot year to follow the plan.
// Returns are zero and inflation is 2% unless a test says otherwise.

private func spouse(_ name: String, born: Int, retires: CalendarDate) -> Spouse {
    Spouse(name: name, birthDate: CalendarDate(born, 6, 1), retirementDate: retires, oasResidenceYears: 0)
}

private func account(_ name: String, _ owner: String, _ type: AccountType, _ balance: Double = 0) -> Account {
    Account(name: name, owner: owner, type: type, balance: balance, expectedReturn: 0)
}

private func run(_ plan: Plan) -> Projection { project(plan, rules: .rules2026, goal: .largestEstate) }

private let saving = [
    spouse("Alex", born: 1970, retires: CalendarDate(2030, 7, 1)),
    spouse("Spouse", born: 1976, retires: CalendarDate(2032, 4, 1)),
]

@Test func contributionActionsFollowTheAllocationForEachAccount() {
    var plan = Plan(
        startYear: 2026, spouses: saving,
        accounts: [
            account("Alex RRSP", "Alex", .rrsp), account("Alex TFSA", "Alex", .tfsa),
            account("Spouse RRSP", "Spouse", .rrsp), account("Spouse TFSA", "Spouse", .tfsa),
            account("Joint cash", "Alex", .nonRegistered),
        ],
        inflationRate: 0.02,
        recurringContributions: [RecurringContribution(name: "Savings", amount: 2_000, frequency: .monthly, spouse: "Alex")]
    )
    plan.contributionRoom = [
        ContributionRoom(spouse: "Alex", rrspDeductionLimit: 10_000, tfsaRoom: 0),
        ContributionRoom(spouse: "Spouse", rrspDeductionLimit: 0, tfsaRoom: 0),
    ]
    let actions = run(plan).actions(for: plan)!

    // 2027 saves 24,000: Alex's 10,000 RRSP room first, then the 2027 TFSA limit (7,140 rounds to
    // 7,000) in each TFSA. Nothing is left for the Non-registered Account, so it gets no Action.
    #expect(actions.year == 2027)
    #expect(actions.contributions == [
        PlannedContribution(accountName: "Alex RRSP", owner: "Alex", type: .rrsp, amount: 10_000),
        PlannedContribution(accountName: "Alex TFSA", owner: "Alex", type: .tfsa, amount: 7_000),
        PlannedContribution(accountName: "Spouse TFSA", owner: "Spouse", type: .tfsa, amount: 7_000),
    ])
}

private func retiredPlan(ronBorn: Int, accounts: [Account]) -> Plan {
    Plan(startYear: 2026,
         spouses: [spouse("Alex", born: ronBorn, retires: CalendarDate(2020, 1, 1)),
                   spouse("Spouse", born: 1975, retires: CalendarDate(2040, 1, 1))],
         accounts: accounts + [account("Joint cash", "Alex", .nonRegistered)], inflationRate: 0.02)
}

@Test func aRRIFConversionActionAppearsInTheYearASpouseTurns71() {
    // Born June 1956, Alex turns 71 in 2027: his RRSPs must become RRIFs by 31 December.
    let plan = retiredPlan(ronBorn: 1956, accounts: [account("Alex RRSP", "Alex", .rrsp, 100_000),
                                                     account("Alex Spousal RRSP", "Alex", .spousalRRSP, 50_000),
                                                     account("Spouse RRSP", "Spouse", .rrsp, 50_000)])
    let actions = run(plan).actions(for: plan)!

    #expect(actions.conversions == [
        AccountConversion(accountName: "Alex RRSP", owner: "Alex", from: .rrsp, to: .rrif),
        AccountConversion(accountName: "Alex Spousal RRSP", owner: "Alex", from: .spousalRRSP, to: .rrif),
    ])
}

@Test func noRRIFConversionActionTheYearBeforeASpouseTurns71() {
    let plan = retiredPlan(ronBorn: 1957, accounts: [account("Alex RRSP", "Alex", .rrsp, 100_000)])

    #expect(run(plan).actions(for: plan)!.conversions.isEmpty)
}

@Test func withdrawalActionsListWhatEachAccountPaysThisYear() {
    // Born June 1951, Alex is 75 on 1 January 2027: CRA's 5.82% minimum on a $100,000 RRIF.
    let plan = retiredPlan(ronBorn: 1951, accounts: [account("Alex RRIF", "Alex", .rrif, 100_000)])
    let withdrawals = run(plan).actions(for: plan)!.withdrawals

    #expect(withdrawals.map(\.accountName) == ["Alex RRIF"])
    #expect(abs(withdrawals[0].amount - 5_820) < 0.01)
    #expect(abs(withdrawals[0].minimum - 5_820) < 0.01)
}

@Test func theFirstRetirementYearIsTheYearTheReferenceSpouseRetires() {
    var plan = Plan(startYear: 2026, spouses: saving,
                    accounts: [account("Alex RRSP", "Alex", .rrsp, 500_000), account("Joint cash", "Alex", .nonRegistered)],
                    inflationRate: 0.02,
                    spendingPhases: [SpendingPhase(name: "Go-go", fromAge: 56, toAge: 95, yearlyTarget: 40_000)])
    plan.spouses[0].cppEstimate = 10_000
    plan.spouses[0].cppStartAge = 64
    let preview = run(plan).actions(for: plan)!.firstRetirementYear!

    // Alex retires on 1 July 2030, at 60; their CPP starts in 2034, so 2030 is drawn from savings.
    #expect(preview.year == 2030)
    #expect(preview.income.contains { $0.kind == .withdrawal && $0.label == "Alex RRSP" })
    #expect(!preview.income.contains { $0.kind == .cpp })
}

@Test func anAlreadyRetiredHouseholdPreviewsThisYear() {
    let plan = retiredPlan(ronBorn: 1951, accounts: [account("Alex RRIF", "Alex", .rrif, 100_000)])

    #expect(run(plan).actions(for: plan)!.firstRetirementYear?.year == 2027)
}
