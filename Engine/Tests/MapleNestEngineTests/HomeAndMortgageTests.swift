import Testing
import MapleNestEngine

// The Home and Mortgage: in net worth and estate, Mortgage payments as money out, and downsizing.
// Returns and inflation are zero unless a test says otherwise, so amounts can be checked by hand.

/// Alex is 60 in 2026 and retires in 2031; Spouse is younger. No benefits, so nothing is saved back.
private func plan(retires: CalendarDate = CalendarDate(2031, 1, 1), accounts: [Account] = [],
                  phases: [SpendingPhase] = [], inflation: Double = 0) -> Plan {
    let alex = Spouse(name: "Alex", birthDate: CalendarDate(1966, 6, 10), retirementDate: retires, planEndAge: 90,
                     oasResidenceYears: 0)
    let spouse = Spouse(name: "Spouse", birthDate: CalendarDate(1968, 3, 1), retirementDate: retires, planEndAge: 88,
                        oasResidenceYears: 0)
    return Plan(startYear: 2026, spouses: [alex, spouse], accounts: accounts, inflationRate: inflation,
                spendingPhases: phases)
}

private func year(_ projection: Projection, _ year: Int) -> ProjectionYear {
    projection.years.first { $0.year == year }!
}

private func expectCents(_ actual: Double, _ expected: Double, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(abs(actual - expected) < 0.01, "\(actual) is not \(expected)", sourceLocation: sourceLocation)
}

// MARK: - Mortgage amortization

/// A Canadian fixed-rate Mortgage compounds twice a year: 6% a year is 3% each half year, so the
/// monthly rate is 1.03^(1/6) − 1. Balance after n monthly payments P: B·(1+i)^n − P·((1+i)^n − 1)/i.
@Test func theMortgageAmortizesFromItsBalanceRateAndMonthlyPayment() {
    var p = plan()
    p.mortgage = Mortgage(balance: 200_000, rate: 0.06, monthlyPayment: 1_500)
    let projection = project(p, rules: .rules2026, goal: .largestEstate)

    // The Snapshot year shows the balance as entered, with no payments of its own.
    #expect(year(projection, 2026).mortgageBalance == 200_000)
    #expect(year(projection, 2026).mortgagePayments == 0)
    expectCents(year(projection, 2027).mortgageBalance, 193_682.94)
    expectCents(year(projection, 2027).mortgagePayments, 18_000)
    expectCents(year(projection, 2028).mortgageBalance, 186_981.17)
}

/// 10,000 at 6% with 1,000 a month is paid off in the eleventh month: the last payment is what is left.
@Test func theMortgageStopsWhenPaidOff() {
    var p = plan()
    p.mortgage = Mortgage(balance: 10_000, rate: 0.06, monthlyPayment: 1_000)
    let projection = project(p, rules: .rules2026, goal: .largestEstate)

    #expect(year(projection, 2027).mortgageBalance == 0)
    expectCents(year(projection, 2027).mortgagePayments, 10_281.18)
    #expect(year(projection, 2028).mortgagePayments == 0)
    #expect(projection.years.allSatisfy { $0.mortgageBalance >= 0 })
}

// MARK: - Net worth and estate

@Test func theHomeGrowsAtItsOwnRateAndCountsInNetWorthAndEstate() {
    // A TFSA, so the only thing that could be taxed on the final return is the Home.
    let tfsa = Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 50_000, expectedReturn: 0.05)
    var p = plan(accounts: [tfsa])
    p.home = Home(value: 800_000, growthRate: 0.03)
    let projection = project(p, rules: .rules2026, goal: .largestEstate)

    #expect(year(projection, 2026).homeValue == 800_000)
    expectCents(year(projection, 2027).homeValue, 824_000)
    expectCents(year(projection, 2028).homeValue, 848_720)
    // Net worth is the Accounts plus the Home: 52,500 + 824,000.
    expectCents(year(projection, 2027).netWorth, 876_500)
    // The estate at the end of the plan includes the Home: 800,000 × 1.03^30 + 50,000 × 1.05^30.
    #expect(projection.years.last?.year == 2056)
    expectCents(projection.endingBalance, 1_941_809.98 + 216_097.12)
    // The principal residence exemption: the Home passes on with no tax on the final return.
    expectCents(projection.afterTaxEstate, 1_941_809.98 + 216_097.12)
    expectCents(HeadlineNumbers(projection).estate!, 1_941_809.98 + 216_097.12)
}

