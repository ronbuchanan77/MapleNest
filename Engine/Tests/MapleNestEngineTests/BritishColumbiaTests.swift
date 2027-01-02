import Foundation
import Testing
import MapleNestEngine

/// British Columbia's tax, worked line by line the way Form BC428 does it with the 2026 rules file, and the
/// places a plan's province has to reach. Expected values are hand calculations, not output of the engine.

private let bc = Rules.rules2026.applying(.britishColumbia)

private func expectCents(_ actual: Double, _ expected: Double, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(abs(actual - expected) < 0.005, "got \(actual), expected \(expected)", sourceLocation: sourceLocation)
}

private func bcTax(_ income: TaxableIncome, in year: Int = 2026, inflation: Double = 0.02) -> TaxBreakdown {
    incomeTax(on: income, in: year, rules: bc, inflationRate: inflation)
}

/// 68 with $60,000, $20,000 of it pension income.
@Test func bcTaxUsesItsOwnBracketsAndCredits() {
    let tax = bcTax(TaxableIncome(amount: 60_000, eligiblePensionIncome: 20_000, age: 68))
    // 5.60% × 50,363 = 2,820.328; 7.70% × 9,637 = 742.049; total 3,562.377
    // age 5,927 − 15% × (60,000 − 44,119) = 3,544.85; credits (13,216 + 3,544.85 + 1,000) × 5.60% = 994.6076
    expectCents(tax.provincialBasic, 2_567.7694)
    // The tax reduction is gone above $44,952, and Ontario's surtax and Health Premium don't apply.
    expectCents(tax.provincialTaxReduction, 0)
    expectCents(tax.provincialSurtax, 0)
    expectCents(tax.healthPremium, 0)
    expectCents(tax.provincial, 2_567.7694)
}

@Test func bcTaxReductionShrinksAsIncomeRises() {
    let tax = bcTax(TaxableIncome(amount: 30_000, age: 62))
    // 5.60% × (30,000 − 13,216) = 939.904; 690 − 3.56% × (30,000 − 25,570) = 532.292
    expectCents(tax.provincialBasic, 939.904)
    expectCents(tax.provincialTaxReduction, 532.292)
    expectCents(tax.provincial, 407.612)
}

@Test func bcTaxReductionNeverGoesBelowZeroTax() {
    // 5.60% × (20,000 − 13,216) = 379.904, less than the full $690.
    let tax = bcTax(TaxableIncome(amount: 20_000, age: 62))
    expectCents(tax.provincialTaxReduction, 379.904)
    expectCents(tax.provincial, 0)
}

@Test func bcTopBracket() {
    // 50,363 × 5.6% + 50,365 × 7.7% + 14,920 × 10.5% + 24,782 × 12.29% + 49,975 × 14.7% + 75,140 × 16.8%
    // + 34,455 × 20.5% = 38,343.8608; less 13,216 × 5.6% = 740.096
    expectCents(bcTax(TaxableIncome(amount: 300_000, age: 60)).provincial, 38_343.8608 - 740.096)
}

@Test func federalTaxAndOASRecoveryAreTheSameInBothProvinces() {
    let income = TaxableIncome(amount: 120_000, eligiblePensionIncome: 20_000, oas: 9_000, age: 70)
    let ontario = incomeTax(on: income, in: 2026, rules: .rules2026, inflationRate: 0.02)
    #expect(bcTax(income).federal == ontario.federal)
    #expect(bcTax(income).oasRecovery == ontario.oasRecovery)
    #expect(bcTax(income).provincial != ontario.provincial)
}

/// BC Budget 2026: no indexing for 2027 to 2030. Federal values are indexed throughout.
@Test func bcIndexingIsPausedThrough2030() {
    let income = TaxableIncome(amount: 60_000, age: 60)
    #expect(bcTax(income, in: 2030).provincial == bcTax(income).provincial)
    #expect(bcTax(income, in: 2030).federal < bcTax(income).federal)
    // 2031 is one year of 2%: threshold 51,370.26, basic personal amount 13,480.32.
    // 2,876.73456 + 7.70% × 8,629.74 = 3,541.22454; less 754.89792
    expectCents(bcTax(income, in: 2031).provincial, 2_786.32662)
}

@Test func bcMarginalRatesIncludeTheTaxReduction() {
    let rates = marginalRates(in: 2026, rules: bc, inflationRate: 0.02)
    func rate(at income: Double) -> Double? { rates.last { $0.from <= income }?.rate }
    #expect(rates.map(\.from) == rates.map(\.from).sorted())
    #expect(rate(at: 20_000) == 0.14)    // the tax reduction cancels BC tax
    #expect(rate(at: 35_000) == 0.2316)  // 14% + 5.60% + 3.56%
    #expect(rate(at: 48_000) == 0.196)   // 14% + 5.60%
    #expect(rate(at: 110_000) == 0.31)   // 20.5% + 10.5%
    #expect(rate(at: 400_000) == 0.535)  // 33% + 20.5%
}

// MARK: - The plan's province

private func plan(_ province: Province, _ accounts: [Account], born: Int = 1958, spending: Double = 60_000) -> Plan {
    var plan = Plan(startYear: 2026,
                    spouses: [Spouse(name: "Alex", birthDate: CalendarDate(born, 6, 1), retirementDate: CalendarDate(2020, 1, 1),
                                     planEndAge: 75)],
                    accounts: accounts, inflationRate: 0.02,
                    spendingPhases: [SpendingPhase(name: "All", fromAge: 40, toAge: 100, yearlyTarget: spending)])
    plan.province = province
    return plan
}

