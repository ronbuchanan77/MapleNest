import Testing
import MapleNestEngine

// The CPP and OAS timing grid: every start-age pair for one Spouse, each cell the optimizer re-run at
// those ages and compared with the plan's current start ages. A short plan keeps the 66 runs quick.

/// Alex, 60 in 2026 and retired, with CPP and full OAS. His wife, also retired, has CPP of her own.
private func timingPlan(goal: OptimizationGoal = .largestEstate) -> Plan {
    let alex = Spouse(name: "Alex", birthDate: CalendarDate(1966, 2, 1), retirementDate: CalendarDate(2025, 1, 1),
                     planEndAge: 75, cppEstimate: 15_000, cppStartAge: 65, oasStartAge: 65)
    let spouse = Spouse(name: "Spouse", birthDate: CalendarDate(1967, 6, 1), retirementDate: CalendarDate(2025, 1, 1),
                        planEndAge: 75, cppEstimate: 9_000, cppStartAge: 65, oasStartAge: 65)
    var plan = Plan(startYear: 2026, spouses: [alex, spouse],
                    accounts: [Account(name: "RRSP", owner: "Alex", type: .rrsp, balance: 600_000, expectedReturn: 0.04),
                               Account(name: "TFSA", owner: "Spouse", type: .tfsa, balance: 150_000, expectedReturn: 0.04)],
                    inflationRate: 0.02,
                    spendingPhases: [SpendingPhase(name: "Retirement", fromAge: 60, toAge: 110, yearlyTarget: 55_000)])
    plan.optimizationGoal = goal
    return plan
}

/// One grid for Alex, shared by the tests: each grid is 66 optimizer runs, slow in a debug build.
private let ronsGrid = timingGrid(timingPlan(), spouse: 0, rules: .rules2026)

@Test func theGridHasEveryCPPAgeFrom60To70AgainstEveryOASAgeFrom65To70() {
    let grid = ronsGrid
    #expect(grid.cppAges == Array(60...70))
    #expect(grid.oasAges == Array(65...70))
    #expect(grid.cells.count == 66)
    #expect(Set(grid.cells.map(\.startAges)).count == 66)
}

@Test func aCellMatchesASingleProjectionAtThoseStartAges() {
    let plan = timingPlan()
    let grid = ronsGrid
    for ages in [StartAges(cpp: 60, oas: 65), StartAges(cpp: 70, oas: 70), StartAges(cpp: 67, oas: 66)] {
        let single = project(plan.withStartAges(ages, forSpouse: 0), rules: .rules2026, goal: plan.optimizationGoal)
        let cell = grid.cell(ages)!
        #expect(cell.numbers(in: .future) == HeadlineNumbers(single))
        #expect(cell.numbers(in: .today) == HeadlineNumbers(single.valued(in: .today)))
    }
}

@Test func eachCellShowsItsChangeInEstateLifetimeTaxAndFundedPercentAgainstTheCurrentAges() {
    let plan = timingPlan()
    let grid = ronsGrid
    #expect(grid.current == StartAges(cpp: 65, oas: 65))
    let current = HeadlineNumbers(project(plan, rules: .rules2026, goal: plan.optimizationGoal))
    #expect(grid.cell(grid.current)!.numbers(in: .future) == current)

    let cell = grid.cell(StartAges(cpp: 70, oas: 70))!
    let changes = cell.changes(from: grid.baseline, in: .future)
    #expect(changes.map(\.measure) == [.estate, .lifetimeTax, .fundedPercent])
    #expect(changes[0].change == cell.numbers(in: .future).estate! - current.estate!)
    #expect(changes[1].change == cell.numbers(in: .future).lifetimeTax! - current.lifetimeTax!)
    #expect(changes[2].change == cell.numbers(in: .future).fundedPercent! - current.fundedPercent!)
    // Delaying both pensions five years changes the plan.
    #expect(changes[0].verdict != .same)
    // The current cell changes nothing.
    #expect(grid.cell(grid.current)!.changes(from: grid.baseline, in: .today).allSatisfy { $0.verdict == .same })
}

@Test func adoptingACellSetsThatSpousesStartAgesOnly() {
    let plan = timingPlan()
    let adopted = plan.withStartAges(StartAges(cpp: 68, oas: 67), forSpouse: 1)
    #expect(adopted.spouses[1].cppStartAge == 68)
    #expect(adopted.spouses[1].oasStartAge == 67)
    #expect(adopted.spouses[0] == plan.spouses[0])
    var expected = plan
    expected.spouses[1].cppStartAge = 68
    expected.spouses[1].oasStartAge = 67
    #expect(adopted == expected)
}

@Test func theBestCellIsTheOneThePlansGoalRanksHighest() {
    let grid = ronsGrid  // The plan's goal is the largest estate.
    let best = grid.best!
    let others = grid.cells.filter { $0.startAges != best.startAges }
    let bestEstate = best.numbers(in: .future).estate!
    #expect(others.allSatisfy { $0.numbers(in: .future).estate! <= bestEstate + 1 })
}

// Timed only in a release build, as the app runs; a debug build is many times slower.
#if !DEBUG
@Test func theGridRunsQuicklyEnoughToFeelInteractive() {
    let plan = timingPlan()
    let clock = ContinuousClock()
    let elapsed = clock.measure { _ = timingGrid(plan, spouse: 0, rules: .rules2026) }
    // About 1.2 seconds on its own; the limit leaves room for the rest of the suite running at once.
    #expect(elapsed < .seconds(30), "\(elapsed)")
}
#endif

@Test func withNoCPPTheBestCellKeepsTheCurrentCPPStartAge() {
    // Without a CPP estimate every CPP start age gives the same result, so the best cell should not
    // move the CPP start age away from the plan's.
    var plan = timingPlan()
    plan.spouses[0].cppEstimate = 0
    plan.spouses[0].cppStartAge = 66
    let grid = timingGrid(plan, spouse: 0, rules: .rules2026)
    #expect(grid.best!.startAges.cpp == 66)
}