@Test func theMortgageBalanceReducesNetWorth() {
    var p = plan()
    p.home = Home(value: 500_000, growthRate: 0)
    p.mortgage = Mortgage(balance: 200_000, rate: 0.06, monthlyPayment: 1_500)
    let projection = project(p, rules: .rules2026, goal: .largestEstate)

    #expect(year(projection, 2026).netWorth == 300_000)
    expectCents(year(projection, 2027).netWorth, 500_000 - 193_682.94)
}

@Test func homeAndMortgageAreShownInTodaysDollars() {
    var p = plan(inflation: 0.02)
    p.home = Home(value: 500_000, growthRate: 0.02)
    p.mortgage = Mortgage(balance: 200_000, rate: 0.06, monthlyPayment: 1_500)
    let today = project(p, rules: .rules2026, goal: .largestEstate).valued(in: .today)

    // Growing at the Inflation Rate, the Home keeps its value in today's dollars.
    expectCents(year(today, 2030).homeValue, 500_000)
    expectCents(year(today, 2027).mortgageBalance, 193_682.94 / 1.02)
    expectCents(year(today, 2027).mortgagePayments, 18_000 / 1.02)
}

// MARK: - Mortgage payments are money out

private let flat40k = [SpendingPhase(name: "Go-go", fromAge: 60, toAge: 100, yearlyTarget: 40_000)]
private let tfsa = Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 600_000, expectedReturn: 0)

private func mortgageItems(_ year: ProjectionYear) -> [CashFlowItem] {
    year.cashFlow.moneyOut.filter { $0.kind == .mortgage }
}

/// 60,000 at no interest and 1,000 a month runs from January 2027 to December 2031. Alex retires on
/// 1 January 2031, so the 2031 payments are funded on top of the Spending Phase target; earlier ones
/// come out of pay, which MapleNest never asks about.
@Test func mortgagePaymentsInRetirementAreFundedOnTopOfSpending() {
    var p = plan(accounts: [tfsa], phases: flat40k)
    p.mortgage = Mortgage(balance: 60_000, rate: 0, monthlyPayment: 1_000)
    let projection = project(p, rules: .rules2026, goal: .largestEstate)

    let working = year(projection, 2030)
    #expect(working.mortgagePayments == 12_000)
    #expect(working.withdrawals.isEmpty)
    #expect(mortgageItems(working).isEmpty)

    let retired = year(projection, 2031)
    #expect(retired.target == 40_000)
    #expect(retired.mortgagePayments == 12_000)
    #expect(retired.withdrawals.map(\.amount) == [52_000])
    #expect(retired.shortfall == 0)
    #expect(mortgageItems(retired).map(\.amount) == [12_000])
    #expect(retired.cashFlow.moneyOut.first { $0.kind == .spending }?.amount == 40_000)
    expectCents(retired.cashFlow.totalIn, retired.cashFlow.totalOut + retired.cashFlow.saved)

    // Paid off: back to the Spending Phase target alone.
    #expect(year(projection, 2032).withdrawals.map(\.amount) == [40_000])
    #expect(mortgageItems(year(projection, 2032)).isEmpty)
}

/// Retiring on 1 July 2031 funds the July to December payments only.
@Test func onlyMortgagePaymentsFromTheRetirementDateOnAreFunded() {
    var p = plan(retires: CalendarDate(2031, 7, 1), accounts: [tfsa], phases: flat40k)
    p.mortgage = Mortgage(balance: 60_000, rate: 0, monthlyPayment: 1_000)
    let projection = project(p, rules: .rules2026, goal: .largestEstate)

    // Half a year of spending (20,000) and six payments.
    #expect(year(projection, 2031).withdrawals.map(\.amount) == [26_000])
    #expect(mortgageItems(year(projection, 2031)).map(\.amount) == [6_000])
}

