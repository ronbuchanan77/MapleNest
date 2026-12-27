import Foundation
import Testing
import MapleNestEngine
import MapleNestStore
import SQLite3

/// A plan with every input the engine has today, using values that are easy to spot.
/// Matches the example in docs/plan-json-format.md.
func samplePlan() -> Plan {
    var plan = Plan(
        startYear: 2026,
        spouses: [
            Spouse(name: "Alex", birthDate: CalendarDate(1970, 5, 10), retirementDate: CalendarDate(2032, 7, 1),
                   planEndAge: 95, cppEstimate: 13_500, cppStartAge: 67, oasStartAge: 67, oasResidenceYears: 40),
            Spouse(name: "Spouse", birthDate: CalendarDate(1976, 9, 3), retirementDate: CalendarDate(2033, 1, 1),
                   planEndAge: 97, cppEstimate: 9_800, cppStartAge: 65, oasStartAge: 65, oasResidenceYears: 34,
                   workplacePension: WorkplacePension(yearlyAmount: 18_000, startAge: 60, indexed: false)),
        ],
        accounts: [
            Account(name: "Alex RRSP", owner: "Alex", type: .rrsp, balance: 548_200.25, expectedReturn: 0.055,
                    usesDefaultReturn: true),
            Account(name: "Spouse TFSA", owner: "Spouse", type: .tfsa, balance: 95_000, expectedReturn: 0.05),
            Account(name: "Joint cash", owner: "Alex", type: .nonRegistered, balance: 12_345.67, expectedReturn: 0.03,
                    costBase: 10_000),
        ],
        inflationRate: 0.021,
        defaultReturn: 0.055,
        recurringContributions: [
            RecurringContribution(name: "Alex's savings", amount: 1_500, frequency: .monthly, yearlyIncrease: 0.02,
                                  spouse: "Alex"),
            RecurringContribution(name: "Spouse's TFSA top-up", amount: 7_000, frequency: .yearly, spouse: "Spouse"),
        ],
        oneTimeEvents: [
            OneTimeEvent(name: "Inheritance", date: CalendarDate(2030, 6, 15), amount: 200_000, direction: .moneyIn),
            OneTimeEvent(name: "New car", date: CalendarDate(2033, 4, 1), amount: 45_000, direction: .moneyOut,
                         account: "Joint cash"),
        ],
        spendingPhases: [
            SpendingPhase(name: "Go-go", fromAge: 58, toAge: 69, yearlyTarget: 96_000),
            SpendingPhase(name: "Slow-go", fromAge: 70, toAge: 79, yearlyTarget: 84_000),
            SpendingPhase(name: "No-go", fromAge: 80, toAge: 97, yearlyTarget: 70_000),
        ]
    )
    plan.contributionRoom = [
        ContributionRoom(spouse: "Alex", rrspDeductionLimit: 22_400, tfsaRoom: 7_000, newRRSPRoomPerYear: 18_000,
                         marginalRate: 0.4341),
        ContributionRoom(spouse: "Spouse", rrspDeductionLimit: 14_100, tfsaRoom: 7_000, newRRSPRoomPerYear: 12_000,
                         fhsaRoom: 8_000),
    ]
    plan.contributionRoomUpdated = CalendarDate(2026, 1, 15)
    plan.spendingGoals = [
        SpendingGoal(name: "Travel", amount: 15000, fromAge: 60, toAge: 75, everyYears: 1),
        SpendingGoal(name: "Car", amount: 45000, fromAge: 62, toAge: 86, everyYears: 8),
        SpendingGoal(name: "Kitchen", amount: 60000, fromAge: 66),
    ]
    plan.withdrawalOverrides = [WithdrawalOverride(phase: "Go-go", shares: [.registered: 0.6, .tfsa: 0.4])]
    plan.legacyTarget = 500000
    plan.optimizationGoal = .leastLifetimeTax
    plan.home = Home(value: 950_000, growthRate: 0.03, downsizing: Downsizing(age: 78, amountReleased: 350_000))
    plan.mortgage = Mortgage(balance: 180_000, rate: 0.045, monthlyPayment: 3_000)
    return plan
}

func temporaryFile(_ name: String = "plan.maplenest") -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent("MapleNestStoreTests-\(UUID().uuidString)")
        .appendingPathComponent(name)
}

@Test func planRoundTripsThroughTheFile() throws {
    let url = temporaryFile()
    try PlanFile(url: url).save(samplePlan())

    // A fresh PlanFile, as on the next launch, reads back the same plan.
    let reopened = try PlanFile(url: url).load()
    #expect(reopened == samplePlan())
}

@Test func aNewFileHasNoPlanYet() throws {
    #expect(try PlanFile(url: temporaryFile()).load() == nil)
}

@Test func savingAgainReplacesThePlan() throws {
    let url = temporaryFile()
    let file = try PlanFile(url: url)
    try file.save(samplePlan())
    var changed = samplePlan()
    changed.inflationRate = 0.03
    changed.accounts.removeLast()
    try file.save(changed)

    #expect(try PlanFile(url: url).load() == changed)
}

@Test func theFileIsSQLite() throws {
    let url = temporaryFile()
    try PlanFile(url: url).save(samplePlan())
    let header = try Data(contentsOf: url).prefix(16)
    #expect(String(decoding: header, as: UTF8.self) == "SQLite format 3\u{0}")
}

@Test func trackerMappingsAndSnapshotMonthAreSavedInTheFile() throws {
    let url = temporaryFile()
    var plan = samplePlan()
    plan.snapshotMonth = "2026-11"
    plan.accounts[0].tracker = TrackerAccountRef(id: "7F1C-RRSP", name: "Acme Life RRSP")
    try PlanFile(url: url).save(plan)

    #expect(try PlanFile(url: url).load() == plan)
}

/// Version 1.0 saved Scenarios in their own table. They must survive until the feature returns.
@Test func scenariosSavedByAnOlderVersionStayInTheFileAndItsBackups() throws {
    let url = temporaryFile()
    try PlanFile(url: url).save(samplePlan())
    try sqlite(url, "CREATE TABLE scenarios (id TEXT PRIMARY KEY, position INTEGER NOT NULL, name TEXT NOT NULL, json TEXT NOT NULL, is_baseline INTEGER NOT NULL DEFAULT 0)")
    try sqlite(url, "INSERT INTO scenarios VALUES ('A', 0, 'Retire sooner', '{}', 1)")

    let file = try PlanFile(url: url)
    try file.save(samplePlan())
    let copy = url.deletingLastPathComponent().appendingPathComponent("copy.maplenest")
    try file.writeCopy(to: copy)

    #expect(try file.load() == samplePlan())
    #expect(try sqlite(url, "SELECT name FROM scenarios") == "Retire sooner")
    #expect(try sqlite(copy, "SELECT name FROM scenarios") == "Retire sooner")
}

/// Runs one statement on the file directly and returns the first column of its first row, if any.
@discardableResult
private func sqlite(_ url: URL, _ sql: String) throws -> String? {
    var db: OpaquePointer?, statement: OpaquePointer?
    defer { sqlite3_finalize(statement); sqlite3_close(db) }
    try #require(sqlite3_open(url.path, &db) == SQLITE_OK)
    try #require(sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK)
    return sqlite3_step(statement) == SQLITE_ROW ? sqlite3_column_text(statement, 0).map { String(cString: $0) } : nil
}