private func account(_ type: AccountType, _ balance: Double) -> Account {
    Account(name: "Alex \(type.rawValue)", owner: "Alex", type: type, balance: balance, expectedReturn: 0)
}

/// Every year's tax in the Projection, and the tax in the estate, is what the plan's province charges.
@Test func theProjectionChargesThePlansProvince() throws {
    let bcPlan = plan(.britishColumbia, [account(.rrsp, 900_000)])
    let projection = project(bcPlan, rules: .rules2026, goal: .largestEstate)
    let y = projection.years[1]
    let t = y.taxes[0]
    let income = TaxableIncome(amount: t.taxableIncome, eligiblePensionIncome: t.taxableIncome, age: y.ages[0])
    #expect(t.tax.provincial > 0)
    expectCents(t.tax.provincial, bcTax(income, in: y.year).provincial)

    let estates = projection.estateValues(of: bcPlan, rules: .rules2026, in: .future)
    expectCents(try #require(estates.last).amount, projection.afterTaxEstate)
    var ontario = bcPlan
    ontario.province = .ontario
    #expect(project(ontario, rules: .rules2026, goal: .largestEstate).years[1].taxes[0].tax.provincial != t.tax.provincial)
}

/// With no volatility every Stress Test run is the Projection, so its net worth shows which province it taxed.
@Test func theStressTestAndBadMarketsUseThePlansProvince() {
    var bcPlan = plan(.britishColumbia, [account(.rrsp, 900_000)])
    bcPlan.volatility = 0
    let projection = project(bcPlan, rules: .rules2026, goal: .largestEstate)
    let stress = stressTest(bcPlan, rules: .rules2026, strategy: projection.strategy, runs: 2, seed: 7)
    expectCents(stress.years.last?.median ?? 0, projection.years.last?.netWorth ?? -1)

    var ontario = bcPlan
    ontario.province = .ontario
    let strategy = projection.strategy
    #expect(badMarkets(bcPlan, rules: .rules2026, strategy: strategy) != badMarkets(ontario, rules: .rules2026, strategy: strategy))
}

/// A BC LIRA can become a LIF from 50; Ontario's waits until 55.
@Test func aBCLIRABecomesALIFFrom50() {
    let lira = account(.lira, 100_000)
    let inBC = project(plan(.britishColumbia, [lira], born: 1976), rules: .rules2026, goal: .largestEstate)
    let inOntario = project(plan(.ontario, [lira], born: 1976), rules: .rules2026, goal: .largestEstate)
    // Alex turns 51 in 2027, and is 50 on 1 January: BC's maximum is 6.27%.
    #expect(inBC.years[1].balances[0].type == .lif)
    expectCents(inBC.years[1].withdrawals.reduce(0) { $0 + $1.amount }, 6_270)
    #expect(inOntario.years[1].balances[0].type == .lira)
}

@Test func bcLIFMaximumsRunFrom50() {
    #expect(bc.withdrawals.lifMaximumFactors.map(\.age) == Array(50...89))
    // From 55 BC and Ontario publish the same shares.
    #expect(bc.withdrawals.lifMaximumFactors.dropFirst(5).map(\.factor.value)
        == Rules.rules2026.withdrawals.lifMaximumFactors.map(\.factor.value))
}

@Test func exportsNameBCTaxAndHoldOnlyBCRules() throws {
    let bcPlan = plan(.britishColumbia, [account(.rrsp, 900_000)])
    let csv = project(bcPlan, rules: .rules2026, goal: .largestEstate).csv(spouseNames: ["Alex"], province: .britishColumbia)
    #expect(csv.contains("Alex BC tax"))
    #expect(!csv.contains("Ontario"))

    let files = crossCheckFiles(bcPlan, rules: .rules2026, goal: .largestEstate, scenario: "BC")
    #expect(files.transactions.contains("british_columbia_tax"))
    #expect(!files.transactions.contains("ontario_tax"))
    let config = try JSONSerialization.jsonObject(with: Data(files.config.utf8)) as! [String: Any]
    let rules = config["rules"] as! [String: Any]
    #expect(rules["britishColumbia"] != nil)
    #expect(rules["ontario"] == nil)
}

@Test func aMarginalRateFromTheOldProvinceIsNoticed() throws {
    var p = plan(.ontario, [account(.rrsp, 100_000)])
    #expect(!p.hasMarginalRateFromAnotherProvince(rules: .rules2026))
    let top = try #require(marginalRates(in: 2026, rules: .rules2026, inflationRate: 0.02).last).rate
    p.contributionRoom = [ContributionRoom(spouse: "Alex", tfsaRoom: 0)]
    p.contributionRoom[0].marginalRate = top
    #expect(!p.hasMarginalRateFromAnotherProvince(rules: .rules2026))
    p.province = .britishColumbia
    #expect(p.hasMarginalRateFromAnotherProvince(rules: .rules2026))
    // A rate in neither list was typed on purpose.
    p.contributionRoom[0].marginalRate = 0.1234
    #expect(!p.hasMarginalRateFromAnotherProvince(rules: .rules2026))
}
