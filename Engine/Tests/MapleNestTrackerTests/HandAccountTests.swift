import Testing
import MapleNestEngine
import MapleNestTracker

private func starterPlan() -> Plan {
    Plan(
        startYear: 2026,
        spouses: [Spouse(name: "Alex", birthYear: 1970), Spouse(name: "Sam", birthYear: 1976)],
        accounts: [Account(name: "Alex RRSP", owner: "Alex", type: .rrsp, balance: 1_000, expectedReturn: 0.055)],
        inflationRate: 0.021,
        defaultReturn: 0.06
    )
}

private func oneAccountRead() throws -> LedgerRead {
    var ledger = try SampleLedger()
    try ledger.addAccount("Acme Life RRSP", owner: "Alex", taxBucket: "Registered")
    try ledger.record("2026-11", ["Acme Life RRSP": 500])
    return try TrackerLedger.read(at: ledger.url)
}

@Test func anAccountAddedByHandIsInTheProjectionAndSurvivesASnapshot() throws {
    let read = try oneAccountRead()
    var plan = starterPlan()
    let name = plan.addAccount(owner: "Sam", type: .tfsa)
    plan.setBalance(2_500, ofAccount: name)

    plan.map(read.accounts[0], owner: "Alex", type: .rrsp, using: read)

    // The untouched starter placeholder still goes; the hand Account stays.
    #expect(plan.accounts.map(\.name) == [name, "Acme Life RRSP"])
    #expect(plan.accounts[0].balance == 2_500)
    let projection = project(plan, rules: .rules2026, goal: plan.optimizationGoal)
    #expect(projection.years[0].accountsTotal == 3_000)
}

@Test func addedAccountNamesAreUnique() {
    var plan = starterPlan()
    #expect(plan.addAccount(owner: "Alex", type: .rrsp) == "New account")
    #expect(plan.addAccount(owner: "Alex", type: .rrsp) == "New account 2")
}

@Test func aBalanceTypedOverATrackerBalanceStaysUntilHandedBack() throws {
    let read = try oneAccountRead()
    var plan = starterPlan()
    plan.map(read.accounts[0], owner: "Alex", type: .rrsp, using: read)

    plan.setBalance(750, ofAccount: "Acme Life RRSP")
    plan.applySnapshot(from: read)
    #expect(plan.accounts[0].balance == 750)

    plan.followTracker(account: "Acme Life RRSP", using: read)
    #expect(plan.accounts[0].balance == 500)
    #expect(!plan.accounts[0].byHand)
}

@Test func settingTheSameBalanceIsNotAHandEdit() {
    var plan = starterPlan()
    plan.setBalance(1_000, ofAccount: "Alex RRSP")
    #expect(!plan.accounts[0].byHand)
}

@Test func aRemovedTrackerAccountStaysRemovedUntilAddedBack() throws {
    let read = try oneAccountRead()
    var plan = starterPlan()
    plan.map(read.accounts[0], owner: "Alex", type: .rrsp, using: read)

    plan.removeAccount(named: "Acme Life RRSP")
    plan.applySnapshot(from: read)

    #expect(plan.accounts.isEmpty)
    #expect(read.newAccounts(for: plan).isEmpty)
    #expect(read.removedAccounts(for: plan).map(\.name) == ["Acme Life RRSP"])
    #expect(project(plan, rules: .rules2026, goal: plan.optimizationGoal).years[0].accountsTotal == 0)

    plan.map(read.accounts[0], owner: "Alex", type: .rrsp, using: read)
    #expect(plan.accounts.map(\.balance) == [500])
    #expect(plan.removedTrackerIDs.isEmpty)
}

@Test func renamingKeepsOneTimeEventsTiedAndRemovingUnties() {
    var plan = starterPlan()
    plan.oneTimeEvents = [OneTimeEvent(name: "Gift", date: CalendarDate(2027, 1, 1), amount: 10,
                                       direction: .moneyIn, account: "Alex RRSP")]
    _ = plan.addAccount(owner: "Alex", type: .tfsa)

    plan.renameAccount("Alex RRSP", to: "  Work RRSP ")
    #expect(plan.accounts[0].name == "Work RRSP")
    #expect(plan.accounts[0].byHand)
    #expect(plan.oneTimeEvents[0].account == "Work RRSP")

    // A blank or taken name is refused.
    plan.renameAccount("Work RRSP", to: "New account")
    plan.renameAccount("Work RRSP", to: " ")
    #expect(plan.accounts[0].name == "Work RRSP")

    plan.removeAccount(named: "Work RRSP")
    #expect(plan.oneTimeEvents[0].account == nil)
}
