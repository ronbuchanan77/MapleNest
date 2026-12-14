import Testing
import MapleNestEngine

/// One TFSA (no forced withdrawals), no contributions, benefits or withdrawals, growing at its Expected Return.
/// Alex is 56 in 2026 with a Plan End Age of 95 and Spouse reaches 93 the same year, so the
/// Projection has 44 years (2026 to 2069).
private func oneAccountPlan() -> Plan {
    var alex = Spouse(name: "Alex", birthYear: 1970, planEndAge: 95)
    var spouse = Spouse(name: "Spouse", birthYear: 1976, planEndAge: 93)
    // No OAS, so there is no income to save back into the Account.
    alex.oasResidenceYears = 0
    spouse.oasResidenceYears = 0
    return Plan(
        startYear: 2026,
        spouses: [alex, spouse],
        accounts: [
            Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 100_000, expectedReturn: 0.05)
        ],
        inflationRate: 0.021
    )
}

@Test func oneAccountGrowsAtItsExpectedReturnToPlanEndAge() {
    let projection = project(oneAccountPlan(), rules: .rules2026, goal: .largestEstate)

    #expect(projection.years.count == 44)
    #expect(projection.years.first?.year == 2026)
    #expect(projection.years.first?.ages == [56, 50])
    #expect(projection.years.last?.year == 2069)
    #expect(projection.years.last?.ages == [99, 93])

    // Hand calculation: 100,000 × 1.05^n
    #expect(abs(projection.years[0].netWorth - 100_000.00) < 0.01)
    #expect(abs(projection.years[1].netWorth - 105_000.00) < 0.01)
    #expect(abs(projection.years[2].netWorth - 110_250.00) < 0.01)
    #expect(abs(projection.years[6].netWorth - 134_009.56) < 0.01)
    // 1.05^43 = 8.1496669..., so 814,966.69 at age 95
    #expect(abs(projection.years[43].netWorth - 814_966.69) < 0.01)
    #expect(abs(projection.years[43].balances[0].amount - 814_966.69) < 0.01)
    #expect(projection.years[43].balances[0].accountName == "Alex TFSA")
}

@Test func todaysDollarsDeflateEachYearByTheInflationRate() {
    let projection = project(oneAccountPlan(), rules: .rules2026, goal: .largestEstate)
    let today = projection.valued(in: .today)

    // The Snapshot year is already in today's dollars.
    #expect(abs(today.years[0].netWorth - 100_000.00) < 0.01)
    // Hand calculation: 105,000 / 1.021
    #expect(abs(today.years[1].netWorth - 102_840.35) < 0.01)
    // Hand calculation: 814,966.69 / 1.021^43
    #expect(abs(today.years[43].netWorth - 333_451.71) < 0.01)
    #expect(abs(today.years[43].balances[0].amount - 333_451.71) < 0.01)

    // Future dollars leave the nominal Projection unchanged.
    #expect(projection.valued(in: .future) == projection)
}

/// Each year carries each Spouse's taxable income and tax. With no benefits or Spending Phases
/// (RetirementIncomeTests covers those), no Spouse has taxable income and every tax is zero.
@Test func everyYearHasTaxPerSpouse() {
    let projection = project(oneAccountPlan(), rules: .rules2026, goal: .largestEstate)

    for year in projection.years {
        #expect(year.taxes.count == 2)
        #expect(year.taxes.map(\.spouseName) == ["Alex", "Spouse"])
        #expect(year.taxes.allSatisfy { $0.taxableIncome == 0 && $0.tax == .zero })
    }
}
