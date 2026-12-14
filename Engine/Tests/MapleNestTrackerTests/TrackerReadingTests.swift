import Foundation
import Testing
import MapleNestTracker

@Test func anUnknownSchemaVersionKeepsTheLastGoodRead() throws {
    var ledger = try SampleLedger()
    try ledger.addAccount("Acme Life RRSP", owner: "Alex", taxBucket: "Registered")
    try ledger.record("2026-11", ["Acme Life RRSP": 548_200])
    var reading = TrackerReading()
    let firstRead = Date(timeIntervalSince1970: 1_800_000_000)
    reading.refresh(from: ledger.url, now: firstRead)
    let good = reading.lastGoodRead
    #expect(good?.snapshot?.month == "2026-11")
    #expect(reading.problem == nil)

    try ledger.record("2026-12", ["Acme Life RRSP": 552_000])
    try ledger.setSchemaVersion(3)
    reading.refresh(from: ledger.url, now: firstRead.addingTimeInterval(3600))

    #expect(reading.lastGoodRead == good)
    #expect(reading.readAt == firstRead)
    #expect(reading.problem == TrackerReadError.unknownSchemaVersion(3).description)
}

@Test func findsTheLedgerAtItsStandardLocation() throws {
    let ledger = try SampleLedger()
    let location = TrackerLedgerLocation(defaults: freshDefaults(), standard: ledger.url)
    #expect(location.ledgerURL == ledger.url)
}

@Test func aPickedLedgerIsUsedWhenTheStandardOneIsMissing() throws {
    let ledger = try SampleLedger()
    let defaults = freshDefaults()
    let missing = FileManager.default.temporaryDirectory.appendingPathComponent("missing-\(UUID().uuidString).db")
    #expect(TrackerLedgerLocation(defaults: defaults, standard: missing).ledgerURL == nil)

    TrackerLedgerLocation(defaults: defaults, standard: missing).choose(ledger.url)

    // Remembered on the next launch.
    #expect(TrackerLedgerLocation(defaults: defaults, standard: missing).ledgerURL == ledger.url)
}

private func freshDefaults() -> UserDefaults {
    UserDefaults(suiteName: "MapleNestTrackerTests-\(UUID().uuidString)")!
}
