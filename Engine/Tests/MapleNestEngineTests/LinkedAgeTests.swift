import Testing
import MapleNestEngine

// Alex, born 20 September 1973, retires on 1 May 2032: 58 on the day, 59 by the end of that year.
// Spending Phases count the age reached in each year, so a phase from "Alex retires" starts at 59.

private let alex = Spouse(name: "Alex", birthDate: CalendarDate(1973, 9, 20), retirementDate: CalendarDate(2032, 5, 1),
                         planEndAge: 95, oasResidenceYears: 0)
private let partner = Spouse(name: "Partner", birthDate: CalendarDate(1976, 3, 1), retirementDate: CalendarDate(2034, 1, 1),
                             planEndAge: 90, oasResidenceYears: 0)

private func alexsPlan() -> Plan {
    var goGo = SpendingPhase(name: "gogo", fromAge: 0, toAge: 66, yearlyTarget: 60_000)
    goGo.fromRetirement = RetirementLink(spouse: "Alex")
    let later = SpendingPhase(name: "later", fromAge: 67, toAge: 95, yearlyTarget: 48_000)
    let tfsa = Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 10_000_000, expectedReturn: 0)
    return Plan(startYear: 2026, spouses: [alex, partner], accounts: [tfsa], inflationRate: 0,
                spendingPhases: [goGo, later])
}

@Test func ageOnADateCountsOnlyBirthdaysAlreadyPassed() {
    #expect(alex.age(on: CalendarDate(2032, 5, 1)) == 58)
    #expect(alex.age(on: CalendarDate(2032, 9, 19)) == 58)
    #expect(alex.age(on: CalendarDate(2032, 9, 20)) == 59)
    #expect(alex.age(in: 2032) == 59)
}

@Test func aPhaseFromARetirementSaysWhichYearAndTheAgeOnTheDay() {
    let plan = alexsPlan()
    #expect(plan.spendingPhases[0].fromAge == 59)
    #expect(plan.linkedAgeCaption(of: alex, at: RetirementLink(spouse: "Alex")) == "in 2032 · 58 on May 1")
    // Someone whose birthday has passed by the Retirement Date is the same age on the day.
    #expect(plan.linkedAgeCaption(of: partner, at: RetirementLink(spouse: "Alex")) == "in 2032")
    // "Until" a retirement ends the year before it.
    #expect(plan.linkedAgeCaption(of: alex, at: RetirementLink(spouse: "Partner"), until: true) == "in 2033, the year before")
    #expect(plan.linkedAgeCaption(of: alex, at: nil) == nil)
}

@Test func spendingFromARetirementFundsEachYearOnceFromItsMonth() {
    let plan = alexsPlan()
    #expect(plan.spendingPhaseIssues.isEmpty)
    let projection = project(plan, rules: .rules2026, goal: .largestEstate)
    func year(_ y: Int) -> ProjectionYear { projection.years.first { $0.year == y }! }
    #expect(year(2031).target == 0)
    // May to December 2032, the first year of go-go.
    #expect(year(2032).spendingPhase == "gogo")
    #expect(abs(year(2032).target - 40_000) < 0.01)
    #expect(year(2039).spendingPhase == "gogo")
    #expect(year(2039).target == 60_000)
    #expect(year(2040).spendingPhase == "later")
    #expect(year(2040).target == 48_000)
}
