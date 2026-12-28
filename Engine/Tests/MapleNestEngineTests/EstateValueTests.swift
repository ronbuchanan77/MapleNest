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

// MARK: - Couples

/// Alex, born 1960, and Sam, born 1962, both retired, with benefits, an RRSP each and a Home.
private func couple(alexEnds: Int = 87, samEnds: Int = 85) -> Plan {
    let retired = CalendarDate(2020, 1, 1)
    var plan = Plan(startYear: 2026,
                spouses: [Spouse(name: "Alex", birthDate: CalendarDate(1960, 1, 1), retirementDate: retired, planEndAge: alexEnds),
                          Spouse(name: "Sam", birthDate: CalendarDate(1962, 1, 1), retirementDate: retired, planEndAge: samEnds)],
                accounts: [Account(name: "Alex RRSP", owner: "Alex", type: .rrsp, balance: 600_000, expectedReturn: 0.05),
                           Account(name: "Sam RRSP", owner: "Sam", type: .rrsp, balance: 400_000, expectedReturn: 0.05)],
                inflationRate: 0.02,
                spendingPhases: [SpendingPhase(name: "Go-go", fromAge: 66, toAge: 95, yearlyTarget: 60_000)])
    plan.home = Home(value: 700_000, growthRate: 0.02)
    return plan
}

/// The tax `extra` adds to Spouse `j`'s return in `year`.
private func added(_ extra: Double, to j: Int, in year: ProjectionYear, of plan: Plan) -> Double {
    func tax(_ amount: Double) -> Double {
        incomeTax(on: TaxableIncome(amount: amount, oas: year.benefits[j].oas, age: year.ages[j]), in: year.year,
                  rules: .rules2026, inflationRate: 0.02).total
    }
    return tax(year.taxes[j].taxableIncome + extra) - tax(year.taxes[j].taxableIncome)
}

@Test func eachSpouseFilesTheirOwnFinalReturn() {
    let p = couple()
    let projection = project(p, rules: .rules2026, goal: .largestEstate)
    let estate = projection.estateValues(of: p, rules: .rules2026, in: .future)

    // A middle year, with benefits and withdrawals already taxed, and the last, which both Spouses reach.
    for i in [10, projection.years.count - 1] {
        let year = projection.years[i]
        #expect(year.taxes[0].taxableIncome > 0 && year.benefits[1].oas > 0)
        let tax = added(year.balances[0].amount, to: 0, in: year, of: p) + added(year.balances[1].amount, to: 1, in: year, of: p)
        #expect(tax > 0)
        #expect(abs(estate[i].amount - (year.accountsTotal + year.homeValue - tax)) < 0.01)
    }
    #expect(abs(estate.last!.amount - projection.afterTaxEstate) < 0.01)
}

@Test func aSpousePastTheirPlanEndAgeLeavesTheirAccountsToTheOther() {
    // Alex's plan ends in 2040, Sam's in 2047.
    let p = couple(alexEnds: 80)
    let projection = project(p, rules: .rules2026, goal: .largestEstate)
    let estate = projection.estateValues(of: p, rules: .rules2026, in: .future)

    let after = projection.years.firstIndex { $0.year == 2041 }!
    let year = projection.years[after]
    #expect(year.balances[0].amount + year.balances[1].amount > 0)
    let tax = added(year.balances[0].amount + year.balances[1].amount, to: 1, in: year, of: p)
    #expect(abs(estate[after].amount - (year.netWorth - tax)) < 0.01)
}

@Test func aLossInOneAccountComesOffAGainInAnother() {
    var gain = account(.nonRegistered, 200_000), loss = account(.nonRegistered, 100_000)
    gain.name = "Gain"
    gain.costBase = 100_000
    loss.name = "Loss"
    loss.costBase = 200_000
    let p = plan([gain, loss])
    let projection = project(p, rules: .rules2026, goal: .largestEstate)
    #expect(projection.estateValues(of: p, rules: .rules2026, in: .future)[0].amount == projection.years[0].netWorth)
}
