import Foundation
import Testing
import MapleNestEngine
import MapleNestStore

/// The example from docs/plan-json-format.md, kept in step with it.
private let documentedExample = """
{
  "format": "MapleNest plan",
  "formatVersion": 1,
  "plan": {
    "startYear": 2026,
    "province": "ON",
    "inflationRate": 0.021,
    "defaultReturn": 0.055,
    "volatility": 0.1,
    "stockShare": 0.6,
    "optimizationGoal": "leastLifetimeTax",
    "spouses": [
      { "name": "Alex", "birthYear": 1970, "birthDate": "1970-05-10", "retirementDate": "2032-07-01", "planEndAge": 95,
        "cppEstimate": 13500, "cppStartAge": 67, "oasStartAge": 67, "oasResidenceYears": 40 },
      { "name": "Spouse", "birthYear": 1976, "birthDate": "1976-09-03", "retirementDate": "2033-01-01", "planEndAge": 97,
        "cppEstimate": 9800, "cppStartAge": 65, "oasStartAge": 65, "oasResidenceYears": 34,
        "workplacePension": { "yearlyAmount": 18000, "startAge": 60, "indexed": false } }
    ],
    "accounts": [
      { "name": "Alex RRSP", "owner": "Alex", "type": "RRSP", "balance": 548200.25, "expectedReturn": 0.055, "usesDefaultReturn": true, "byHand": false },
      { "name": "Spouse TFSA", "owner": "Spouse", "type": "TFSA", "balance": 95000, "expectedReturn": 0.05, "usesDefaultReturn": false, "byHand": false },
      { "name": "Joint cash", "owner": "Alex", "type": "Non-registered", "balance": 12345.67, "expectedReturn": 0.03, "usesDefaultReturn": false, "byHand": false,
        "costBase": 10000 }
    ],
    "removedTrackerIDs": [],
    "recurringContributions": [
      { "name": "Alex's savings", "amount": 1500, "frequency": "monthly", "yearlyIncrease": 0.02, "spouse": "Alex" },
      { "name": "Spouse's TFSA top-up", "amount": 7000, "frequency": "yearly", "yearlyIncrease": 0, "spouse": "Spouse" }
    ],
    "oneTimeEvents": [
      { "name": "Inheritance", "date": "2030-06-15", "amount": 200000, "direction": "in" },
      { "name": "New car", "date": "2033-04-01", "amount": 45000, "direction": "out", "account": "Joint cash" }
    ],
    "spendingPhases": [
      { "name": "Go-go", "fromAge": 58, "toAge": 69, "yearlyTarget": 96000 },
      { "name": "Slow-go", "fromAge": 70, "toAge": 79, "yearlyTarget": 84000 },
      { "name": "No-go", "fromAge": 80, "toAge": 97, "yearlyTarget": 70000 }
    ],
    "spendingGoals": [
      { "name": "Travel", "amount": 15000, "fromAge": 60, "toAge": 75, "everyYears": 1 },
      { "name": "Car", "amount": 45000, "fromAge": 62, "toAge": 86, "everyYears": 8 },
      { "name": "Kitchen", "amount": 60000, "fromAge": 66, "toAge": 66 }
    ],
    "withdrawalOverrides": [ { "phase": "Go-go", "shares": { "registered": 0.6, "tfsa": 0.4 } } ],
    "legacyTarget": 500000,
    "contributionRoom": [
      { "spouse": "Alex", "rrspDeductionLimit": 22400, "tfsaRoom": 7000, "newRRSPRoomPerYear": 18000, "marginalRate": 0.4341 },
      { "spouse": "Spouse", "rrspDeductionLimit": 14100, "tfsaRoom": 7000, "newRRSPRoomPerYear": 12000, "fhsaRoom": 8000 }
    ],
    "contributionRoomUpdated": "2026-01-15",
    "allocationOrder": ["FHSA", "RRSP", "Spousal RRSP", "TFSA", "Non-registered"],
    "home": { "value": 950000, "growthRate": 0.03, "downsizing": { "age": 78, "amountReleased": 350000 } },
    "mortgage": { "balance": 180000, "rate": 0.045, "monthlyPayment": 3000 }
  }
}
"""

@Test func theDocumentedExampleReadsAsThePlan() throws {
    #expect(try PlanJSON.decode(Data(documentedExample.utf8)) == samplePlan())
}

