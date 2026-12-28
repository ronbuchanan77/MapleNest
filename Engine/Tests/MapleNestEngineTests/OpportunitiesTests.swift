import Testing
import MapleNestEngine

// Opportunities: changes the engine tries on the plan (each Spouse's best CPP and OAS start ages from
// the timing grid, and handing overridden phases back to the optimizer, whose candidates include the
// RRSP meltdowns), listed only when they improve the plan's Optimization Goal, largest effect first.

/// Alex, 60 in 2026 and retired, with CPP and full OAS. His wife, also retired, has CPP of her own.
private func timingPlan() -> Plan {
    let alex = Spouse(name: "Alex", birthDate: CalendarDate(1966, 2, 1), retirementDate: CalendarDate(2025, 1, 1),
                     planEndAge: 75, cppEstimate: 15_000, cppStartAge: 65, oasStartAge: 65)
    let spouse = Spouse(name: "Spouse", birthDate: CalendarDate(1967, 6, 1), retirementDate: CalendarDate(2025, 1, 1),
                        planEndAge: 75, cppEstimate: 9_000, cppStartAge: 65, oasStartAge: 65)
    var plan = Plan(startYear: 2026, spouses: [alex, spouse],
                    accounts: [Account(name: "RRSP", owner: "Alex", type: .rrsp, balance: 600_000, expectedReturn: 0.04),
                               Account(name: "TFSA", owner: "Spouse", type: .tfsa, balance: 150_000, expectedReturn: 0.04)],
                    inflationRate: 0.02,
                    spendingPhases: [SpendingPhase(name: "Retirement", fromAge: 60, toAge: 110, yearlyTarget: 55_000)])
    plan.optimizationGoal = .largestEstate
    return plan
}

/// Both grids, shared by the tests: each is 66 optimizer runs, slow in a debug build.
private let grids = [timingGrid(timingPlan(), spouse: 0, rules: .rules2026),
                     timingGrid(timingPlan(), spouse: 1, rules: .rules2026)]
private let found = opportunities(timingPlan(), rules: .rules2026, grids: grids)

/// Alex, 70 in 2026 and retired with no benefits, an RRSP and a TFSA. An override draws the TFSA first,
/// leaving the RRSP to be taxed in one lump on the final return.
private func overriddenPlan(goal: OptimizationGoal) -> Plan {
    let alex = Spouse(name: "Alex", birthDate: CalendarDate(1956, 1, 10), retirementDate: CalendarDate(2020, 1, 1),
                     planEndAge: 80, oasResidenceYears: 0)
    let spouse = Spouse(name: "Spouse", birthDate: CalendarDate(1956, 3, 1), retirementDate: CalendarDate(2020, 1, 1),
                        planEndAge: 80, oasResidenceYears: 0)
    var plan = Plan(startYear: 2026, spouses: [alex, spouse],
                    accounts: [Account(name: "RRSP", owner: "Alex", type: .rrsp, balance: 300_000, expectedReturn: 0.03),
                               Account(name: "TFSA", owner: "Alex", type: .tfsa, balance: 300_000, expectedReturn: 0.03)],
                    inflationRate: 0.02,
                    spendingPhases: [SpendingPhase(name: "Retirement", fromAge: 60, toAge: 110, yearlyTarget: 40_000)])
    plan.optimizationGoal = goal
    plan.setWithdrawalOverride(WithdrawalOverride(phase: "Retirement", shares: [.tfsa: 1]))
    return plan
}

private func expectDollars(_ actual: Double, _ expected: Double, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(abs(actual - expected) < 0.01, "\(actual) is not \(expected)", sourceLocation: sourceLocation)
}

@Test func eachSpousesBestStartAgesAreAnOpportunityWithTheirEffectOnTheEstate() {
    let plan = timingPlan()
    let base = project(plan, rules: .rules2026, goal: .largestEstate)
    for grid in grids {
        let best = grid.best!.startAges
        let match = found.first { $0.change == .startAges(best, spouse: grid.spouse) }
        guard best != grid.current else {
            #expect(match == nil)
            continue
        }
        let changed = plan.withStartAges(best, forSpouse: grid.spouse)
        let alt = project(changed, rules: .rules2026, goal: .largestEstate)
        guard alt.afterTaxEstate - base.afterTaxEstate > 1 else { continue }
        let opportunity = try! #require(match)
        #expect(opportunity.plan == changed)
        #expect(opportunity.measure == .estate)
        expectDollars(opportunity.effect(in: .future), alt.afterTaxEstate - base.afterTaxEstate)
        expectDollars(opportunity.effect(in: .today),
                      alt.valued(in: .today).afterTaxEstate - base.valued(in: .today).afterTaxEstate)
    }
    // Delaying Alex's CPP and OAS from 65 leaves more for this plan.
    #expect(found.contains { if case .startAges(_, spouse: 0) = $0.change { true } else { false } })
}

