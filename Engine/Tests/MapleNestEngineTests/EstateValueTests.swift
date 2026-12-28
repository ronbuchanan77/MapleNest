import Foundation
import Testing
@testable import MapleNestEngine

// The Estate Value of each year: net worth less the final return's tax if both Spouses died that year.

/// Alex, born 1960, retired since 2020 with no benefits and no spending; 2% inflation.
private func plan(_ accounts: [Account]) -> Plan {
    let alex = Spouse(name: "Alex", birthDate: CalendarDate(1960, 1, 1), retirementDate: CalendarDate(2020, 1, 1),
                      planEndAge: 85, oasResidenceYears: 0)
    return Plan(startYear: 2026, spouses: [alex], accounts: accounts, inflationRate: 0.02,
                spendingPhases: [SpendingPhase(name: "Go-go", fromAge: 67, toAge: 85, yearlyTarget: 20_000)])
}

private func account(_ type: AccountType, _ balance: Double) -> Account {
    Account(name: type.rawValue, owner: "Alex", type: type, balance: balance, expectedReturn: 0.04)
}

private let mixed = plan([account(.rrsp, 500_000), account(.tfsa, 100_000), account(.nonRegistered, 80_000)])

@Test func theLastEstateValueIsTheAfterTaxEstate() {
    let projection = project(mixed, rules: .rules2026, goal: .largestEstate)

    let future = projection.estateValues(of: mixed, rules: .rules2026, in: .future)
    #expect(future.map(\.year) == projection.years.map(\.year))
    #expect(abs(future.last!.amount - projection.afterTaxEstate) < 0.01)

    let today = projection.estateValues(of: mixed, rules: .rules2026, in: .today)
    #expect(abs(today.last!.amount - projection.valued(in: .today).afterTaxEstate) < 0.01)
}

@Test func registeredMoneyIsTaxedAsIncomeInTheYearOfDeath() {
    let projection = project(mixed, rules: .rules2026, goal: .largestEstate)
    let first = projection.estateValues(of: mixed, rules: .rules2026, in: .future)[0]

    // The Snapshot year has no other income, and the Non-registered Account no gain yet.
    let tax = incomeTax(on: TaxableIncome(amount: 500_000, age: 66), in: 2026, rules: .rules2026, inflationRate: 0.02).total
    #expect(tax > 150_000)
    #expect(abs(first.amount - (680_000 - tax)) < 0.01)
}

@Test func aTFSAPassesOnInFullEveryYear() {
    let p = plan([account(.tfsa, 600_000)])
    let projection = project(p, rules: .rules2026, goal: .largestEstate)
    #expect(projection.estateValues(of: p, rules: .rules2026, in: .future).map(\.amount) == projection.years.map(\.netWorth))
}