/// When the Accounts run dry the unpaid Mortgage is part of the Shortfall.
@Test func anUnfundedMortgagePaymentIsPartOfTheShortfall() {
    let small = Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 30_000, expectedReturn: 0)
    var p = plan(accounts: [small], phases: flat40k)
    p.mortgage = Mortgage(balance: 60_000, rate: 0, monthlyPayment: 1_000)
    let projection = project(p, rules: .rules2026, goal: .largestEstate)

    expectCents(year(projection, 2031).shortfall, 52_000 - 30_000)
}

// MARK: - Downsizing

/// Alex turns 70 on 10 June 2036. Downsizing then releases 300,000: the Home drops by that much and the
/// money is placed like an incoming One-time Event, filling TFSA room before Non-registered.
@Test func downsizingReleasesEquityInItsYearAndTheAllocationPlacesIt() {
    let ronTFSA = Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 0, expectedReturn: 0)
    let cash = Account(name: "Cash", owner: "Alex", type: .nonRegistered, balance: 0, expectedReturn: 0)
    var p = plan(accounts: [ronTFSA, cash])
    p.home = Home(value: 800_000, growthRate: 0, downsizing: Downsizing(age: 70, amountReleased: 300_000))
    let projection = project(p, rules: .rules2026, goal: .largestEstate)

    #expect(year(projection, 2035).homeValue == 800_000)
    #expect(year(projection, 2035).oneTimeEvents == 0)
    let moved = year(projection, 2036)
    #expect(moved.homeValue == 500_000)
    #expect(moved.oneTimeEvents == 300_000)
    // Ten Januaries of the 7,000 TFSA limit (2027 to 2036), then the rest in Non-registered.
    #expect(moved.balances.map(\.amount) == [70_000, 230_000])
    #expect(moved.netWorth == 800_000)
    let event = moved.cashFlow.moneyIn.first { $0.kind == .oneTimeEvent }
    #expect(event?.label == "Downsizing")
    #expect(event?.amount == 300_000)
    #expect(year(projection, 2037).homeValue == 500_000)
}

/// A downsizing can never release more than the Home is worth.
@Test func downsizingReleasesAtMostTheHomesValue() {
    let cash = Account(name: "Cash", owner: "Alex", type: .nonRegistered, balance: 0, expectedReturn: 0)
    var p = plan(accounts: [cash])
    p.home = Home(value: 200_000, growthRate: 0, downsizing: Downsizing(age: 70, amountReleased: 300_000))
    let projection = project(p, rules: .rules2026, goal: .largestEstate)

    #expect(year(projection, 2036).homeValue == 0)
    #expect(year(projection, 2036).balances[0].amount == 200_000)
}

// MARK: - CSV export

@Test func theCSVHasTheHomeAndMortgage() {
    var p = plan()
    p.home = Home(value: 500_000, growthRate: 0)
    p.mortgage = Mortgage(balance: 60_000, rate: 0, monthlyPayment: 1_000)
    let lines = project(p, rules: .rules2026, goal: .largestEstate).csv(spouseNames: ["Alex", "Spouse"], province: .ontario)
        .split(separator: "\n").map(String.init)

    #expect(lines[0].hasSuffix(",Surplus,Home,Mortgage,Mortgage payments,Net worth"))
    // 2027: 12 payments of 1,000 leave 48,000 owed.
    #expect(lines[2].hasSuffix(",500000.00,48000.00,12000.00,452000.00"))
}

@Test func theMortgageSaysWhenItIsPaidOff() {
    // 60,000 at no interest and 1,000 a month: the last payment is in December 2031.
    #expect(Mortgage(balance: 60_000, rate: 0, monthlyPayment: 1_000).payoffYear(from: 2026) == 2031)
    #expect(Mortgage(balance: 10_000, rate: 0.06, monthlyPayment: 1_000).payoffYear(from: 2026) == 2027)
    // 200,000 at 6% costs about 988 a month in interest, so 900 never pays it off.
    #expect(Mortgage(balance: 200_000, rate: 0.06, monthlyPayment: 900).payoffYear(from: 2026) == nil)
}
