import Testing
@testable import MapleNestEngine

// The least-lifetime-tax goal on a realistic couple: most of the RRSP money is one Spouse's, the
// other has a little, both have TFSAs and some Non-registered money, and prices rise every year.
// Made-up people and figures.

/// Alex and Sam, both born in 1975, retire in 2033 at 58 and plan to 95. Alex holds most of the RRSPs.
private func couple() -> Plan {
    let alex = Spouse(name: "Alex", birthDate: CalendarDate(1975, 4, 2), retirementDate: CalendarDate(2033, 6, 1),
                      oasResidenceYears: 40)
    let sam = Spouse(name: "Sam", birthDate: CalendarDate(1975, 9, 20), retirementDate: CalendarDate(2031, 6, 1),
                     oasResidenceYears: 40)
    let accounts = [
        Account(name: "Alex RRSP", owner: "Alex", type: .rrsp, balance: 1_300_000, expectedReturn: 0.055),
        Account(name: "Sam RRSP", owner: "Sam", type: .rrsp, balance: 220_000, expectedReturn: 0.055),
        Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 40_000, expectedReturn: 0.055),
        Account(name: "Sam TFSA", owner: "Sam", type: .tfsa, balance: 40_000, expectedReturn: 0.055),
        Account(name: "Alex Cash", owner: "Alex", type: .nonRegistered, balance: 25_000, expectedReturn: 0.055,
                costBase: 25_000),
    ]
    return Plan(startYear: 2026, spouses: [alex, sam], accounts: accounts, inflationRate: 0.021,
                recurringContributions: [RecurringContribution(name: "Savings", amount: 30_000, frequency: .yearly, spouse: "Alex")],
                spendingPhases: [
                    SpendingPhase(name: "Go-go", fromAge: 58, toAge: 65, yearlyTarget: 118_000),
                    SpendingPhase(name: "Slow-go", fromAge: 66, toAge: 72, yearlyTarget: 108_000),
                    SpendingPhase(name: "Later", fromAge: 73, toAge: 80, yearlyTarget: 95_000),
                    SpendingPhase(name: "No-go", fromAge: 81, toAge: 95, yearlyTarget: 85_000),
                ])
}

/// Lifetime tax in today's dollars, as the app shows it.
private func todaysTax(_ projection: Projection) -> Double {
    projection.valued(in: .today).lifetimeTaxWithFinalReturn
}

@Test func theLeastLifetimeTaxGoalPicksTheLowestTaxInTodaysDollars() {
    let results = optimize(couple(), rules: .rules2026)
    let chosen = results.best(for: .leastLifetimeTax)
    #expect(chosen.totalShortfall < 1)
    let lowest = results.projections.filter { $0.totalShortfall < 1 }.map(todaysTax).min() ?? .infinity

    // Adding up future dollars weighs a dollar of tax at 90 more than a dollar at 60, so the goal
    // compares every year in today's dollars, the way the cards and the table show it.
    #expect(abs(todaysTax(chosen) - lowest) < 1, "picked \(chosen.strategy.name)")
}

@Test func lifetimeTaxIsComparedInTodaysDollars() {
    // Two made-up results at 2% inflation: $100,000 of tax in 2027 against $150,000 in 2056, which
    // is about $82,800 in today's dollars, so the second pays less although it pays more future dollars.
    func result(taxIn year: Int, _ amount: Double) -> Projection {
        let years = [2026, year].map { y in
            var tax = TaxBreakdown.zero
            if y == year { tax.federal = amount }
            return ProjectionYear(year: y, ages: [60], balances: [],
                                  taxes: [SpouseTax(spouseName: "Alex", taxableIncome: 0, tax: tax)])
        }
        return Projection(years: years, inflationRate: 0.02)
    }
    let early = result(taxIn: 2027, 100_000)
    let late = result(taxIn: 2056, 150_000)

    #expect(Optimizer.isBetter(late, than: early, for: .leastLifetimeTax))
    #expect(!Optimizer.isBetter(early, than: late, for: .leastLifetimeTax))
}

@Test func theLeastLifetimeTaxGoalBeatsEverySimpleStrategy() {
    let results = optimize(couple(), rules: .rules2026)
    let chosen = todaysTax(results.best(for: .leastLifetimeTax))
    for strategy in WithdrawalStrategy.family {
        let other = project(couple(), rules: .rules2026, strategy: strategy)
        guard other.totalShortfall < 1 else { continue }
        #expect(chosen <= todaysTax(other) + 1, "\(strategy.name) pays less tax")
    }
}

@Test func fromSixtyFiveRRSPWithdrawalsCanBeSplitWithTheOtherSpouse() {
    // Alex is 66 in 2027 with only an RRSP; Sam has no income. The RRSP is drawn as if moved to a
    // RRIF first, so it is eligible pension income and up to half can be taxed as Sam's.
    let alex = Spouse(name: "Alex", birthDate: CalendarDate(1961, 2, 1), retirementDate: CalendarDate(2020, 1, 1),
                      planEndAge: 68, oasResidenceYears: 0)
    let sam = Spouse(name: "Sam", birthDate: CalendarDate(1961, 5, 1), retirementDate: CalendarDate(2020, 1, 1),
                     planEndAge: 68, oasResidenceYears: 0)
    let plan = Plan(startYear: 2026, spouses: [alex, sam],
                    accounts: [Account(name: "RRSP", owner: "Alex", type: .rrsp, balance: 1_000_000, expectedReturn: 0)],
                    inflationRate: 0,
                    spendingPhases: [SpendingPhase(name: "Retirement", fromAge: 60, toAge: 110, yearlyTarget: 80_000)])
    let year = project(plan, rules: .rules2026, strategy: .registeredFirst).years.first { $0.year == 2027 }!

    #expect(year.taxes[1].pensionSplit > 30_000)
    #expect(year.taxes[1].taxableIncome == year.taxes[1].pensionSplit)
}

@Test func beforeSixtyFiveRRSPWithdrawalsStayTheOwnersIncome() {
    let alex = Spouse(name: "Alex", birthDate: CalendarDate(1966, 2, 1), retirementDate: CalendarDate(2020, 1, 1),
                      planEndAge: 63, oasResidenceYears: 0)
    let sam = Spouse(name: "Sam", birthDate: CalendarDate(1966, 5, 1), retirementDate: CalendarDate(2020, 1, 1),
                     planEndAge: 63, oasResidenceYears: 0)
    let plan = Plan(startYear: 2026, spouses: [alex, sam],
                    accounts: [Account(name: "RRSP", owner: "Alex", type: .rrsp, balance: 1_000_000, expectedReturn: 0)],
                    inflationRate: 0,
                    spendingPhases: [SpendingPhase(name: "Retirement", fromAge: 60, toAge: 110, yearlyTarget: 80_000)])
    let year = project(plan, rules: .rules2026, strategy: .registeredFirst).years.first { $0.year == 2027 }!

    #expect(year.taxes[1].pensionSplit == 0)
    #expect(year.taxes[1].taxableIncome == 0)
}
