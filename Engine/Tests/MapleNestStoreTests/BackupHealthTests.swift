import Foundation
import Testing
import MapleNestStore

private let now = Date(timeIntervalSince1970: 1_800_000_000)
private let folder = BackupFolder(url: URL(filePath: "/tmp/Backups"))

private func health(folder: BackupFolder? = folder, hoursAgo: Double?, problem: String? = nil) -> BackupHealth {
    BackupHealth(folder: folder, newest: hoursAgo.map { now.addingTimeInterval(-$0 * 3600) },
                 problem: problem, now: now)
}

@Test func aBackupUpToTwoDaysOldIsRecent() {
    #expect(health(hoursAgo: 0) == .recent(now))
    #expect(health(hoursAgo: 48) == .recent(now.addingTimeInterval(-48 * 3600)))
}

@Test func aBackupOlderThanTwoDaysIsStale() {
    #expect(health(hoursAgo: 49) == .stale(now.addingTimeInterval(-49 * 3600)))
}

@Test func aFolderWithNoBackupsHasNeverBeenBackedUp() {
    #expect(health(hoursAgo: nil) == .never)
}

@Test func withoutAFolderBackupIsNotSetUp() {
    #expect(health(folder: nil, hoursAgo: nil) == .notSetUp)
}

@Test func aProblemIsAFailureEvenWithARecentBackup() {
    #expect(health(hoursAgo: 1, problem: "Disk full") == .failed(last: now.addingTimeInterval(-3600)))
    #expect(health(hoursAgo: nil, problem: "Disk full") == .failed(last: nil))
}
