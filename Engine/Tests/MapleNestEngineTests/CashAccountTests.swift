import Foundation
import Testing
import MapleNestEngine

// Cash: an Account Type with no limit, no Cost Base and no tax. Alex is 70 in 2026 and retired, with no
// benefits; no inflation, and spending is 20,000 a year from 2027 to 2029.

private func plan(_ accounts: [Account]) -> Plan {
    func person(_ name: String) -> Spouse {
        Spouse(name: name, birthDate: CalendarDate(1956, 1, 10), retirementDate: CalendarDate(2020, 1, 1),
               planEndAge: 73, oasResidenceYears: 0)
    }
    return Plan(startYear: 2026, spouses: [person("Alex"), person("Sam")], accounts: accounts, inflationRate: 0,
                spendingPhases: [SpendingPhase(name: "Go-go", fromAge: 60, toAge: 110, yearlyTarget: 20_000)])
}

private func account(_ name: String, _ type: AccountType, _ balance: Double, growth: Double = 0) -> Account {
    Account(name: name, owner: "Alex", type: type, balance: balance, expectedReturn: growth)
}

private func run(_ plan: Plan) -> Projection { project(plan, rules: .rules2026, strategy: .nonRegisteredFirst) }

@Test func cashIsNeverTaxedEvenOnGrowthOrWithAStrayCostBase() {
    var cash = account("Savings", .cash, 1_000_000, growth: 0.10)
    // Left behind by a type change: ignored.
    cash.costBase = 0
    let projection = run(plan([cash]))

    #expect(projection.years.allSatisfy { $0.taxes.allSatisfy { $0.taxableIncome == 0 && $0.tax.total == 0 } })
    #expect(projection.years.allSatisfy { $0.balances[0].costBase == nil && $0.shortfall == 0 })
    // (1,000,000 × 1.1 − 20,000), nothing lost to tax.
    #expect(abs(projection.years[1].balances[0].amount - 1_080_000) < 0.01)
    #expect(projection.estateTax == 0)
}

@Test func cashIsDrawnBeforeNonRegisteredMoneyWhateverTheAccountOrder() {
    let projection = run(plan([account("Funds", .nonRegistered, 100_000), account("Savings", .cash, 15_000)]))
    let drawn = projection.years[1].withdrawals
    #expect(drawn.map(\.accountName) == ["Savings", "Funds"])
    #expect(drawn.map(\.amount) == [15_000, 5_000])
}

@Test func cashTakesNewMoneyOnlyWhenThereIsNoNonRegisteredAccount() {
    func placed(_ accounts: [Account]) -> ProjectionYear {
        var p = plan(accounts)
        p.oneTimeEvents = [OneTimeEvent(name: "Gift", date: CalendarDate(2026, 6, 1), amount: 50_000, direction: .moneyIn)]
        return run(p).years[0]
    }
    let alone = placed([account("Savings", .cash, 0)])
    #expect(alone.balances[0].amount == 50_000)
    #expect(alone.unplaced == 0)

    let both = placed([account("Savings", .cash, 0), account("Funds", .nonRegistered, 0)])
    #expect(both.balances.map(\.amount) == [0, 50_000])
}

@Test func cashDoesNotSwingInTheStressTest() {
    var p = plan([account("Savings", .cash, 200_000, growth: 0.02)])
    p.volatility = 0.2
    let test = stressTest(p, rules: .rules2026, runs: 10, seed: 7)
    #expect(test.years.allSatisfy { $0.p10 == $0.p90 })
}

@Test func anOverrideCanSetACashShare() throws {
    var p = plan([account("Savings", .cash, 100_000), account("TFSA", .tfsa, 100_000)])
    #expect(p.withdrawalSources == [.cash, .nonRegistered, .registered, .tfsa])
    p.setWithdrawalOverride(WithdrawalOverride(phase: "Go-go", shares: [.cash: 0.25, .tfsa: 0.75]))
    let drawn = run(p).years[1].withdrawals
    #expect(drawn.map(\.amount) == [5_000, 15_000])
    #expect(try JSONDecoder().decode(Plan.self, from: JSONEncoder().encode(p)) == p)
    #expect(plan([account("TFSA", .tfsa, 1)]).withdrawalSources == [.nonRegistered, .registered, .tfsa])
}

@Test func becomingCashDropsTheDefaultReturnAndLeavingItTakesItBack() {
    var p = plan([])
    p.defaultReturn = 0.05
    _ = p.addAccount(owner: "Alex", type: .rrsp)
    p.setType(.cash, ofAccountAt: 0)
    #expect(p.accounts[0].type == .cash)
    #expect(p.accounts[0].expectedReturn == 0 && !p.accounts[0].usesDefaultReturn)

    p.setType(.tfsa, ofAccountAt: 0)
    #expect(p.accounts[0].expectedReturn == 0.05 && p.accounts[0].usesDefaultReturn)

    // A return Alex typed stays.
    p.accounts[0].usesDefaultReturn = false
    p.accounts[0].expectedReturn = 0.03
    p.setType(.cash, ofAccountAt: 0)
    #expect(p.accounts[0].expectedReturn == 0.03)
}
