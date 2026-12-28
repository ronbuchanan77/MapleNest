import Foundation
import Testing
import MapleNestEngine

// Withdrawal Overrides: shares by kind of Account that replace the optimizer's draw for one Spending
// Phase. Alex is 70 in 2026 and retired, with no benefits; his wife has no money. The Non-registered
// Account's Cost Base equals its balance and returns are zero, so no withdrawal is taxed.
// 2027 (Alex 71) is in "Go-go"; 2028 on (72+) is in "Slow-go".

private func plan(tfsa: Double = 100_000) -> Plan {
    let alex = Spouse(name: "Alex", birthDate: CalendarDate(1956, 1, 10), retirementDate: CalendarDate(2020, 1, 1),
                     planEndAge: 73, oasResidenceYears: 0)
    let spouse = Spouse(name: "Spouse", birthDate: CalendarDate(1956, 3, 1), retirementDate: CalendarDate(2020, 1, 1),
                        planEndAge: 73, oasResidenceYears: 0)
    var cash = Account(name: "Cash", owner: "Alex", type: .nonRegistered, balance: 100_000, expectedReturn: 0)
    cash.costBase = 100_000
    return Plan(startYear: 2026, spouses: [alex, spouse],
                accounts: [cash, Account(name: "TFSA", owner: "Alex", type: .tfsa, balance: tfsa, expectedReturn: 0)],
                inflationRate: 0,
                spendingPhases: [SpendingPhase(name: "Go-go", fromAge: 60, toAge: 71, yearlyTarget: 20_000),
                                 SpendingPhase(name: "Slow-go", fromAge: 72, toAge: 110, yearlyTarget: 20_000)])
}

private func withdrawn(_ projection: Projection, _ year: Int, from name: String) -> Double {
    projection.years.first { $0.year == year }!.withdrawals.first { $0.accountName == name }?.amount ?? 0
}

private func expectCents(_ actual: Double, _ expected: Double, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(abs(actual - expected) < 0.01, "\(actual) is not \(expected)", sourceLocation: sourceLocation)
}

@Test func anOverrideReplacesTheStrategyForItsPhaseOnly() {
    var p = plan()
    p.setWithdrawalOverride(WithdrawalOverride(phase: "Go-go", shares: [.nonRegistered: 0.25, .tfsa: 0.75]))
    let projection = project(p, rules: .rules2026, strategy: .nonRegisteredFirst)

    // Go-go: a quarter from Non-registered money, three quarters from the TFSA.
    expectCents(withdrawn(projection, 2027, from: "Cash"), 5_000)
    expectCents(withdrawn(projection, 2027, from: "TFSA"), 15_000)
    // Slow-go has no override: the strategy draws Non-registered money first.
    expectCents(withdrawn(projection, 2028, from: "Cash"), 20_000)
    #expect(withdrawn(projection, 2028, from: "TFSA") == 0)
    #expect(projection.years.allSatisfy { $0.shortfall == 0 })
}

@Test func whenAnOverriddenSourceRunsDryTheStrategyFundsTheRest() {
    var p = plan(tfsa: 8_000)
    p.setWithdrawalOverride(WithdrawalOverride(phase: "Go-go", shares: [.tfsa: 1]))
    let projection = project(p, rules: .rules2026, strategy: .nonRegisteredFirst)

    expectCents(withdrawn(projection, 2027, from: "TFSA"), 8_000)
    expectCents(withdrawn(projection, 2027, from: "Cash"), 12_000)
    #expect(projection.years.first { $0.year == 2027 }!.shortfall == 0)
}

@Test func theSplitIsShownPerPhase() {
    var p = plan()
    p.setWithdrawalOverride(WithdrawalOverride(phase: "Go-go", shares: [.nonRegistered: 0.25, .tfsa: 0.75]))
    let projection = project(p, rules: .rules2026, strategy: .nonRegisteredFirst)

    let goGo = projection.withdrawalSplit(forPhase: "Go-go")
    #expect(abs(goGo[.nonRegistered]! - 0.25) < 1e-9)
    #expect(abs(goGo[.tfsa]! - 0.75) < 1e-9)
    #expect(goGo[.registered] == nil)
    #expect(projection.withdrawalSplit(forPhase: "Slow-go") == [.nonRegistered: 1])
    #expect(projection.withdrawalSplit(forPhase: "No-go").isEmpty)
}

