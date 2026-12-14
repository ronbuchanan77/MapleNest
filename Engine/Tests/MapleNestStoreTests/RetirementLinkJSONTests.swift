import Testing
import Foundation
import MapleNestEngine
import MapleNestStore

private func plan() -> Plan {
    var plan = Plan(startYear: 2026,
                    spouses: [Spouse(name: "Alex", birthDate: CalendarDate(1970, 1, 1),
                                     retirementDate: CalendarDate(2032, 7, 1))],
                    accounts: [], inflationRate: 0)
    var phase = SpendingPhase(name: "Go-go", fromAge: 0, toAge: 70, yearlyTarget: 1)
    phase.fromRetirement = RetirementLink(spouse: "Alex")
    plan.spendingPhases = [phase]
    plan.spouses[0].cppRetirement = RetirementLink(spouse: "Alex")
    return plan
}

@Test func retirementLinksRoundTripThroughPlanJSON() throws {
    let original = plan()
    #expect(try PlanJSON.decode(PlanJSON.encode(original)) == original)
}

@Test func aHandEditedRetirementDateMovesLinkedInputsOnReading() throws {
    let text = String(decoding: try PlanJSON.encode(plan()), as: UTF8.self)
        .replacingOccurrences(of: "2032-07-01", with: "2035-07-01")
    #expect(try PlanJSON.decode(Data(text.utf8)).spendingPhases[0].fromAge == 65)
}

@Test func aChangedStartIsDescribedInWords() {
    var fixed = plan()
    fixed.spendingPhases[0].fromRetirement = nil
    #expect(plan().changes(from: fixed).contains("Spending Phase \"Go-go\" starts at: none → Alex retires"))
}

@Test func contributionRangesRoundTripAndAreOptional() throws {
    var original = plan()
    original.recurringContributions = [
        RecurringContribution(name: "Savings", amount: 500, frequency: .monthly, spouse: "Alex")
    ]
    let plain = String(decoding: try PlanJSON.encode(original), as: UTF8.self)
    #expect(!plain.contains("endRetirement"))
    #expect(try PlanJSON.decode(Data(plain.utf8)) == original)

    original.recurringContributions[0].start = CalendarDate(2028, 1, 1)
    original.recurringContributions[0].endRetirement = RetirementLink(spouse: "Alex")
    let read = try PlanJSON.decode(PlanJSON.encode(original))
    #expect(read == original)
    #expect(read.recurringContributions[0].end == CalendarDate(2032, 7, 1))
}