@Test func exportWritesTheDocumentedFormat() throws {
    let exported = try PlanJSON.encode(samplePlan())

    // Compare as parsed JSON, so key order and spacing don't matter.
    let actual = try JSONSerialization.jsonObject(with: exported) as! NSDictionary
    let expected = try JSONSerialization.jsonObject(with: Data(documentedExample.utf8)) as! NSDictionary
    #expect(actual == expected)
}

@Test func exportIsReadableByPeople() throws {
    let text = String(decoding: try PlanJSON.encode(samplePlan()), as: UTF8.self)
    #expect(text.contains("\n  \"format\" : \"MapleNest plan\""))
}

@Test func aNewerFormatVersionIsRefused() {
    let newer = documentedExample.replacingOccurrences(of: "\"formatVersion\": 1", with: "\"formatVersion\": 2")
    #expect(throws: PlanJSONError.self) { try PlanJSON.decode(Data(newer.utf8)) }
}

/// A plan file saved before ticket #9, with no birth dates, Retirement Dates, default return,
/// Recurring Contributions or One-time Events.
private let fileFromBeforeTheSavingYears = """
{
  "format": "MapleNest plan",
  "formatVersion": 1,
  "plan": {
    "startYear": 2026,
    "inflationRate": 0.021,
    "spouses": [
      { "name": "Alex", "birthYear": 1970, "planEndAge": 95 },
      { "name": "Spouse", "birthYear": 1976, "planEndAge": 97 }
    ],
    "accounts": [
      { "name": "Alex RRSP", "owner": "Alex", "type": "RRSP", "balance": 548200.25, "expectedReturn": 0.055 }
    ]
  }
}
"""

@Test func aPlanFromBeforeTheSavingYearsStillOpens() throws {
    let plan = try PlanJSON.decode(Data(fileFromBeforeTheSavingYears.utf8))

    // Born 1 January of the birth year, retiring on their 65th birthday.
    #expect(plan.spouses[0].birthDate == CalendarDate(1970, 1, 1))
    #expect(plan.spouses[0].retirementDate == CalendarDate(2035, 1, 1))
    #expect(plan.spouses[1].retirementDate == CalendarDate(2041, 1, 1))
    #expect(plan.spouses[1].planEndAge == 97)
    #expect(plan.defaultReturn == 0.05)
    #expect(plan.volatility == 0.10)
    #expect(plan.stockShare == 0.60)
    #expect(plan.accounts[0].expectedReturn == 0.055)
    #expect(plan.accounts[0].usesDefaultReturn == false)
    #expect(plan.recurringContributions.isEmpty)
    #expect(plan.oneTimeEvents.isEmpty)
    // Nothing from ticket #11 yet: no Spending Phases, no CPP Estimate, CPP and OAS from 65 with
    // full residence, and no Workplace Pension.
    #expect(plan.spendingPhases.isEmpty)
    // Nothing from ticket #20 yet: no Spending Goals or Legacy Target.
    #expect(plan.spendingGoals.isEmpty)
    #expect(plan.legacyTarget == nil)
    #expect(plan.spouses[0].cppEstimate == 0)
    #expect(plan.spouses[0].cppStartAge == 65)
    #expect(plan.spouses[0].oasStartAge == 65)
    #expect(plan.spouses[0].oasResidenceYears == 40)
    #expect(plan.spouses[0].workplacePension == nil)
    // No Contribution Room entered yet, and the default Allocation order.
    #expect(plan.contributionRoom.isEmpty)
    #expect(plan.allocationOrder == [.fhsa, .rrsp, .spousalRRSP, .tfsa, .nonRegistered])
    #expect(plan.contributionRoomUpdated == nil)
    // No Home or Mortgage (ticket #21).
    #expect(plan.home == nil)
    #expect(plan.mortgage == nil)
    // The default Optimization Goal (ticket #14).
    #expect(plan.optimizationGoal == .largestEstate)
    // Ontario, the only province before there was a choice.
    #expect(plan.province == .ontario)
}

@Test func theProvinceIsSavedByItsCode() throws {
    var plan = samplePlan()
    plan.province = .britishColumbia
    let exported = try PlanJSON.encode(plan)
    #expect(String(decoding: exported, as: UTF8.self).contains("\"province\" : \"BC\""))
    #expect(try PlanJSON.decode(exported) == plan)
}

@Test func aBadDateIsRefused() {
    let bad = documentedExample.replacingOccurrences(of: "\"2030-06-15\"", with: "\"15/06/2030\"")
    #expect(throws: DecodingError.self) { try PlanJSON.decode(Data(bad.utf8)) }
}