@Test func clearingAnOverrideReturnsToTheOptimizer() {
    let base = plan()
    var p = base
    p.setWithdrawalOverride(WithdrawalOverride(phase: "Go-go", shares: [.tfsa: 1]))
    #expect(p.withdrawalOverride(forPhase: "Go-go")?.shares == [.tfsa: 1])
    #expect(project(p, rules: .rules2026, goal: .largestEstate) != project(base, rules: .rules2026, goal: .largestEstate))
    #expect(p.withoutWithdrawalOverrides == base)

    p.clearWithdrawalOverride(forPhase: "Go-go")
    #expect(p.withdrawalOverride(forPhase: "Go-go") == nil)
    #expect(p == base)
}

@Test func settingAnOverrideAgainReplacesTheOldOne() {
    var p = plan()
    p.setWithdrawalOverride(WithdrawalOverride(phase: "Go-go", shares: [.tfsa: 1]))
    p.setWithdrawalOverride(WithdrawalOverride(phase: "Go-go", shares: [.nonRegistered: 1]))
    #expect(p.withdrawalOverrides == [WithdrawalOverride(phase: "Go-go", shares: [.nonRegistered: 1])])
}

@Test func sharesAreReadAsProportions() {
    // Shares of 1 and 3 are a quarter and three quarters.
    let override = WithdrawalOverride(phase: "Go-go", shares: [.nonRegistered: 1, .tfsa: 3])
    #expect(override.share(of: .nonRegistered) == 0.25)
    #expect(override.share(of: .tfsa) == 0.75)
    #expect(override.share(of: .registered) == 0)
}

@Test func overridesSurviveThePlanFileAndOlderFilesHaveNone() throws {
    var p = plan()
    p.setWithdrawalOverride(WithdrawalOverride(phase: "Go-go", shares: [.registered: 0.5, .tfsa: 0.5]))
    let decoded = try JSONDecoder().decode(Plan.self, from: JSONEncoder().encode(p))
    #expect(decoded == p)

    let older = try JSONDecoder().decode(Plan.self, from: JSONEncoder().encode(plan()))
    #expect(older.withdrawalOverrides.isEmpty)
}

@Test func overriddenPhasesAreThoseInThePlanWithAnOverride() {
    var p = plan()
    #expect(p.overriddenPhases.isEmpty)
    p.setWithdrawalOverride(WithdrawalOverride(phase: "Slow-go", shares: [.tfsa: 1]))
    p.setWithdrawalOverride(WithdrawalOverride(phase: "Go-go", shares: [.tfsa: 1]))
    // Left behind by a phase that was renamed: it changes nothing.
    p.setWithdrawalOverride(WithdrawalOverride(phase: "Old name", shares: [.tfsa: 1]))
    #expect(p.overriddenPhases == ["Go-go", "Slow-go"])
}

@Test func overridesOnEveryPhaseLeaveTheGoalsNothingToChoose() {
    // Taxable RRSP money beside Non-registered money, so the strategies differ until they are overridden.
    var p = plan()
    p.accounts.append(Account(name: "RRSP", owner: "Alex", type: .rrsp, balance: 200_000, expectedReturn: 0))
    #expect(!optimize(p, rules: .rules2026).everyStrategyTies)

    p.setWithdrawalOverride(WithdrawalOverride(phase: "Go-go", shares: [.registered: 1]))
    p.setWithdrawalOverride(WithdrawalOverride(phase: "Slow-go", shares: [.registered: 1]))
    let overridden = optimize(p, rules: .rules2026)
    #expect(overridden.everyStrategyTies)
    #expect(overridden.sameResultsNote(for: p) == nil)
}
