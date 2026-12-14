import Foundation
import MapleNestEngine

/// The folder Alex picks for Backups, normally the one the Google Drive desktop app syncs (ADR 0004).
/// A Backup is a plain copy of the plan file; MapleNest never talks to Google.
public struct BackupFolder: Sendable {
    /// How many Backups to keep (ADR 0004: the last 30).
    public static let defaultKeep = 30

    public let url: URL
    public let keep: Int

    public init(url: URL, keep: Int = BackupFolder.defaultKeep) {
        self.url = url
        self.keep = keep
    }

    public static let defaultsKey = "backupFolder"

    /// How the folder is named in Settings: "Google Drive" for any folder the Google Drive
    /// desktop app syncs, otherwise the folder's own name.
    public var displayName: String {
        let path = url.path
        if path.contains("/GoogleDrive-") || path.contains("/Google Drive") { return "Google Drive" }
        return url.lastPathComponent
    }

    /// The folder Alex chose, or nil if they have not chosen one yet.
    public static func remembered(in defaults: UserDefaults = .standard) -> BackupFolder? {
        defaults.url(forKey: defaultsKey).map { BackupFolder(url: $0) }
    }

    /// Remembers this folder so later launches keep backing up to it.
    public func remember(in defaults: UserDefaults = .standard) {
        defaults.set(url, forKey: Self.defaultsKey)
    }

    /// Writes a Backup of `planFile` stamped with `date`, then deletes the oldest Backups beyond `keep`.
    @discardableResult
    public func backUp(_ planFile: PlanFile, at date: Date = Date()) throws -> Backup {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        let backup = Backup(url: url.appendingPathComponent(Backup.fileName(for: date)), date: date)
        // Write under a hidden name first so the sync app never uploads a half-written Backup.
        let partial = url.appendingPathComponent(".\(UUID().uuidString).partial")
        defer { try? fileManager.removeItem(at: partial) }
        try planFile.writeCopy(to: partial)
        if fileManager.fileExists(atPath: backup.url.path) {
            _ = try fileManager.replaceItemAt(backup.url, withItemAt: partial)
        } else {
            try fileManager.moveItem(at: partial, to: backup.url)
        }
        for old in try list().dropFirst(keep) {
            try fileManager.removeItem(at: old.url)
        }
        return backup
    }

    /// The daily Backup: writes one if the newest Backup is a day old or more, or there is none.
    /// Returns the new Backup, or nil if none was due.
    @discardableResult
    public func backUpIfDue(_ planFile: PlanFile, at date: Date = Date()) throws -> Backup? {
        if let newest = try list().first, date.timeIntervalSince(newest.date) < 86_400 { return nil }
        return try backUp(planFile, at: date)
    }

    /// Replaces the plan in `planFile` with the one in `backup` and returns it. The plan being
    /// replaced is backed up first (stamped `date`), so a restore can itself be undone. A Backup that
    /// does not hold a readable plan is refused and nothing changes.
    @discardableResult
    public func restore(_ backup: Backup, into planFile: PlanFile, at date: Date = Date()) throws -> Plan {
        let fileManager = FileManager.default
        // Check a copy, so neither the Backup nor the plan file is touched until the plan reads.
        let incoming = planFile.url.deletingLastPathComponent()
            .appendingPathComponent(".restore-\(UUID().uuidString).maplenest")
        defer { try? fileManager.removeItem(at: incoming) }
        try fileManager.copyItem(at: backup.url, to: incoming)
        guard let plan = try PlanFile(url: incoming).load() else {
            throw PlanFileError(description: "The Backup \(backup.url.lastPathComponent) holds no plan.")
        }
        try backUp(planFile, at: date)
        _ = try fileManager.replaceItemAt(planFile.url, withItemAt: incoming)
        return plan
    }

    /// The Backups in the folder, newest first. Other files in the folder are left alone.
    public func list() throws -> [Backup] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
            .compactMap(Backup.init(url:))
            .sorted { $0.date > $1.date }
    }
}

/// One Backup file: `MapleNest Backup 2026-12-12 at 14.30.05.maplenest`. The time comes from the
/// name, not the file's dates, because syncing can change those.
public struct Backup: Sendable, Hashable {
    public let url: URL
    public let date: Date

    static let prefix = "MapleNest Backup "
    static let suffix = ".maplenest"

    init(url: URL, date: Date) {
        self.url = url
        self.date = date
    }

    init?(url: URL) {
        let name = url.lastPathComponent
        guard name.hasPrefix(Self.prefix), name.hasSuffix(Self.suffix) else { return nil }
        let stamp = name.dropFirst(Self.prefix.count).dropLast(Self.suffix.count)
        guard let date = Self.formatter().date(from: String(stamp)) else { return nil }
        self.init(url: url, date: date)
    }

    static func fileName(for date: Date) -> String {
        prefix + formatter().string(from: date) + suffix
    }

    private static func formatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return formatter
    }
}
