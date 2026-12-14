import Foundation
import Testing
import MapleNestEngine
import MapleNestTracker

/// Alex and Sam, no Recurring Contributions, so each Account just grows at its Expected Return.
private func plan(returns: Double = 0.10) -> Plan {
    Plan(
        startYear: 2025,
        spouses: [Spouse(name: "Alex", birthYear: 1970), Spouse(name: "Sam", birthYear: 1976)],
        accounts: [],
        inflationRate: 0.02,
        defaultReturn: returns
    )
}

/// Maps every account in the ledger, then pins tracking to start in `start`.
private func mapped(_ read: LedgerRead, start: String, types: [String: (String, AccountType)]) -> Plan {
    var p = plan()
    for account in read.accounts {
        let (owner, type) = types[account.name]!
        p.map(account, owner: owner, type: type, using: read)
    }
    p.trackingStartMonth = start
    return p
}

/// Alex's RRSP only: $100,000 in January 2026, growing 10% a year in the plan, so the plan is
/// $105,000 in July (half way to $110,000) and $105,833.33 in August.
@Test func onTrackWhenActualsAreAtOrAboveTheProjection() throws {
    var ledger = try SampleLedger()
    try ledger.addAccount("Acme Life RRSP", owner: "Alex", taxBucket: "Registered")
    try ledger.record("2026-01", ["Acme Life RRSP": 100_000])
    try ledger.record("2026-07", ["Acme Life RRSP": 106_050])
    ledger.close()
    let read = try TrackerLedger.read(at: ledger.url)
    let p = mapped(read, start: "2026-01", types: ["Acme Life RRSP": ("Alex", .rrsp)])

    let check = PlanVsActual(plan: p, read: read, rules: .rules2026)

    let july = try #require(check.latest)
    #expect(july.month == "2026-07")
    #expect(july.total.actual == 106_050)
    #expect(abs(july.total.projection - 105_000) < 0.01)
    #expect(abs(july.total.difference - 1_050) < 0.01)
    #expect(abs(july.total.percent! - 0.01) < 1e-9)
    #expect(july.total.status == .onTrack)
}

@Test func behindWhenActualsAreBelowTheProjection() throws {
    var ledger = try SampleLedger()
    try ledger.addAccount("Acme Life RRSP", owner: "Alex", taxBucket: "Registered")
    try ledger.record("2026-01", ["Acme Life RRSP": 100_000])
    try ledger.record("2026-08", ["Acme Life RRSP": 100_541.67])
    ledger.close()
    let read = try TrackerLedger.read(at: ledger.url)
    let p = mapped(read, start: "2026-01", types: ["Acme Life RRSP": ("Alex", .rrsp)])

    let august = try #require(PlanVsActual(plan: p, read: read, rules: .rules2026).latest)

    #expect(abs(august.total.projection - 105_833.33) < 0.01)
    #expect(abs(august.total.difference - -5_291.66) < 0.01)
    #expect(abs(august.total.percent! - -0.05) < 1e-4)
    #expect(august.total.status == .behind)
}

@Test func exactlyOnTheProjectionIsOnTrack() throws {
    var ledger = try SampleLedger()
    try ledger.addAccount("Acme Life RRSP", owner: "Alex", taxBucket: "Registered")
    try ledger.record("2026-01", ["Acme Life RRSP": 100_000])
    ledger.close()
    let read = try TrackerLedger.read(at: ledger.url)
    let p = mapped(read, start: "2026-01", types: ["Acme Life RRSP": ("Alex", .rrsp)])

    let january = try #require(PlanVsActual(plan: p, read: read, rules: .rules2026).latest)

    #expect(january.total.difference == 0)
    #expect(january.total.status == .onTrack)
}

/// Alex's RRSP and TFSA and Sam's TFSA, each $100,000 in January 2026 and growing 10% in the plan,
/// so each is planned at $105,000 in July.
private func threeAccountLedger(july: [String: Double]) throws -> (SampleLedger, Plan, LedgerRead) {
    var ledger = try SampleLedger()
    try ledger.addAccount("Alex RRSP", owner: "Alex", taxBucket: "Registered")
    try ledger.addAccount("Alex TFSA", owner: "Alex", taxBucket: "TFSA")
    try ledger.addAccount("Sam TFSA", owner: "Sam", taxBucket: "TFSA")
    try ledger.record("2026-01", ["Alex RRSP": 100_000, "Alex TFSA": 100_000, "Sam TFSA": 100_000])
    try ledger.record("2026-07", july)
    ledger.close()
    let read = try TrackerLedger.read(at: ledger.url)
    let p = mapped(read, start: "2026-01", types: [
        "Alex RRSP": ("Alex", .rrsp), "Alex TFSA": ("Alex", .tfsa), "Sam TFSA": ("Sam", .tfsa),
    ])
    return (ledger, p, read)
}

