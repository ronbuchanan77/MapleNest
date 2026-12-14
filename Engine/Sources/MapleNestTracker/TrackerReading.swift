import Foundation
import InvestmentTrackerCore

/// The latest good read of InvestmentTracker's ledger, kept when a later read fails (ADR 0002).
public struct TrackerReading: Sendable {
    /// The last read that succeeded, or nil if none has yet.
    public private(set) var lastGoodRead: LedgerRead?
    /// When the last good read happened.
    public private(set) var readAt: Date?
    /// Why the latest read failed, or nil when it succeeded.
    public private(set) var problem: String?

    public init() {}

    /// Reads the ledger again. On failure the last good read stays and `problem` says why.
    public mutating func refresh(from url: URL, now: Date = Date()) {
        do {
            lastGoodRead = try TrackerLedger.read(at: url)
            readAt = now
            problem = nil
        } catch {
            problem = String(describing: error)
        }
    }

    /// Records that no ledger could be found, keeping the last good read.
    public mutating func noLedger() {
        problem = "InvestmentTracker's ledger was not found. Choose it to read your accounts."
    }
}

/// Where the ledger is: a file Alex picked, if it still exists, otherwise InvestmentTracker's
/// standard location.
public struct TrackerLedgerLocation {
    public static let defaultsKey = "trackerLedgerFile"

    public let defaults: UserDefaults
    public let standard: URL

    public init(defaults: UserDefaults = .standard, standard: URL = TrackerLedgerLocation.standardFile) {
        self.defaults = defaults
        self.standard = standard
    }

    /// ~/Library/Application Support/InvestmentTracker/ledger-v2.db, as InvestmentTrackerCore defines it.
    public static var standardFile: URL { LedgerLocation.ledgerFile }

    /// The ledger to read, or nil if there is none to find (MapleNest then offers a file picker).
    public var ledgerURL: URL? {
        if let chosen = defaults.url(forKey: Self.defaultsKey), FileManager.default.fileExists(atPath: chosen.path) {
            return chosen
        }
        return FileManager.default.fileExists(atPath: standard.path) ? standard : nil
    }

    /// Remembers a ledger Alex picked with the file picker.
    public func choose(_ url: URL) {
        defaults.set(url, forKey: Self.defaultsKey)
    }
}
