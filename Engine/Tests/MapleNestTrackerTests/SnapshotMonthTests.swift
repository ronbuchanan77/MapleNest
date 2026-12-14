import Foundation
import Testing
import MapleNestTracker

@Test func snapshotIsTheLatestCompleteMonth() throws {
    var ledger = try SampleLedger()
    try ledger.addAccount("Acme Life RRSP", owner: "Alex", taxBucket: "Registered")
    try ledger.addAccount("Questrade TFSA", owner: "Sam", taxBucket: "TFSA")
    try ledger.record("2026-10", ["Acme Life RRSP": 540_000, "Questrade TFSA": 90_000])
    try ledger.record("2026-11", ["Acme Life RRSP": 548_200.25, "Questrade TFSA": 91_100])
    // December is half entered: the TFSA has no balance yet.
    try ledger.record("2026-12", ["Acme Life RRSP": 551_000])
    ledger.close()

    let read = try TrackerLedger.read(at: ledger.url)

    #expect(read.snapshot?.month == "2026-11")
    #expect(read.snapshot?.balances == [
        ledger.accountIDs["Acme Life RRSP"]!: 548_200.25,
        ledger.accountIDs["Questrade TFSA"]!: 91_100,
    ])
    #expect(read.incompleteMonths == ["2026-12"])
}

@Test func closedAndNewlyOpenedAccountsDoNotMakeAMonthIncomplete() throws {
    var ledger = try SampleLedger()
    try ledger.addAccount("Acme Life RRSP", owner: "Alex", taxBucket: "Registered")
    try ledger.addAccount("Old GIC", owner: "Alex", taxBucket: "Non-Registered")
    try ledger.record("2026-10", ["Acme Life RRSP": 540_000, "Old GIC": 10_000])
    try ledger.deactivate("Old GIC")
    try ledger.record("2026-11", ["Acme Life RRSP": 545_000])
    try ledger.addAccount("New FHSA", owner: "Sam", taxBucket: "FHSA")
    try ledger.record("2026-12", ["Acme Life RRSP": 550_000, "New FHSA": 8_000])
    ledger.close()

    let read = try TrackerLedger.read(at: ledger.url)

    #expect(read.incompleteMonths.isEmpty)
    #expect(read.snapshot?.month == "2026-12")
}

@Test func noSnapshotUntilAMonthIsComplete() throws {
    var ledger = try SampleLedger()
    try ledger.addAccount("Acme Life RRSP", owner: "Alex", taxBucket: "Registered")
    ledger.close()

    let read = try TrackerLedger.read(at: ledger.url)

    #expect(read.snapshot == nil)
    #expect(read.months.isEmpty)
}
