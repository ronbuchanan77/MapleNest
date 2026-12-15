import Testing
import MapleNestEngine

/// A made-up couple: Sam saves while working, Alex has a little TFSA room, and an inheritance lands
/// in 2029 with nowhere pinned, so it fills the room it can and the rest goes to Joint cash.
private func plan() -> Plan {
    let alex = Spouse(name: "Alex", birthDate: CalendarDate(1962, 3, 1), retirementDate: CalendarDate(2028, 3, 1),
                      planEndAge: 90, cppEstimate: 12_000, cppStartAge: 65, oasStartAge: 65)
    let sam = Spouse(name: "Sam", birthDate: CalendarDate(1965, 8, 1), retirementDate: CalendarDate(2031, 1, 1),
                     planEndAge: 88, cppEstimate: 9_000, cppStartAge: 67, oasStartAge: 67)
    var plan = Plan(
        startYear: 2026,
        spouses: [alex, sam],
        accounts: [
            Account(name: "Alex RRSP", owner: "Alex", type: .rrsp, balance: 400_000, expectedReturn: 0.05),
            Account(name: "Sam RRSP", owner: "Sam", type: .rrsp, balance: 250_000, expectedReturn: 0.05),
            Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 90_000, expectedReturn: 0.045),
            Account(name: "Sam TFSA", owner: "Sam", type: .tfsa, balance: 50_000, expectedReturn: 0.045),
            Account(name: "Joint cash", owner: "Alex", type: .nonRegistered, balance: 60_000, expectedReturn: 0.04),
        ],
        inflationRate: 0.02,
        recurringContributions: [RecurringContribution(name: "Sam saves", amount: 1_000, frequency: .monthly, spouse: "Sam")],
        oneTimeEvents: [
            OneTimeEvent(name: "Inheritance", date: CalendarDate(2029, 6, 1), amount: 150_000, direction: .moneyIn),
            OneTimeEvent(name: "Roof", date: CalendarDate(2030, 5, 1), amount: 30_000, direction: .moneyOut,
                         account: "Joint cash"),
        ],
        spendingPhases: [SpendingPhase(name: "Go-go", fromAge: 60, toAge: 90, yearlyTarget: 70_000)]
    )
    plan.contributionRoom = [
        ContributionRoom(spouse: "Alex", rrspDeductionLimit: 5_000, tfsaRoom: 7_000),
        ContributionRoom(spouse: "Sam", rrspDeductionLimit: 8_000, tfsaRoom: 7_000, newRRSPRoomPerYear: 15_000,
                         marginalRate: 0.3),
    ]
    return plan
}

private func year(_ y: Int) -> ProjectionYear {
    let projection = project(plan(), rules: .rules2026, goal: .largestEstate)
    return projection.years.first { $0.year == y }!
}

/// Deposits are the money flowing into Accounts: never withdrawals or money going out.
@Test func depositsAreEveryPositiveSavingFlowAndNothingElse() {
    for year in project(plan(), rules: .rules2026, goal: .largestEstate).years {
        let deposits = year.deposits(owner: nil)
        #expect(deposits.allSatisfy { $0.amount > 0 })
        #expect(deposits.allSatisfy { ([.contribution, .taxRefund, .oneTimeEventIn, .surplusSaved] as [AccountFlow.Kind]).contains($0.kind) })
        let saved = deposits.filter { ([.contribution, .taxRefund] as [AccountFlow.Kind]).contains($0.kind) }.reduce(0) { $0 + $1.amount }
        #expect(abs(saved - year.contributions) < 0.000_1, "\(year.year)")
        let totals = year.depositTotals(owner: nil).reduce(0) { $0 + $1.amount }
        #expect(abs(totals - deposits.reduce(0) { $0 + $1.amount }) < 0.000_1)
    }
}

/// The inheritance shows on its own under the One-time Events filter, adds up to the event, and
/// says which Accounts filled up before the rest went to Joint cash.
@Test func anInheritanceShowsWhereEachPartLandedAndWhy() {
    let sources = year(2029).depositSources(owner: nil, filter: .oneTimeEvents)
    #expect(sources.map(\.label) == ["Inheritance"])
    let inheritance = sources[0]
    #expect(abs(inheritance.total - 150_000) < 0.001)
    #expect(inheritance.placements.count > 1)
    #expect(inheritance.placements.last?.accountName == "Joint cash")
    #expect(inheritance.overflowNote?.hasSuffix("then the rest went to Joint cash.") == true)
    #expect(inheritance.overflowNote?.contains("TFSA") == true)
}

/// Money that fits in one Account needs no explanation.
@Test func aDepositInOneAccountHasNoOverflowNote() {
    let source = DepositSource(kind: .contribution, label: "Sam saves", placements: [
        .init(accountName: "Sam RRSP", owner: "Sam", type: .rrsp, amount: 12_000),
    ])
    #expect(source.overflowNote == nil)
    let split = DepositSource(kind: .oneTimeEventIn, label: "Gift", placements: [
        .init(accountName: "Sam RRSP", owner: "Sam", type: .rrsp, amount: 1),
        .init(accountName: "Sam TFSA", owner: "Sam", type: .tfsa, amount: 1),
        .init(accountName: "Alex TFSA", owner: "Alex", type: .tfsa, amount: 1),
        .init(accountName: "Joint cash", owner: "Alex", type: .nonRegistered, amount: 1),
    ])
    #expect(split.overflowNote == "Filled the room in Sam RRSP, Sam TFSA and Alex TFSA, then the rest went to Joint cash.")
}

/// One Spouse's view keeps only the deposits into their own Accounts, in `balances` order.
@Test func oneSpousesViewKeepsOnlyTheirAccounts() {
    let sam = year(2027).depositTotals(owner: "Sam")
    #expect(!sam.isEmpty)
    #expect(sam.allSatisfy { $0.accountName.hasPrefix("Sam") })
    let order = year(2027).balances.map(\.accountName)
    let both = year(2027).depositTotals(owner: nil).map(\.accountName)
    #expect(both == order.filter { both.contains($0) })
}
