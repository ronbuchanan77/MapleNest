import Testing
import MapleNestEngine

// Headline numbers compared with a baseline: each headline number's change, marked favourable or not.

private func numbers(funded: Double? = 1, success: Double? = nil, estate: Double? = 800_000,
                     tax: Double? = 450_000, short: Int = 0) -> HeadlineNumbers {
    HeadlineNumbers(fundedPercent: funded, successRate: success, estate: estate, lifetimeTax: tax, yearsShort: short)
}

private func change(_ measure: HeadlineMeasure, _ changes: [HeadlineChange]) -> HeadlineChange {
    changes.first { $0.measure == measure }!
}

@Test func moreOfAGoodNumberIsFavourable() {
    let changes = numbers(funded: 1.12, estate: 950_000).compared(with: numbers())

    #expect(abs(change(.fundedPercent, changes).change! - 0.12) < 1e-9)
    #expect(change(.fundedPercent, changes).verdict == .favourable)
    #expect(change(.estate, changes).change == 150_000)
    #expect(change(.estate, changes).verdict == .favourable)
}

@Test func lessTaxAndFewerYearsShortAreFavourable() {
    let changes = numbers(tax: 400_000, short: 0).compared(with: numbers(tax: 450_000, short: 3))

    #expect(change(.lifetimeTax, changes).change == -50_000)
    #expect(change(.lifetimeTax, changes).verdict == .favourable)
    #expect(change(.yearsShort, changes).change == -3)
    #expect(change(.yearsShort, changes).verdict == .favourable)
}

@Test func worseNumbersAreUnfavourable() {
    let changes = numbers(funded: 0.9, estate: 700_000, tax: 470_000, short: 2).compared(with: numbers())

    #expect(changes.map(\.verdict) == [.unfavourable, .notCompared, .unfavourable, .unfavourable, .unfavourable])
}

@Test func tinyDifferencesCountAsTheSame() {
    let changes = numbers(funded: 1.0002, estate: 800_000.4, tax: 449_999.7).compared(with: numbers())

    #expect(change(.fundedPercent, changes).verdict == .same)
    #expect(change(.estate, changes).verdict == .same)
    #expect(change(.lifetimeTax, changes).verdict == .same)
    #expect(change(.yearsShort, changes).verdict == .same)
}

@Test func aNumberNotYetCalculatedIsNotCompared() {
    let changes = numbers(success: 0.91).compared(with: numbers(success: nil))

    #expect(change(.successRate, changes).value == 0.91)
    #expect(change(.successRate, changes).change == nil)
    #expect(change(.successRate, changes).verdict == .notCompared)
}

@Test func headlineNumbersComeFromTheProjection() {
    // Retired with nothing saved and no benefits: every year from 2027 is short, and no tax is paid.
    let alex = Spouse(name: "Alex", birthDate: CalendarDate(1960, 1, 1), retirementDate: CalendarDate(2020, 1, 1),
                     planEndAge: 70, oasResidenceYears: 0)
    let spouse = Spouse(name: "Spouse", birthDate: CalendarDate(1960, 1, 1), retirementDate: CalendarDate(2020, 1, 1),
                        planEndAge: 70, oasResidenceYears: 0)
    let plan = Plan(startYear: 2026, spouses: [alex, spouse], accounts: [], inflationRate: 0,
                    spendingPhases: [SpendingPhase(name: "Go-go", fromAge: 60, toAge: 70, yearlyTarget: 40_000)])
    let headline = HeadlineNumbers(project(plan, rules: .rules2026, goal: .largestEstate))

    #expect(headline.yearsShort == 4) // 2027 to 2030, ages 67 to 70
    #expect(headline.lifetimeTax == 0)
    #expect(headline.estate == 0)
    #expect(headline.fundedPercent == 0)
    #expect(headline.successRate == nil)
}
