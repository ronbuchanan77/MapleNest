import Testing
import MapleNestEngine

// Dated inputs tied to a Spouse's Retirement Date follow it when it changes.

private func linked() -> Plan {
    var plan = Plan(
        startYear: 2026,
        spouses: [Spouse(name: "Alex", birthDate: CalendarDate(1970, 1, 1), retirementDate: CalendarDate(2032, 7, 1)),
                  Spouse(name: "Pat", birthDate: CalendarDate(1976, 1, 1), retirementDate: CalendarDate(2036, 3, 1))],
        accounts: [], inflationRate: 0)
    var phase = SpendingPhase(name: "Early", fromAge: 0, toAge: 0, yearlyTarget: 1)
    phase.fromRetirement = RetirementLink(spouse: "Alex")
    phase.toRetirement = RetirementLink(spouse: "Pat")
    plan.spendingPhases = [phase]
    var goal = SpendingGoal(name: "Car", amount: 1, fromAge: 0)
    goal.fromRetirement = RetirementLink(spouse: "Pat")
    plan.spendingGoals = [goal]
    var event = OneTimeEvent(name: "Payout", date: CalendarDate(2000, 1, 1), amount: 1, direction: .moneyIn)
    event.dateRetirement = RetirementLink(spouse: "Alex")
    plan.oneTimeEvents = [event]
    var home = Home(value: 1, growthRate: 0, downsizing: Downsizing(age: 0, amountReleased: 1))
    home.downsizing?.ageRetirement = RetirementLink(spouse: "Alex")
    plan.home = home
    var pat = plan.spouses[1]
    pat.workplacePension = WorkplacePension(yearlyAmount: 1, startAge: 0)
    pat.workplacePension?.startRetirement = RetirementLink(spouse: "Pat")
    pat.cppRetirement = RetirementLink(spouse: "Pat")
    pat.oasRetirement = RetirementLink(spouse: "Pat")
    plan.spouses[1] = pat
    return plan
}

@Test func linkedInputsTakeTheRetirementDate() {
    let plan = linked()
    // Alex is 62 in 2032; "until Pat retires" (2036, Alex 66) ends the year before.
    #expect(plan.spendingPhases[0].fromAge == 62)
    #expect(plan.spendingPhases[0].toAge == 65)
    #expect(plan.spendingGoals[0].fromAge == 66)
    #expect(plan.spendingGoals[0].toAge == 66)
    #expect(plan.oneTimeEvents[0].date == CalendarDate(2032, 7, 1))
    #expect(plan.home?.downsizing?.age == 62)
    #expect(plan.spouses[1].workplacePension?.startAge == 60)
    #expect(plan.spouses[1].cppStartAge == 60)
    // OAS cannot start before 65.
    #expect(plan.spouses[1].oasStartAge == 65)
}

@Test func linkedInputsFollowWhenTheRetirementDateChanges() {
    var plan = linked()
    plan.spouses[0].retirementDate = CalendarDate(2034, 2, 1)
    plan.spouses[1].retirementDate = CalendarDate(2042, 2, 1)
    #expect(plan.spendingPhases[0].fromAge == 64)
    #expect(plan.spendingPhases[0].toAge == 71)
    #expect(plan.spendingGoals[0].fromAge == 72)
    #expect(plan.oneTimeEvents[0].date == CalendarDate(2034, 2, 1))
    #expect(plan.home?.downsizing?.age == 64)
    #expect(plan.spouses[1].workplacePension?.startAge == 66)
    #expect(plan.spouses[1].cppStartAge == 66)
    #expect(plan.spouses[1].oasStartAge == 66)
}

@Test func aPhaseUntilARetirementThatComesBeforeItStartsCoversNothing() {
    var plan = linked()
    plan.spouses[1].retirementDate = CalendarDate(2030, 1, 1)
    #expect(!plan.spendingPhases[0].covers(age: 58))
}

@Test func pickingStartAgesFromTheTimingGridDropsTheLink() {
    let plan = linked().withStartAges(StartAges(cpp: 68, oas: 69), forSpouse: 1)
    #expect(plan.startAges(ofSpouse: 1) == StartAges(cpp: 68, oas: 69))
}
