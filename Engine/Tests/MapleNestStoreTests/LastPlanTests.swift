import Foundation
import Testing
import MapleNestEngine
import MapleNestStore

private func freshDefaults() -> UserDefaults {
    UserDefaults(suiteName: "MapleNestStoreTests-\(UUID().uuidString)")!
}

@Test func firstLaunchCreatesThePlanFileFromTheStarterPlan() throws {
    let defaultURL = temporaryFile()
    let opened = try LastPlan(defaults: freshDefaults(), defaultURL: defaultURL).open(orStartWith: samplePlan)

    #expect(opened.plan == samplePlan())
    #expect(opened.file.url == defaultURL)
    #expect(try PlanFile(url: defaultURL).load() == samplePlan())
}

@Test func nextLaunchReopensTheSavedPlan() throws {
    let defaults = freshDefaults()
    let lastPlan = LastPlan(defaults: defaults, defaultURL: temporaryFile())
    let first = try lastPlan.open(orStartWith: samplePlan)
    var changed = first.plan
    changed.inflationRate = 0.025
    try first.file.save(changed)

    let next = try LastPlan(defaults: defaults, defaultURL: temporaryFile("other.maplenest")).open(orStartWith: samplePlan)
    #expect(next.plan == changed)
    #expect(next.file.url == first.file.url)
}

@Test func aMissingLastFileFallsBackToTheDefaultFile() throws {
    let defaults = freshDefaults()
    let gone = temporaryFile("gone.maplenest")
    let lastPlan = LastPlan(defaults: defaults, defaultURL: temporaryFile())
    lastPlan.remember(gone)

    let opened = try lastPlan.open(orStartWith: samplePlan)
    #expect(opened.file.url == lastPlan.defaultURL)
    #expect(!FileManager.default.fileExists(atPath: gone.path))
}
