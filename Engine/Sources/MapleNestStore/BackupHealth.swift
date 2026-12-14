import Foundation

/// Whether there is a recent Backup: the one thing the main window says about Backups.
public enum BackupHealth: Equatable, Sendable {
    /// No Backup Folder has been chosen.
    case notSetUp
    /// Writing or reading Backups went wrong. `last` is the newest Backup there is, if any.
    case failed(last: Date?)
    /// A folder is chosen but holds no Backup.
    case never
    case recent(Date)
    case stale(Date)

    /// Two days: a Backup is written at least daily while MapleNest is open, so anything older
    /// means a daily Backup was missed.
    public static let recentAge: TimeInterval = 2 * 86_400

    public init(folder: BackupFolder?, newest: Date?, problem: String?, now: Date) {
        if folder == nil {
            self = .notSetUp
        } else if problem != nil {
            self = .failed(last: newest)
        } else if let newest {
            self = now.timeIntervalSince(newest) <= Self.recentAge ? .recent(newest) : .stale(newest)
        } else {
            self = .never
        }
    }
}
