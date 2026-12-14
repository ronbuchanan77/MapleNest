import Foundation
import InvestmentTrackerCore

/// A small InvestmentTracker ledger in a temporary folder, written with InvestmentTrackerCore itself
/// so the tests read exactly what the tracker writes. Never Alex's real ledger.
struct SampleLedger {
    let url: URL
    let service: LedgerService
    private(set) var accountIDs: [String: String] = [:]

    init() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("MapleNestTrackerTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        url = folder.appendingPathComponent("ledger-v2.db")
        service = try LedgerService(path: url.path)
    }

    /// Adds an account and returns its tracker ID. Owners and institutions are created as needed.
    @discardableResult
    mutating func addAccount(_ name: String, owner: String, institution: String = "Acme Life", taxBucket: String) throws -> String {
        let ownerID = try service.listOwners().first { $0.name == owner }?.id ?? service.createOwner(name: owner).id
        let institutionID = try service.listInstitutions().first { $0.name == institution }?.id
            ?? service.createInstitution(name: institution).id
        let account = try service.createAccount(
            NewAccount(institutionId: institutionID, ownerId: ownerID, name: name, taxBucket: taxBucket))
        accountIDs[name] = account.id
        return account.id
    }

    /// Records month-end balances, in dollars, for the named accounts.
    func record(_ month: String, _ balances: [String: Double]) throws {
        try service.saveBalances(month, balances.map { name, dollars in
            BalanceEntry(accountId: accountIDs[name]!, cents: Int64((dollars * 100).rounded()))
        })
    }

    func deactivate(_ name: String) throws {
        try service.updateAccount(accountIDs[name]!, AccountPatch(active: false))
    }

    /// Makes the file look like it came from a newer InvestmentTracker.
    func setSchemaVersion(_ version: Int) throws {
        try service.db.exec("PRAGMA user_version = \(version);")
    }

    /// Closes the tracker's connection, as when InvestmentTracker is not running.
    func close() { service.db.close() }
}
