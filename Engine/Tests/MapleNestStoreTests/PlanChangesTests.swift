import Foundation
import Testing
import MapleNestEngine
import MapleNestStore

@Test func aCopyOfThePlanChangesNothing() {
    #expect(samplePlan().changes(from: samplePlan()).isEmpty)
}

@Test func spouseChangesNameTheSpouse() {
    var plan = samplePlan()
    plan.spouses[0].retirementDate = CalendarDate(2030, 7, 1)
    plan.spouses[1].cppStartAge = 70
    plan.spouses[1].oasStartAge = 70

    #expect(plan.changes(from: samplePlan()) == [
        "Alex's Retirement Date: 2032-07-01 → 2030-07-01",
        "Spouse's CPP start age: 65 → 70",
        "Spouse's OAS Start Age: 65 → 70",
    ])
}

@Test func addedChangedAndRemovedItemsAreListedByName() {
    var plan = samplePlan()
    plan.oneTimeEvents.append(OneTimeEvent(name: "Sell the cottage", date: CalendarDate(2036, 6, 1), amount: 300_000,
                                           direction: .moneyIn))
    plan.spendingPhases[0].yearlyTarget = 110_000
    plan.accounts.removeLast()

    #expect(plan.changes(from: samplePlan()) == [
        "Removed Account \"Joint cash\"",
        "Added One-time Event \"Sell the cottage\"",
        "Spending Phase \"Go-go\" yearly target: $96,000 → $110,000",
    ])
}

@Test func ratesShowAsPercentages() {
    var plan = samplePlan()
    plan.inflationRate = 0.025
    plan.recurringContributions[0].yearlyIncrease = 0.03

    #expect(plan.changes(from: samplePlan()) == [
        "Recurring Contribution \"Alex's savings\" yearly increase: 2% → 3%",
        "Inflation Rate: 2.1% → 2.5%",
    ])
}

@Test func aNewDefaultReturnIsOneChangeNotOnePerAccount() {
    var plan = samplePlan()
    plan.defaultReturn = 0.06

    #expect(plan.changes(from: samplePlan()) == ["Default return: 5.5% → 6%"])
}

@Test func theStressTestVolatilityShowsAsAPercentage() {
    var plan = samplePlan()
    plan.volatility = 0.15

    #expect(plan.changes(from: samplePlan()) == ["Stress Test volatility: 10% → 15%"])
}

@Test func aWorkplacePensionCanBeAddedOrChanged() {
    var plan = samplePlan()
    plan.spouses[0].workplacePension = WorkplacePension(yearlyAmount: 24_000, startAge: 65, indexed: true)
    plan.spouses[1].workplacePension?.startAge = 62

    #expect(plan.changes(from: samplePlan()) == [
        "Alex's Workplace Pension: none → $24,000 a year from 65, indexed",
        "Spouse's Workplace Pension start age: 60 → 62",
    ])
}

@Test func newSnapshotsAndTheTrackingStartAreNotScenarioChanges() {
    var plan = samplePlan()
    plan.snapshotMonth = "2026-11"
    plan.trackingStartMonth = "2026-10"
    plan.startYear = 2027
    plan.accounts[0].tracker = TrackerAccountRef(id: "7F1C", name: "Acme Life RRSP")

    #expect(plan.changes(from: samplePlan()).isEmpty)
}

@Test func homeAndMortgageChangesAreWordedPlainly() {
    var plan = samplePlan()
    plan.home?.value = 1_000_000
    plan.home?.downsizing = nil
    plan.mortgage = nil

    #expect(plan.changes(from: samplePlan()) == [
        "Removed Home downsizing",
        "Home value: $950,000 → $1,000,000",
        "Removed Mortgage",
    ])
    #expect(samplePlan().changes(from: plan) == [
        "Added Home downsizing",
        "Home value: $1,000,000 → $950,000",
        "Added Mortgage",
    ])
}

@Test func aChangedOptimizationGoalIsWordedAsInTheApp() {
    var plan = samplePlan()
    plan.optimizationGoal = .highestSpending

    #expect(plan.changes(from: samplePlan()) == ["Optimization Goal: Pay the least tax → Spend the most"])
}

@Test func addingOrRemovingASpouseIsListed() {
    let single = Plan(startYear: 2026, spouses: [Spouse(name: "Alex", birthYear: 1970)], accounts: [],
                      inflationRate: 0.02)
    var couple = single
    _ = couple.addSpouse(named: "Jo")
    #expect(couple.changes(from: single) == ["Added Spouse \"Jo\""])
    #expect(single.changes(from: couple) == ["Removed Spouse \"Jo\""])
}
