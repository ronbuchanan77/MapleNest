import Foundation
import Testing
import MapleNestTracker

@Test func readsEachAccountWithItsOwnerAndTaxBucket() throws {
    var ledger = try SampleLedger()
    try ledger.addAccount("Acme Life RRSP", owner: "Alex", taxBucket: "Registered")
    try ledger.addAccount("Questrade TFSA", owner: "Sam", institution: "Questrade", taxBucket: "TFSA")
    ledger.close()

    let read = try TrackerLedger.read(at: ledger.url)

    #expect(read.accounts.map(\.name) == ["Acme Life RRSP", "Questrade TFSA"])
    #expect(read.accounts.map(\.owner) == ["Alex", "Sam"])
    #expect(read.accounts.map(\.institution) == ["Acme Life", "Questrade"])
    #expect(read.accounts.map(\.taxBucket) == ["Registered", "TFSA"])
    #expect(read.accounts[0].id == ledger.accountIDs["Acme Life RRSP"])
}

@Test func neverWritesTheLedger() throws {
    var ledger = try SampleLedger()
    try ledger.addAccount("Acme Life RRSP", owner: "Alex", taxBucket: "Registered")
    try ledger.record("2026-10", ["Acme Life RRSP": 1000])
    ledger.close()
    let folder = ledger.url.deletingLastPathComponent()
    let before = try Data(contentsOf: ledger.url)
    let filesBefore = try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    // A locked file proves the read needs no write access at all.
    try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: ledger.url.path)
    defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: ledger.url.path) }

    _ = try TrackerLedger.read(at: ledger.url)

    #expect(try Data(contentsOf: ledger.url) == before)
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() == filesBefore)
}

@Test func readsWhileInvestmentTrackerHasTheLedgerOpen() throws {
    var ledger = try SampleLedger()
    try ledger.addAccount("Acme Life RRSP", owner: "Alex", taxBucket: "Registered")
    try ledger.record("2026-10", ["Acme Life RRSP": 1000])

    let read = try TrackerLedger.read(at: ledger.url)

    #expect(read.accounts.map(\.name) == ["Acme Life RRSP"])
}

@Test func refusesASchemaVersionItDoesNotKnow() throws {
    var ledger = try SampleLedger()
    try ledger.addAccount("Acme Life RRSP", owner: "Alex", taxBucket: "Registered")
    try ledger.setSchemaVersion(3)
    ledger.close()

    #expect(throws: TrackerReadError.unknownSchemaVersion(3)) {
        try TrackerLedger.read(at: ledger.url)
    }
}

@Test func saysWhenThereIsNoLedger() throws {
    let missing = FileManager.default.temporaryDirectory.appendingPathComponent("no-ledger-\(UUID().uuidString).db")
    #expect(throws: TrackerReadError.notFound(missing.path)) {
        try TrackerLedger.read(at: missing)
    }
    #expect(!FileManager.default.fileExists(atPath: missing.path))
}
