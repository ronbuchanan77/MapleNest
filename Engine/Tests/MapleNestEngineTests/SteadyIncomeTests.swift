import Testing
@testable import MapleNestEngine

// The steady-income strategy: registered money up to one taxable income a year, then TFSAs before any
// more of it. Made-up people and figures.

/// Alex and Sam, retired, both `age` in 2026, with inflation and returns at zero.
private func couple(age: Int, spending: Double, accounts: [Account], endAge: Int) -> Plan {
    let spouses = ["Alex", "Sam"].map {
        Spouse(name: $0, birthDate: CalendarDate(2026 - age, 1, 10), retirementDate: CalendarDate(2020, 1, 1),
               planEndAge: endAge, oasResidenceYears: 0)
    }
    return Plan(startYear: 2026, spouses: spouses, accounts: accounts, inflationRate: 0,
                spendingPhases: [SpendingPhase(name: "Retirement", fromAge: 50, toAge: 110, yearlyTarget: spending)])
}

private func account(_ name: String, _ type: AccountType, _ balance: Double, owner: String = "Alex",
                     return rate: Double = 0) -> Account {
    Account(name: name, owner: owner, type: type, balance: balance, expectedReturn: rate)
}

private func drawn(_ year: ProjectionYear, _ name: String) -> Double {
    year.withdrawals.first { $0.accountName == name }?.amount ?? 0
}

@Test func theTFSAPaysForWhatTheSteadyIncomeDoesNot() {
    let p = couple(age: 60, spending: 70_000, accounts: [
        account("RRSP", .rrsp, 500_000), account("TFSA", .tfsa, 100_000), account("Cash", .nonRegistered, 0),
    ], endAge: 63)
    let year = project(p, rules: .rules2026, strategy: .steadyIncome(50_000)).years.first { $0.year == 2027 }!
    #expect(abs(year.taxes[0].taxableIncome - 50_000) < 0.01)
    #expect(drawn(year, "RRSP") == 50_000)
    #expect(abs(drawn(year, "TFSA") - (70_000 - (50_000 - year.taxes[0].tax.total))) < 0.01)
    #expect(year.isFunded)

    // With no TFSA money the RRSP still pays, so spending is met before income is held down.
    var without = p
    without.accounts[1].balance = 0
    let higher = project(without, rules: .rules2026, strategy: .steadyIncome(50_000)).years.first { $0.year == 2027 }!
    #expect(higher.isFunded)
    #expect(higher.taxes[0].taxableIncome > 70_000)
}

@Test func theSteadyIncomeKeepsPaceWithInflation() {
    var p = couple(age: 60, spending: 30_000, accounts: [account("RRSP", .rrsp, 900_000), account("Cash", .nonRegistered, 0)],
                   endAge: 64)
    p.inflationRate = 0.02
    let year = project(p, rules: .rules2026, strategy: .steadyIncome(50_000)).years.first { $0.year == 2029 }!
    #expect(abs(year.taxes[0].taxableIncome - 50_000 * 1.02 * 1.02 * 1.02) < 0.01)
}

@Test func fromSixtyFiveTheSteadyIncomeIsTheHouseholdsToSplit() {
    // Only Alex has an RRSP. Drawing $80,000 of it and splitting it puts both Spouses at $40,000.
    let p = couple(age: 66, spending: 40_000, accounts: [account("RRSP", .rrsp, 900_000), account("Cash", .nonRegistered, 0)],
                   endAge: 69)
    let year = project(p, rules: .rules2026, strategy: .steadyIncome(40_000)).years.first { $0.year == 2027 }!
    #expect(abs(drawn(year, "RRSP") - 80_000) < 0.01)
    #expect(abs(year.taxes.reduce(0) { $0 + $1.taxableIncome } - 80_000) < 0.01)
}

@Test func withNowhereToSaveItTheSteadyIncomeDrawsOnlyWhatIsSpent() {
    let p = couple(age: 60, spending: 20_000, accounts: [account("RRSP", .rrsp, 500_000), account("TFSA", .tfsa, 50_000)],
                   endAge: 63)
    let projection = project(p, rules: .rules2026, strategy: .steadyIncome(90_000))
    #expect(projection.years.allSatisfy { $0.surplus < 0.01 && $0.unplaced == 0 })
    #expect(projection.moneyLasts)
}

/// A couple whose savings outside registered plans run out before CPP and OAS start at 65.
private func bridgingCouple() -> Plan {
    let spouses = [("Alex", 20_000.0), ("Sam", 10_000.0)].map { name, cpp in
        Spouse(name: name, birthDate: CalendarDate(1975, 4, 2), retirementDate: CalendarDate(2033, 1, 1),
               cppEstimate: cpp, oasResidenceYears: 40)
    }
    return Plan(startYear: 2026, spouses: spouses, accounts: [
        account("Alex RRSP", .rrsp, 1_100_000, return: 0.055),
        account("Sam RRSP", .rrsp, 230_000, owner: "Sam", return: 0.055),
        account("Alex TFSA", .tfsa, 140_000, return: 0.055),
        account("Sam TFSA", .tfsa, 140_000, owner: "Sam", return: 0.055),
        account("Savings", .nonRegistered, 60_000, return: 0.055),
    ], inflationRate: 0.021, spendingPhases: [
        SpendingPhase(name: "Go-go", fromAge: 58, toAge: 72, yearlyTarget: 105_000),
        SpendingPhase(name: "Later", fromAge: 73, toAge: 95, yearlyTarget: 85_000),
    ])
}

@Test func theLargestEstateGoalAvoidsATaxSpikeByUsingTheTFSAEarlier() {
    func highestTax(_ projection: Projection) -> Double {
        projection.valued(in: .today).years.map { $0.taxes.reduce(0) { $0 + $1.tax.total } }.max()!
    }
    let results = optimize(bridgingCouple(), rules: .rules2026)
    let chosen = results.best(for: .largestEstate)
    let bestFixed = results.projections.filter { $0.totalShortfall < 1 }.max { $0.afterTaxEstate < $1.afterTaxEstate }!

    guard case .steadyIncome = chosen.strategy else { Issue.record("picked \(chosen.strategy.name)"); return }
    #expect(chosen.moneyLasts)
    #expect(chosen.afterTaxEstate > bestFixed.afterTaxEstate + 10_000)
    #expect(highestTax(chosen) < highestTax(bestFixed) - 2_000)
}

@Test func everyGoalGetsTheBestOfItsOwnSearch() {
    let p = bridgingCouple()
    let results = optimize(p, rules: .rules2026)
    let every = stride(from: 10_000.0, through: 100_000, by: 1_000).map { level in
        (level, project(p, rules: .rules2026, strategy: .steadyIncome(level)).valued(in: .today))
    }
    for goal in OptimizationGoal.allCases {
        let best = results.best(for: goal)
        // `project` runs only one goal's search, and lands on the same answer.
        #expect(project(p, rules: .rules2026, goal: goal) == results.result(for: goal))
        // The search skips most levels, and none of them does better.
        for (level, other) in every where other.totalShortfall < 1 {
            let mine = best.valued(in: .today)
            switch goal {
            case .largestEstate: #expect(mine.afterTaxEstate > other.afterTaxEstate - 1, "\(level)")
            case .leastLifetimeTax: #expect(mine.lifetimeTaxWithFinalReturn < other.lifetimeTaxWithFinalReturn + 1, "\(level)")
            case .highestSpending: #expect(mine.fundedPercent! > other.fundedPercent! - 0.001, "\(level)")
            }
        }
    }
}
