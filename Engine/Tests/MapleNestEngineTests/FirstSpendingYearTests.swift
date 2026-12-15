import Testing
import MapleNestEngine

// Spending, withdrawals and tax start with the Reference Spouse's retirement year, the first year of spending. Before it
// the plan only saves: no withdrawals (not even a meltdown of a Spouse who retired earlier), no
// benefits and no tax. An inheritance is never taxed. Made-up people; zero inflation and returns.

/// Alex, the Reference Spouse, retires in May 2030. Sam retires two years earlier, in May 2028.
private func household(strategy: WithdrawalStrategy) -> Projection {
    var sam = Spouse(name: "Sam", birthDate: CalendarDate(1972, 3, 1), retirementDate: CalendarDate(2028, 5, 1),
                     planEndAge: 62, oasResidenceYears: 40)
    sam.workplacePension = WorkplacePension(yearlyAmount: 20_000, startAge: 55, indexed: false)
    let plan = Plan(
        startYear: 2026,
        spouses: [
            Spouse(name: "Alex", birthDate: CalendarDate(1972, 9, 1), retirementDate: CalendarDate(2030, 5, 13),
                   planEndAge: 62, oasResidenceYears: 40),
            sam,
        ],
        accounts: [
            Account(name: "Sam RRSP", owner: "Sam", type: .rrsp, balance: 400_000, expectedReturn: 0),
            Account(name: "Cash", owner: "Alex", type: .nonRegistered, balance: 0, expectedReturn: 0),
        ],
        inflationRate: 0,
        oneTimeEvents: [OneTimeEvent(name: "Inheritance", date: CalendarDate(2028, 1, 1), amount: 150_000,
                                     direction: .moneyIn)],
        spendingPhases: [SpendingPhase(name: "Go-go", fromAge: 57, toAge: 110, yearlyTarget: 60_000)]
    )
    return project(plan, rules: .rules2026, strategy: strategy)
}

@Test(arguments: [WithdrawalStrategy.meltdown(bracket: 1), .nonRegisteredFirst, .equalizeSpouses])
func nothingIsDrawnOrTaxedBeforeTheReferenceSpouseRetires(strategy: WithdrawalStrategy) {
    let projection = household(strategy: strategy)
    for year in projection.years where year.year < 2030 {
        #expect(year.withdrawals.isEmpty, "\(year.year) draws \(year.withdrawals)")
        #expect(year.taxes.allSatisfy { $0.taxableIncome == 0 && $0.tax == .zero }, "\(year.year) is taxed")
        #expect(year.benefits.allSatisfy { $0.total == 0 }, "\(year.year) has benefits")
        #expect(year.surplus == 0)
    }
    // The inheritance lands in 2028 untaxed.
    #expect(projection.years.first { $0.year == 2028 }!.oneTimeEvents == 150_000)
    // Benefits and taxable income start in Alex's retirement year.
    let first = projection.years.first { $0.year == 2030 }!
    #expect(first.target > 0)
    #expect(first.benefits.contains { $0.workplacePension > 0 })
    #expect(first.taxes.contains { $0.taxableIncome > 0 })
}