@Test func onlyImprovementsAreListedLargestFirst() {
    #expect(!found.isEmpty)
    #expect(found.allSatisfy { $0.effect(in: .today) > 0 && $0.effect(in: .future) > 0 })
    let effects = found.map { $0.effect(in: .today) }
    #expect(effects == effects.sorted(by: >))
}

@Test func aPlanAlreadyAtItsBestStartAgesHasNoStartAgeOpportunity() {
    var plan = timingPlan()
    for grid in grids { plan = plan.withStartAges(grid.best!.startAges, forSpouse: grid.spouse) }
    let none = opportunities(plan, rules: .rules2026, grids: grids)
    #expect(none.isEmpty)
}

@Test func applyingAnOpportunityGivesThePlanWithThatChangeOnly() {
    let plan = timingPlan()
    let first = try! #require(found.first)
    guard case .startAges(let ages, let spouse) = first.change else {
        Issue.record("expected a start-age change")
        return
    }
    #expect(first.plan == plan.withStartAges(ages, forSpouse: spouse))
    #expect(first.title == "Start \(plan.spouses[spouse].name)'s CPP at \(ages.cpp) and OAS at \(ages.oas)")
}

@Test func handingOverriddenPhasesBackToTheOptimizerIsAnOpportunityWhenItSavesTax() {
    let plan = overriddenPlan(goal: .leastLifetimeTax)
    let list = opportunities(plan, rules: .rules2026, grids: [])
    let opportunity = try! #require(list.first { $0.change == .optimizerWithdrawals })
    let base = project(plan, rules: .rules2026, goal: .leastLifetimeTax)
    let alt = project(plan.withoutWithdrawalOverrides, rules: .rules2026, goal: .leastLifetimeTax)
    #expect(opportunity.plan == plan.withoutWithdrawalOverrides)
    #expect(opportunity.measure == .lifetimeTax)
    expectDollars(opportunity.effect(in: .future), base.lifetimeTaxWithFinalReturn - alt.lifetimeTaxWithFinalReturn)
    expectDollars(opportunity.effect(in: .today),
                  base.valued(in: .today).lifetimeTaxWithFinalReturn - alt.valued(in: .today).lifetimeTaxWithFinalReturn)
    #expect(opportunity.title == "Clear your withdrawal overrides and use \u{201C}\(alt.strategy.name)\u{201D}")
}

@Test func forTheHighestSpendingGoalTheEffectIsTheExtraYearlySpending() {
    // Alex's pensions start at 70; for this short plan 65 supports more spending.
    var plan = timingPlan().withStartAges(StartAges(cpp: 70, oas: 70), forSpouse: 0)
    plan.optimizationGoal = .highestSpending
    var grid = grids[0]
    grid.best = grid.cell(StartAges(cpp: 65, oas: 65))
    let opportunity = try! #require(opportunities(plan, rules: .rules2026, grids: [grid]).first)
    let base = project(plan, rules: .rules2026, goal: .highestSpending)
    let alt = project(opportunity.plan, rules: .rules2026, goal: .highestSpending)
    #expect(opportunity.measure == .yearlySpending)
    let gained = alt.fundedPercent! - base.fundedPercent!
    #expect(gained > 0)
    // The first retirement year's target as planned, before the goal raises it: 55,000 in today's dollars.
    func firstTarget(_ p: Projection) -> Double { p.years.first { $0.target > 0 }!.target / p.spendingScale }
    expectDollars(opportunity.effect(in: .future), gained * firstTarget(base))
    expectDollars(opportunity.effect(in: .today), gained * firstTarget(base.valued(in: .today)))
}

@Test func withNoOverridesThereIsNoWithdrawalOpportunity() {
    var plan = overriddenPlan(goal: .leastLifetimeTax)
    plan.withdrawalOverrides = []
    #expect(opportunities(plan, rules: .rules2026, grids: []).isEmpty)
}
