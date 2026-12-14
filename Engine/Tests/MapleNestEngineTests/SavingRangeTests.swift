import Testing
import MapleNestEngine

// Recurring Contributions that cover a range: from a start to an end, typed or tied to a retirement.

private func plan(_ contributions: [RecurringContribution]) -> Plan {
    var plan = Plan(
        startYear: 2026,
        spouses: [Spouse(name: "Alex", birthDate: CalendarDate(1970, 1, 1), retirementDate: CalendarDate(2032, 7, 1)),
                  Spouse(name: "Pat", birthDate: CalendarDate(1976, 1, 1), retirementDate: CalendarDate(2036, 3, 1))],
        accounts: [Account(name: "Cash", owner: "Alex", type: .nonRegistered, balance: 0, expectedReturn: 0)],
        inflationRate: 0)
    plan.recurringContributions = contributions
    return plan
}

private func saving(_ amount: Double = 1_000, start: CalendarDate? = nil, end: CalendarDate? = nil) -> RecurringContribution {
    var c = RecurringContribution(name: "Savings", amount: amount, frequency: .monthly, spouse: "Alex")
    c.start = start
    c.end = end
    return c
}

private func saved(_ plan: Plan, _ year: Int) -> Double {
    project(plan, rules: .rules2026, goal: .largestEstate).years.first { $0.year == year }!.contributions
}

@Test func severalRangesSaveDifferentAmounts() {
    let p = plan([saving(1_000, end: CalendarDate(2028, 4, 1)),
                  saving(2_000, start: CalendarDate(2028, 4, 1))])
    #expect(saved(p, 2027) == 12_000)
    // January to March at 1,000, April to December at 2,000.
    #expect(saved(p, 2028) == 21_000)
    #expect(saved(p, 2029) == 24_000)
    // No end of its own: stops at Alex's Retirement Date.
    #expect(saved(p, 2032) == 12_000)
    #expect(saved(p, 2033) == 0)
}

@Test func aTypedEndReplacesTheRetirementStop() {
    let p = plan([saving(start: CalendarDate(2030, 1, 1), end: CalendarDate(2034, 1, 1))])
    #expect(saved(p, 2029) == 0)
    #expect(saved(p, 2033) == 12_000)
    #expect(saved(p, 2034) == 0)
}

@Test func anEndBeforeTheStartSavesNothing() {
    let p = plan([saving(start: CalendarDate(2030, 1, 1), end: CalendarDate(2028, 1, 1))])
    #expect(saved(p, 2029) == 0)
    #expect(saved(p, 2030) == 0)
}

@Test func linkedStartAndEndFollowRetirements() {
    var c = saving()
    c.startRetirement = RetirementLink(spouse: "Alex")
    c.endRetirement = RetirementLink(spouse: "Pat")
    var p = plan([c])
    #expect(p.recurringContributions[0].start == CalendarDate(2032, 7, 1))
    #expect(p.recurringContributions[0].end == CalendarDate(2036, 3, 1))
    #expect(saved(p, 2032) == 6_000)
    #expect(saved(p, 2036) == 2_000)

    p.spouses[0].retirementDate = CalendarDate(2033, 1, 1)
    #expect(p.recurringContributions[0].start == CalendarDate(2033, 1, 1))
    p.renameSpouse("Pat", to: "Sam")
    #expect(p.recurringContributions[0].endRetirement == RetirementLink(spouse: "Sam"))
    p.removeSpouse()
    #expect(p.recurringContributions[0].endRetirement == RetirementLink(spouse: "Alex"))
    #expect(p.recurringContributions[0].end == CalendarDate(2033, 1, 1))
}

@Test func splittingARangeKeepsWhatIsSaved() {
    var p = plan([saving()])
    p.splitContribution(at: 0)
    #expect(p.recurringContributions.count == 2)
    // Halfway between the first saving year (2027) and the last (2032).
    #expect(p.recurringContributions[0].end == CalendarDate(2030, 1, 1))
    #expect(p.recurringContributions[1].start == CalendarDate(2030, 1, 1))
    #expect(p.recurringContributions[1].end == nil)
    #expect(saved(p, 2029) == 12_000)
    #expect(saved(p, 2030) == 12_000)
    #expect(saved(p, 2032) == 6_000)
}

@Test func splittingHandsTheLinkedEndToTheLaterHalf() {
    var c = saving()
    c.endRetirement = RetirementLink(spouse: "Pat")
    var p = plan([c])
    p.splitContribution(at: 0)
    #expect(p.recurringContributions[0].endRetirement == nil)
    #expect(p.recurringContributions[1].endRetirement == RetirementLink(spouse: "Pat"))
}
