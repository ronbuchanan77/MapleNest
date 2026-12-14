import Foundation
import Testing
import MapleNestEngine
import MapleNestStore

@Test func aNewFileHasNoScenariosAndTheMainPlanIsTheBaseline() throws {
    let scenarios = try PlanFile(url: temporaryFile()).loadScenarios()
    #expect(scenarios.list.isEmpty)
    #expect(scenarios.baselineID == nil)
}

@Test func scenariosAndTheBaselineAreSavedInThePlanFile() throws {
    let url = temporaryFile()
    var scenarios = Scenarios()
    var earlier = samplePlan()
    earlier.spouses[0].retirementDate = CalendarDate(2030, 7, 1)
    let retireEarly = scenarios.add(named: "Retire 2 years sooner", copying: earlier)
    _ = scenarios.add(named: "More travel", copying: samplePlan())
    scenarios.baselineID = retireEarly
    try PlanFile(url: url).saveScenarios(scenarios)

    let reopened = try PlanFile(url: url).loadScenarios()
    #expect(reopened == scenarios)
    #expect(reopened.list.map(\.name) == ["Retire 2 years sooner", "More travel"])
    #expect(reopened.baseline?.plan.spouses[0].retirementDate == CalendarDate(2030, 7, 1))
}

@Test func savingScenariosLeavesTheMainPlanAlone() throws {
    let file = try PlanFile(url: temporaryFile())
    try file.save(samplePlan())
    var scenarios = Scenarios()
    _ = scenarios.add(named: "What if", copying: samplePlan())
    try file.saveScenarios(scenarios)
    try file.saveScenarios(Scenarios())

    #expect(try file.load() == samplePlan())
    #expect(try file.loadScenarios().list.isEmpty)
}

@Test func renamingAndDeletingAScenario() {
    var scenarios = Scenarios()
    let first = scenarios.add(named: "Delay CPP", copying: samplePlan())
    let second = scenarios.add(named: "Inheritance", copying: samplePlan())
    scenarios.rename(first, to: "Delay CPP and OAS to 70")
    scenarios.delete(second)

    #expect(scenarios.list.map(\.name) == ["Delay CPP and OAS to 70"])
}

@Test func deletingTheBaselineScenarioMakesTheMainPlanTheBaselineAgain() {
    var scenarios = Scenarios()
    let id = scenarios.add(named: "Retire sooner", copying: samplePlan())
    scenarios.baselineID = id
    scenarios.delete(id)

    #expect(scenarios.baselineID == nil)
    #expect(scenarios.baseline == nil)
}

@Test func aBlankNameKeepsTheOldName() {
    var scenarios = Scenarios()
    let id = scenarios.add(named: "More travel", copying: samplePlan())
    scenarios.rename(id, to: "   ")
    #expect(scenarios.list[0].name == "More travel")
}

@Test func newScenarioNamesDoNotRepeat() {
    var scenarios = Scenarios()
    #expect(scenarios.unusedName() == "New scenario")
    _ = scenarios.add(named: scenarios.unusedName(), copying: samplePlan())
    #expect(scenarios.unusedName() == "New scenario 2")
}

@Test func aBackupCarriesTheScenarios() throws {
    let file = try PlanFile(url: temporaryFile())
    try file.save(samplePlan())
    var scenarios = Scenarios()
    scenarios.baselineID = scenarios.add(named: "What if", copying: samplePlan())
    try file.saveScenarios(scenarios)
    let copy = file.url.deletingLastPathComponent().appendingPathComponent("copy.maplenest")
    try file.writeCopy(to: copy)

    #expect(try PlanFile(url: copy).loadScenarios() == scenarios)
}
