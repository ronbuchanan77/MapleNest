import Foundation
import Testing
import MapleNestEngine
import MapleNestStore

/// A plan file in a temp folder holding `plan`, and an empty temp Backup folder.
private func planFileAndBackupFolder(_ plan: Plan = samplePlan()) throws -> (PlanFile, URL) {
    let file = try PlanFile(url: temporaryFile())
    try file.save(plan)
    let folder = temporaryFile("Backups")
    return (file, folder)
}

private func date(_ text: String) -> Date {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
    return formatter.date(from: text)!
}

@Test func aBackupHoldsThePlanAndIsListedWithItsTime() throws {
    let (file, folder) = try planFileAndBackupFolder()
    let backups = BackupFolder(url: folder)

    try backups.backUp(file, at: date("2026-12-12 14:30:05"))

    let listed = try backups.list()
    #expect(listed.map(\.date) == [date("2026-12-12 14:30:05")])
    #expect(try PlanFile(url: listed[0].url).load() == samplePlan())
}

@Test func onlyTheLast30BackupsAreKept() throws {
    let (file, folder) = try planFileAndBackupFolder()
    let backups = BackupFolder(url: folder)
    let first = date("2026-01-01 09:00:00")

    for day in 0..<33 {
        try backups.backUp(file, at: first.addingTimeInterval(Double(day) * 86_400))
    }

    let listed = try backups.list()
    #expect(listed.count == 30)
    #expect(listed.first?.date == date("2026-02-02 09:00:00"))
    #expect(listed.last?.date == date("2026-01-04 09:00:00"))
    let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
    #expect(files.count == 30)
}

@Test func rotationLeavesOtherFilesInTheFolderAlone() throws {
    let (file, folder) = try planFileAndBackupFolder()
    let backups = BackupFolder(url: folder, keep: 2)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let other = folder.appendingPathComponent("Tax return 2025.pdf")
    try Data("not a backup".utf8).write(to: other)

    for minute in 0..<4 {
        try backups.backUp(file, at: date("2026-12-12 10:00:00").addingTimeInterval(Double(minute) * 60))
    }

    #expect(try backups.list().count == 2)
    #expect(FileManager.default.fileExists(atPath: other.path))
}

@Test func theDailyBackupIsWrittenOnlyWhenNoneIsUnderADayOld() throws {
    let (file, folder) = try planFileAndBackupFolder()
    let backups = BackupFolder(url: folder)

    #expect(try backups.backUpIfDue(file, at: date("2026-12-10 08:00:00")) != nil)
    #expect(try backups.backUpIfDue(file, at: date("2026-12-11 07:59:59")) == nil)
    #expect(try backups.backUpIfDue(file, at: date("2026-12-11 08:00:00")) != nil)

    #expect(try backups.list().map(\.date) == [date("2026-12-11 08:00:00"), date("2026-12-10 08:00:00")])
}

@Test func restoringABackupPutsItsPlanBackInThePlanFile() throws {
    let (file, folder) = try planFileAndBackupFolder()
    let backups = BackupFolder(url: folder)
    let backup = try backups.backUp(file, at: date("2026-12-01 09:00:00"))
    var changed = samplePlan()
    changed.inflationRate = 0.04
    try file.save(changed)

    let restored = try backups.restore(backup, into: file, at: date("2026-12-12 15:00:00"))

    #expect(restored == samplePlan())
    #expect(try PlanFile(url: file.url).load() == samplePlan())
}

@Test func restoringFirstBacksUpThePlanItReplaces() throws {
    let (file, folder) = try planFileAndBackupFolder()
    let backups = BackupFolder(url: folder)
    let backup = try backups.backUp(file, at: date("2026-12-01 09:00:00"))
    var changed = samplePlan()
    changed.inflationRate = 0.04
    try file.save(changed)

    try backups.restore(backup, into: file, at: date("2026-12-12 15:00:00"))

    let newest = try #require(try backups.list().first)
    #expect(newest.date == date("2026-12-12 15:00:00"))
    #expect(try PlanFile(url: newest.url).load() == changed)
}

@Test func aBackupThatIsNotAPlanIsRefusedAndThePlanFileIsUntouched() throws {
    let (file, folder) = try planFileAndBackupFolder()
    let backups = BackupFolder(url: folder)
    let backup = try backups.backUp(file, at: date("2026-12-01 09:00:00"))
    try Data("damaged in sync".utf8).write(to: backup.url)

    #expect(throws: (any Error).self) {
        try backups.restore(backup, into: file, at: date("2026-12-12 15:00:00"))
    }
    #expect(try PlanFile(url: file.url).load() == samplePlan())
}

@Test func theChosenFolderIsRememberedForNextLaunch() throws {
    let defaults = UserDefaults(suiteName: "MapleNestStoreTests-\(UUID().uuidString)")!
    #expect(BackupFolder.remembered(in: defaults) == nil)

    let folder = temporaryFile("My Drive/MapleNest")
    BackupFolder(url: folder).remember(in: defaults)

    #expect(BackupFolder.remembered(in: defaults)?.url == folder)
}
