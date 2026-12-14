import Testing
import MapleNestEngine

private func couple() -> Plan {
    var plan = Plan(
        startYear: 2026,
        spouses: [
            Spouse(name: "Alex", birthDate: CalendarDate(1970, 1, 1), retirementDate: CalendarDate(2028, 1, 1)),
            Spouse(name: "Sam", birthDate: CalendarDate(1972, 1, 1), retirementDate: CalendarDate(2030, 1, 1)),
        ],
        accounts: [
            Account(name: "A", owner: "Alex", type: .rrsp, balance: 400_000, expectedReturn: 0.04),
            Account(name: "B", owner: "Sam", type: .spousalRRSP, balance: 100_000, expectedReturn: 0.04),
        ],
        inflationRate: 0.02,
        recurringContributions: [RecurringContribution(name: "S", amount: 500, frequency: .monthly, spouse: "Sam")],
        spendingPhases: [SpendingPhase(name: "All", fromAge: 55, toAge: 95, yearlyTarget: 40_000)]
    )
    plan.contributionRoom = [ContributionRoom(spouse: "Sam", tfsaRoom: 7_000)]
    return plan
}

@Test func renamingASpouseFollowsThroughThePlan() {
    var plan = couple()
    let ok1 = plan.renameSpouse("Sam", to: " Jo ")
    #expect(ok1)
    #expect(plan.spouses.map(\.name) == ["Alex", "Jo"])
    #expect(plan.accounts.map(\.owner) == ["Alex", "Jo"])
    #expect(plan.recurringContributions[0].spouse == "Jo")
    #expect(plan.room(for: "Jo").tfsaRoom == 7_000)
}

@Test func aNameMustBeGivenAndDifferFromTheOtherSpouses() {
    var plan = couple()
    let ok2 = plan.renameSpouse("Sam", to: "  ")
    #expect(!ok2)
    let ok3 = plan.renameSpouse("Sam", to: "alex")
    #expect(!ok3)
    let ok4 = plan.renameSpouse("Nobody", to: "Jo")
    #expect(!ok4)
    #expect(plan == couple())
    let ok5 = plan.renameSpouse("Sam", to: "SAM")
    #expect(ok5)
    }

@Test func removingTheSpouseGivesTheirThingsToTheReferenceSpouse() {
    var plan = couple()
    plan.removeSpouse()
    #expect(plan.spouses.map(\.name) == ["Alex"])
    #expect(plan.accounts.map(\.owner) == ["Alex", "Alex"])
    #expect(plan.accounts.map(\.type) == [.rrsp, .rrsp])
    #expect(plan.recurringContributions[0].spouse == "Alex")
    #expect(plan.contributionRoom.isEmpty)
}

@Test func aSpouseCanBeAddedOnlyToASingle() {
    var plan = couple()
    let ok6 = plan.addSpouse(named: "Jo")
    #expect(!ok6)
    plan.removeSpouse()
    let ok7 = plan.addSpouse(named: "ALEX")
    #expect(!ok7)
    let ok8 = plan.addSpouse(named: "Jo")
    #expect(ok8)
    #expect(plan.spouses.map(\.name) == ["Alex", "Jo"])
}

@Test func aSinglePersonsPlanProjectsAndIsTaxed() throws {
    var plan = couple()
    plan.removeSpouse()
    let projection = project(plan, rules: .rules2026, goal: .largestEstate)
    let year = try #require(projection.years.first { $0.year == 2035 })
    #expect(year.ages == [65])
    #expect(year.taxes.map(\.spouseName) == ["Alex"])
    #expect(year.taxes[0].pensionSplit == 0)
    #expect(year.taxes[0].tax.total > 0)
    #expect(projection.years.last?.year == 2065)
    #expect(!WithdrawalStrategy.candidates(for: plan).contains(.equalizeSpouses))
}

@Test func nobodyContributesToASingleOwnersSpousalRRSP() {
    var plan = couple()
    plan.removeSpouse()
    plan.accounts = [Account(name: "Old", owner: "Alex", type: .spousalRRSP, balance: 1_000, expectedReturn: 0)]
    plan.contributionRoom = [ContributionRoom(spouse: "Alex", rrspDeductionLimit: 50_000)]
    plan.recurringContributions = [RecurringContribution(name: "S", amount: 500, frequency: .monthly, spouse: "Alex")]
    let year = project(plan, rules: .rules2026, goal: .largestEstate).years[1]
    #expect(year.balances[0].contributed == 0)
}

@Test func retirementLinksFollowARenameAndARemovedSpouse() {
    var plan = couple()
    plan.spendingPhases[0].fromRetirement = RetirementLink(spouse: "Sam")
    plan.renameSpouse("Sam", to: "Jo")
    #expect(plan.spendingPhases[0].fromRetirement?.spouse == "Jo")
    #expect(plan.spendingPhases[0].fromAge == plan.referenceSpouse.age(in: 2030))
    plan.removeSpouse()
    #expect(plan.spendingPhases[0].fromRetirement?.spouse == "Alex")
    #expect(plan.spendingPhases[0].fromAge == plan.referenceSpouse.age(in: 2028))
}