@Test func breakdownByAccountSpouseAndAccountType() throws {
    let (_, p, read) = try threeAccountLedger(july: ["Alex RRSP": 110_000, "Alex TFSA": 100_000, "Sam TFSA": 104_000])

    let july = try #require(PlanVsActual(plan: p, read: read, rules: .rules2026).latest)

    func rows(_ lines: [CheckInLine]) -> [String] {
        lines.map { "\($0.name) \(Int($0.comparison.actual)) \(Int($0.comparison.projection.rounded())) \($0.comparison.status.rawValue)" }
    }
    #expect(rows(july.accounts) == [
        "Alex RRSP 110000 105000 On track", "Alex TFSA 100000 105000 Behind", "Sam TFSA 104000 105000 Behind",
    ])
    #expect(rows(july.spouses) == ["Alex 210000 210000 On track", "Sam 104000 105000 Behind"])
    #expect(rows(july.accountTypes) == ["RRSP 110000 105000 On track", "TFSA 204000 210000 Behind"])
    #expect(july.total.actual == 314_000)
    #expect(abs(july.total.projection - 315_000) < 0.01)
}

@Test func incompleteMonthsAreLeftOutAndFlagged() throws {
    var ledger = try SampleLedger()
    try ledger.addAccount("Alex RRSP", owner: "Alex", taxBucket: "Registered")
    try ledger.addAccount("Sam TFSA", owner: "Sam", taxBucket: "TFSA")
    try ledger.record("2026-01", ["Alex RRSP": 100_000, "Sam TFSA": 100_000])
    try ledger.record("2026-02", ["Alex RRSP": 101_000, "Sam TFSA": 101_000])
    // March is half entered: Sam's TFSA has no balance yet, so Alex's RRSP alone would look behind.
    try ledger.record("2026-03", ["Alex RRSP": 102_000])
    ledger.close()
    let read = try TrackerLedger.read(at: ledger.url)
    let p = mapped(read, start: "2026-01", types: ["Alex RRSP": ("Alex", .rrsp), "Sam TFSA": ("Sam", .tfsa)])

    let check = PlanVsActual(plan: p, read: read, rules: .rules2026)

    #expect(check.months.map(\.month) == ["2026-01", "2026-02"])
    #expect(check.latest?.month == "2026-02")
    #expect(check.incompleteMonths == ["2026-03"])
}

/// The history runs from the tracking start month, across the year end. December 2026 is 11/12 of
/// the way from $100,000 to $110,000; March 2027 is 2/12 of the way from $110,000 to $121,000.
@Test func historyRunsFromTheTrackingStartMonthAcrossYearEnds() throws {
    var ledger = try SampleLedger()
    try ledger.addAccount("Alex RRSP", owner: "Alex", taxBucket: "Registered")
    try ledger.record("2025-12", ["Alex RRSP": 90_000])
    try ledger.record("2026-01", ["Alex RRSP": 100_000])
    try ledger.record("2026-12", ["Alex RRSP": 109_000])
    try ledger.record("2027-03", ["Alex RRSP": 112_000])
    ledger.close()
    let read = try TrackerLedger.read(at: ledger.url)
    let p = mapped(read, start: "2026-01", types: ["Alex RRSP": ("Alex", .rrsp)])

    let check = PlanVsActual(plan: p, read: read, rules: .rules2026)

    #expect(check.startMonth == "2026-01")
    #expect(check.months.map(\.month) == ["2026-01", "2026-12", "2027-03"])
    #expect(abs(check.months[1].total.projection - 109_166.67) < 0.01)
    #expect(abs(check.months[2].total.projection - 111_833.33) < 0.01)
    #expect(check.months.map(\.total.status) == [.onTrack, .behind, .onTrack])
}

/// Recurring Contributions in the plan count toward the Projection: $1,000 a month is $12,000 by
/// January 2027, so half way through the year the plan expects half of it.
@Test func theProjectionIncludesWhatYouKeepSaving() throws {
    var ledger = try SampleLedger()
    try ledger.addAccount("Alex RRSP", owner: "Alex", taxBucket: "Registered")
    try ledger.record("2026-01", ["Alex RRSP": 100_000])
    try ledger.record("2026-07", ["Alex RRSP": 100_000])
    ledger.close()
    let read = try TrackerLedger.read(at: ledger.url)
    var p = mapped(read, start: "2026-01", types: ["Alex RRSP": ("Alex", .rrsp)])
    p.defaultReturn = 0
    p.recurringContributions = [RecurringContribution(name: "Savings", amount: 1_000, frequency: .monthly, spouse: "Alex")]
    // Room for the savings in Alex's RRSP, the plan's only Account.
    p.contributionRoom = [ContributionRoom(spouse: "Alex", rrspDeductionLimit: 100_000)]

    let july = try #require(PlanVsActual(plan: p, read: read, rules: .rules2026).latest)

    #expect(abs(july.total.projection - 106_000) < 0.01)
}

