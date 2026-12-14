import Foundation
import Testing
import MapleNestEngine
import MapleNestTracker

/// The starter plan a new plan file begins with: one placeholder Account not from the tracker.
private func starterPlan() -> Plan {
    Plan(
        startYear: 2025,
        spouses: [Spouse(name: "Alex", birthYear: 1970), Spouse(name: "Sam", birthYear: 1976)],
        accounts: [Account(name: "Alex RRSP", owner: "Alex", type: .rrsp, balance: 548_200, expectedReturn: 0.055)],
        inflationRate: 0.021,
        defaultReturn: 0.06
    )
}

/// Alex's RRSP and Sam's TFSA, complete for November 2026.
private func twoAccountLedger() throws -> SampleLedger {
    var ledger = try SampleLedger()
    try ledger.addAccount("Acme Life RRSP", owner: "Alex", taxBucket: "Registered")
    try ledger.addAccount("Questrade TFSA", owner: "Sam", institution: "Questrade", taxBucket: "TFSA")
    try ledger.record("2026-11", ["Acme Life RRSP": 548_200.25, "Questrade TFSA": 91_100])
    return ledger
}

/// A newly mapped Account follows the plan-wide default return (6% here) until Alex sets its own.
@Test func confirmingAnAccountAddsItToThePlanWithItsSnapshotBalance() throws {
    let ledger = try twoAccountLedger()
    let read = try TrackerLedger.read(at: ledger.url)
    var plan = starterPlan()

    plan.map(read.accounts[0], owner: "Alex", type: .rrsp, using: read)

    #expect(plan.accounts == [
        Account(name: "Acme Life RRSP", owner: "Alex", type: .rrsp, balance: 548_200.25,
                expectedReturn: 0.06, usesDefaultReturn: true,
                tracker: TrackerAccountRef(id: ledger.accountIDs["Acme Life RRSP"]!, name: "Acme Life RRSP")),
    ])
    #expect(plan.snapshotMonth == "2026-11")
    #expect(plan.startYear == 2026)
}

@Test func unconfirmedTrackerAccountsAreFlaggedAsNew() throws {
    let ledger = try twoAccountLedger()
    let read = try TrackerLedger.read(at: ledger.url)
    var plan = starterPlan()
    #expect(read.newAccounts(for: plan).map(\.name) == ["Acme Life RRSP", "Questrade TFSA"])

    plan.map(read.accounts[0], owner: "Alex", type: .rrsp, using: read)

    #expect(read.newAccounts(for: plan).map(\.name) == ["Questrade TFSA"])
}

@Test func correctingAMappingKeepsTheAccountsOtherInputs() throws {
    let ledger = try twoAccountLedger()
    let read = try TrackerLedger.read(at: ledger.url)
    var plan = starterPlan()
    plan.map(read.accounts[0], owner: "Alex", type: .rrsp, using: read)
    plan.accounts[0].expectedReturn = 0.062

    plan.map(read.accounts[0], owner: "Sam", type: .spousalRRSP, using: read)

    #expect(plan.accounts.count == 1)
    #expect(plan.accounts[0].owner == "Sam")
    #expect(plan.accounts[0].type == .spousalRRSP)
    #expect(plan.accounts[0].expectedReturn == 0.062)
}

/// Changing the owner on Household and accounts edits the Account alone, not the mapping again.
@Test func aChangedOwnerSurvivesTheNextReadAndShowsInTheProjection() throws {
    let ledger = try twoAccountLedger()
    let read = try TrackerLedger.read(at: ledger.url)
    var plan = starterPlan()
    plan.map(read.accounts[0], owner: "Alex", type: .rrsp, using: read)

    plan.accounts[0].owner = "Sam"
    plan.applySnapshot(from: read)

    #expect(plan.accounts[0].owner == "Sam")
    let projection = project(plan, rules: .rules2026, goal: plan.optimizationGoal)
    #expect(projection.years.allSatisfy { $0.balances.map(\.owner) == ["Sam"] })
}

@Test func aLaterReadMovesTheSnapshotToTheNewMonth() throws {
    var ledger = try twoAccountLedger()
    var plan = starterPlan()
    let november = try TrackerLedger.read(at: ledger.url)
    plan.map(november.accounts[0], owner: "Alex", type: .rrsp, using: november)
    plan.map(november.accounts[1], owner: "Sam", type: .tfsa, using: november)

    try ledger.record("2026-12", ["Acme Life RRSP": 552_000, "Questrade TFSA": 92_000])
    try ledger.service.updateAccount(ledger.accountIDs["Acme Life RRSP"]!, .init(alias: "Alex's RRSP"))
    try ledger.record("2027-01", ["Acme Life RRSP": 560_000]) // half entered
    plan.applySnapshot(from: try TrackerLedger.read(at: ledger.url))

    #expect(plan.snapshotMonth == "2026-12")
    #expect(plan.accounts.map(\.balance) == [552_000, 92_000])
    #expect(plan.accounts[0].tracker?.name == "Alex's RRSP")
    #expect(plan.accounts[0].name == "Acme Life RRSP")
}

@Test func suggestsTheOwnerAndAccountTypeFromTheTracker() throws {
    var ledger = try SampleLedger()
    try ledger.addAccount("Acme Life RRSP", owner: "Alex", taxBucket: "Registered")
    try ledger.addAccount("Sam Spousal", owner: "Sam", taxBucket: "Spousal RRSP")
    try ledger.addAccount("Questrade TFSA", owner: "Sam", taxBucket: "TFSA")
    try ledger.addAccount("Cash for Investing", owner: "Joint", taxBucket: "Non-Registered")
    try ledger.addAccount("Wealthsimple FHSA", owner: "Alex", taxBucket: "Registered")
    try ledger.addAccount("RBC RRIF", owner: "Alex", taxBucket: "Registered")
    try ledger.addAccount("RBC DI LIRA", owner: "Alex", taxBucket: "Registered")
    try ledger.addAccount("Acme Life LIF", owner: "Alex", taxBucket: "Registered")
    let read = try TrackerLedger.read(at: ledger.url)
    let plan = starterPlan()

    #expect(read.accounts.map(\.suggestedType) == [.rrsp, .spousalRRSP, .tfsa, .nonRegistered, .fhsa, .rrif, .lira, .lif])
    // A tracker owner that is not a Spouse, such as Joint, falls back to the Reference Spouse.
    #expect(read.accounts.map { $0.suggestedOwner(in: plan) } == ["Alex", "Sam", "Sam", "Alex", "Alex", "Alex", "Alex", "Alex"])
}
