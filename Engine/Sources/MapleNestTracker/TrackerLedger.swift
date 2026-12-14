import Foundation
import InvestmentTrackerCore

/// InvestmentTracker's ledger, read through InvestmentTrackerCore and never written (ADR 0002).
public enum TrackerLedger {
    /// The ledger schema versions (PRAGMA user_version) this reader understands.
    public static let knownSchemaVersions: Set<Int> = [2]

    /// Reads every account and month-end balance. The file is opened read-only.
    public static func read(at url: URL) throws -> LedgerRead {
        guard FileManager.default.fileExists(atPath: url.path) else { throw TrackerReadError.notFound(url.path) }
        do {
            let db = try Database(path: url.path, readOnly: true)
            defer { db.close() }
            return try read(db)
        } catch let error as TrackerReadError {
            throw error
        } catch {
            throw TrackerReadError.unreadable(error.localizedDescription)
        }
    }

    private static func read(_ db: Database) throws -> LedgerRead {
        let version = Int(try db.get("PRAGMA user_version")?.int("user_version") ?? 0)
        guard knownSchemaVersions.contains(version) else { throw TrackerReadError.unknownSchemaVersion(version) }
        let accounts = try db.all("""
            SELECT a.id, a.name, a.alias, a.tax_bucket, a.active, i.name AS institution, o.name AS owner
            FROM accounts a JOIN institutions i ON i.id = a.institution_id JOIN owners o ON o.id = a.owner_id
            ORDER BY a.active DESC, a.sort_order, a.name
            """).map { row in
            TrackerAccount(
                id: row.string("id") ?? "",
                name: row.string("alias") ?? row.string("name") ?? "",
                institution: row.string("institution") ?? "",
                owner: row.string("owner") ?? "",
                taxBucket: row.string("tax_bucket") ?? "",
                isActive: (row.int("active") ?? 1) != 0
            )
        }
        return LedgerRead(accounts: accounts, months: try months(db))
    }

    /// Month-end balances, oldest first. A month is incomplete when an active account that had a
    /// balance in an earlier month has none in it: InvestmentTracker's own rule (LedgerService.buildSeries).
    private static func months(_ db: Database) throws -> [TrackerMonth] {
        let rows = try db.all("""
            SELECT substr(s.snapshot_date, 1, 7) AS month, b.account_id, b.balance_cents
            FROM balances b JOIN snapshots s ON s.id = b.snapshot_id
            ORDER BY s.snapshot_date
            """)
        let activeIDs = try db.all("SELECT id FROM accounts WHERE active = 1").compactMap { $0.string("id") }
        var order: [String] = []
        var balances: [String: [String: Double]] = [:]
        var firstMonth: [String: String] = [:]
        for row in rows {
            guard let month = row.string("month"), let id = row.string("account_id"),
                  let cents = row.int("balance_cents") else { continue }
            if balances[month] == nil { order.append(month) }
            balances[month, default: [:]][id] = Double(cents) / 100
            if firstMonth[id] == nil { firstMonth[id] = month }
        }
        return order.map { month in
            let present = balances[month] ?? [:]
            let missing = activeIDs.filter { id in
                present[id] == nil && (firstMonth[id].map { $0 < month } ?? false)
            }
            return TrackerMonth(month: month, balances: present, missingAccountIDs: missing)
        }
    }
}

/// Everything MapleNest takes from one read of the ledger.
public struct LedgerRead: Sendable, Equatable {
    public var accounts: [TrackerAccount]
    /// Every month with a balance, oldest first.
    public var months: [TrackerMonth]

    /// The latest complete month: the plan's Snapshot. Nil until one month is complete.
    public var snapshot: TrackerMonth? { months.last(where: \.isComplete) }

    /// Months with an active account's balance missing, flagged and never used as the Snapshot.
    public var incompleteMonths: [String] { months.filter { !$0.isComplete }.map(\.month) }
}

/// One month-end in the ledger.
public struct TrackerMonth: Sendable, Equatable {
    /// "YYYY-MM".
    public var month: String
    /// Month-end balance in dollars, by tracker account ID.
    public var balances: [String: Double]
    /// Active accounts with a balance in an earlier month but none in this one.
    public var missingAccountIDs: [String]

    public var isComplete: Bool { missingAccountIDs.isEmpty }
    public var year: Int { Int(month.prefix(4)) ?? 0 }
}

/// An account as InvestmentTracker records it. Its tax bucket is the tracker's term; the plan's
/// Account Type is confirmed by Alex when the account is mapped.
public struct TrackerAccount: Sendable, Equatable, Identifiable {
    public var id: String
    /// The name InvestmentTracker shows: its alias if one is set, otherwise its name.
    public var name: String
    public var institution: String
    public var owner: String
    public var taxBucket: String
    /// False once the account is closed in InvestmentTracker.
    public var isActive: Bool
}

public enum TrackerReadError: Error, Equatable, CustomStringConvertible {
    /// No ledger at this path.
    case notFound(String)
    /// The ledger was written by an InvestmentTracker newer (or older) than this MapleNest understands.
    case unknownSchemaVersion(Int)
    /// The file could not be opened or read as a ledger.
    case unreadable(String)

    public var description: String {
        switch self {
        case .notFound(let path):
            "No InvestmentTracker ledger at \(path)."
        case .unknownSchemaVersion(let version):
            "InvestmentTracker's ledger is version \(version), which this MapleNest doesn't know. Showing the last good read."
        case .unreadable(let message):
            "InvestmentTracker's ledger could not be read: \(message)"
        }
    }
}