/// The first Snapshot fixes where tracking starts; later Snapshots move the plan on but not the start.
@Test func trackingStartsAtTheFirstSnapshotAndStaysThere() throws {
    var ledger = try SampleLedger()
    try ledger.addAccount("Alex RRSP", owner: "Alex", taxBucket: "Registered")
    try ledger.record("2026-10", ["Alex RRSP": 100_000])
    let first = try TrackerLedger.read(at: ledger.url)
    var p = plan()
    p.map(first.accounts[0], owner: "Alex", type: .rrsp, using: first)
    #expect(p.trackingStartMonth == "2026-10")

    try ledger.record("2026-11", ["Alex RRSP": 101_000])
    ledger.close()
    let second = try TrackerLedger.read(at: ledger.url)
    p.applySnapshot(from: second)

    #expect(p.snapshotMonth == "2026-11")
    #expect(p.trackingStartMonth == "2026-10")
    #expect(PlanVsActual(plan: p, read: second, rules: .rules2026).months.map(\.month) == ["2026-10", "2026-11"])
}

@Test func nothingToCompareBeforeAnyAccountIsMapped() throws {
    var ledger = try SampleLedger()
    try ledger.addAccount("Alex RRSP", owner: "Alex", taxBucket: "Registered")
    try ledger.record("2026-10", ["Alex RRSP": 100_000])
    ledger.close()
    let read = try TrackerLedger.read(at: ledger.url)

    let check = PlanVsActual(plan: plan(), read: read, rules: .rules2026)

    #expect(check.latest == nil)
    #expect(check.startMonth == nil)
}

/// One row per month for the Household, then each Spouse, Account Type and Account. Incomplete months
/// get a row saying they were left out.
@Test func csvExportOfPlanVsActual() throws {
    var ledger = try SampleLedger()
    try ledger.addAccount("Alex RRSP", owner: "Alex", taxBucket: "Registered")
    try ledger.addAccount("Sam TFSA, joint", owner: "Sam", taxBucket: "TFSA")
    try ledger.record("2026-01", ["Alex RRSP": 100_000, "Sam TFSA, joint": 50_000])
    try ledger.record("2026-02", ["Alex RRSP": 100_000])
    try ledger.record("2026-07", ["Alex RRSP": 106_050, "Sam TFSA, joint": 52_000])
    ledger.close()
    let read = try TrackerLedger.read(at: ledger.url)
    let p = mapped(read, start: "2026-01", types: ["Alex RRSP": ("Alex", .rrsp), "Sam TFSA, joint": ("Sam", .tfsa)])

    let csv = PlanVsActual(plan: p, read: read, rules: .rules2026).csv()

    #expect(csv == """
        Month,Breakdown,Name,Actual,Projection,Difference,Difference %,Status
        2026-01,Household,Total,150000.00,150000.00,0.00,0.00,On track
        2026-01,Spouse,Alex,100000.00,100000.00,0.00,0.00,On track
        2026-01,Spouse,Sam,50000.00,50000.00,0.00,0.00,On track
        2026-01,Account Type,RRSP,100000.00,100000.00,0.00,0.00,On track
        2026-01,Account Type,TFSA,50000.00,50000.00,0.00,0.00,On track
        2026-01,Account,Alex RRSP,100000.00,100000.00,0.00,0.00,On track
        2026-01,Account,"Sam TFSA, joint",50000.00,50000.00,0.00,0.00,On track
        2026-02,Household,Total,,,,,Incomplete (left out)
        2026-07,Household,Total,158050.00,157500.00,550.00,0.35,On track
        2026-07,Spouse,Alex,106050.00,105000.00,1050.00,1.00,On track
        2026-07,Spouse,Sam,52000.00,52500.00,-500.00,-0.95,Behind
        2026-07,Account Type,RRSP,106050.00,105000.00,1050.00,1.00,On track
        2026-07,Account Type,TFSA,52000.00,52500.00,-500.00,-0.95,Behind
        2026-07,Account,Alex RRSP,106050.00,105000.00,1050.00,1.00,On track
        2026-07,Account,"Sam TFSA, joint",52000.00,52500.00,-500.00,-0.95,Behind

        """)
}
