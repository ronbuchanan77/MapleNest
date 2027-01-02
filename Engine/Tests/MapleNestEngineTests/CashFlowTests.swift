import Testing
import MapleNestEngine

// Cash Flow, the Taxes view, lifetime totals, chart phases and the Year Detail panel, all read from
// the Projection.

/// Alex (born 1962) retires on 1 July 2028 and Spouse (born 1964) on 1 January 2030. They save
/// monthly with a Marginal Rate refund, receive an inheritance and pay for a roof, then live on
/// CPP, OAS and withdrawals. Spending is set high late in life so the plan runs short.
private func lifetimePlan() -> Plan {
    var plan = Plan(
        startYear: 2026,
        spouses: [
            Spouse(name: "Alex", birthDate: CalendarDate(1962, 5, 10), retirementDate: CalendarDate(2028, 7, 1),
                   planEndAge: 95, cppEstimate: 13_000, cppStartAge: 65, oasStartAge: 65),
            Spouse(name: "Spouse", birthDate: CalendarDate(1964, 9, 3), retirementDate: CalendarDate(2030, 1, 1),
                   planEndAge: 95, cppEstimate: 9_000, cppStartAge: 60, oasStartAge: 67,
                   workplacePension: WorkplacePension(yearlyAmount: 12_000, startAge: 65)),
        ],
        accounts: [
            Account(name: "Alex RRSP", owner: "Alex", type: .rrsp, balance: 400_000, expectedReturn: 0.05),
            Account(name: "Spouse TFSA", owner: "Spouse", type: .tfsa, balance: 90_000, expectedReturn: 0.06),
            Account(name: "Joint cash", owner: "Alex", type: .nonRegistered, balance: 60_000, expectedReturn: 0.04),
        ],
        inflationRate: 0.02,
        recurringContributions: [
            RecurringContribution(name: "Alex's savings", amount: 1_500, frequency: .monthly, spouse: "Alex"),
            RecurringContribution(name: "Spouse's savings", amount: 9_000, frequency: .yearly, spouse: "Spouse"),
        ],
        oneTimeEvents: [
            OneTimeEvent(name: "Snapshot-year gift", date: CalendarDate(2026, 8, 1), amount: 5_000, direction: .moneyIn),
            OneTimeEvent(name: "Inheritance", date: CalendarDate(2031, 3, 1), amount: 150_000, direction: .moneyIn),
            OneTimeEvent(name: "New roof", date: CalendarDate(2033, 6, 1), amount: 25_000, direction: .moneyOut),
        ],
        spendingPhases: [
            SpendingPhase(name: "Go-go", fromAge: 66, toAge: 75, yearlyTarget: 70_000),
            SpendingPhase(name: "No-go", fromAge: 76, toAge: 95, yearlyTarget: 120_000),
        ]
    )
    plan.contributionRoom = [
        ContributionRoom(spouse: "Alex", rrspDeductionLimit: 30_000, newRRSPRoomPerYear: 10_000, marginalRate: 0.43),
        ContributionRoom(spouse: "Spouse", tfsaRoom: 20_000),
    ]
    return plan
}

private func run(_ plan: Plan) -> Projection { project(plan, rules: .rules2026, goal: .largestEstate) }

private func expectCents(_ actual: Double, _ expected: Double, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(abs(actual - expected) < 0.01, "\(actual) is not \(expected)", sourceLocation: sourceLocation)
}

// MARK: - Cash Flow

@Test func moneyInEqualsMoneyOutPlusSavedEveryYear() {
    let plan = lifetimePlan()
    for dollars in Dollars.allCases {
        let projection = run(plan).valued(in: dollars)
        for year in projection.years {
            let flow = year.cashFlow
            expectCents(flow.totalIn, flow.totalOut + flow.saved)
        }
    }
}

/// Saved is what went into the Accounts (or found no room), so it explains how balances moved
/// beyond growth: placed money in, and withdrawals out (including those that pay for One-time Events).
@Test func savedIsWhatMovedIntoTheAccountsBeyondGrowth() {
    let plan = lifetimePlan()
    let projection = run(plan)
    var previous = plan.accounts.map(\.balance)
    var growth = plan.accounts.map { _ in 0.0 }
    for year in projection.years {
        let grown = zip(previous, growth).map { $0 * (1 + $1) }
        let change = zip(year.balances.map(\.amount), grown).reduce(0) { $0 + $1.0 - $1.1 }
        let withdrawn = year.cashFlow.moneyIn.filter { [.withdrawal, .minimumWithdrawal].contains($0.kind) }
            .reduce(0) { $0 + $1.amount }
        expectCents(change, year.cashFlow.saved - year.unplaced - withdrawn)
        previous = year.balances.map(\.amount)
        growth = plan.accounts.map(\.expectedReturn)
    }
    #expect(projection.years.contains { $0.shortfall > 0 }, "the plan should run short to cover Shortfall years")
    #expect(projection.years.contains { $0.surplus > 0 }, "the plan should have a surplus year")
}

/// Alex (born 1958) is retired with CPP of 12,000 a year; Spouse has nothing. Zero returns and inflation.
private func retiredPlan(target: Double) -> Plan {
    Plan(
        startYear: 2026,
        spouses: [
            Spouse(name: "Alex", birthDate: CalendarDate(1958, 6, 10), retirementDate: CalendarDate(2020, 1, 1),
                   cppEstimate: 12_000, oasResidenceYears: 0),
            Spouse(name: "Spouse", birthDate: CalendarDate(1960, 3, 1), retirementDate: CalendarDate(2020, 1, 1),
                   oasResidenceYears: 0),
        ],
        accounts: [Account(name: "Spouse TFSA", owner: "Spouse", type: .tfsa, balance: 100_000, expectedReturn: 0)],
        inflationRate: 0,
        spendingPhases: [SpendingPhase(name: "Go-go", fromAge: 60, toAge: 95, yearlyTarget: target)]
    )
}

@Test func aRetirementYearShowsEachSourceAgainstSpendingAndTax() {
    let flow = run(retiredPlan(target: 20_000)).years.first { $0.year == 2027 }!.cashFlow

    // 12,000 of CPP is below the basic personal amount, so no tax; the TFSA tops it up to 20,000.
    #expect(flow.moneyIn == [
        CashFlowItem(kind: .cpp, label: "CPP", owner: "Alex", amount: 12_000),
        CashFlowItem(kind: .withdrawal, label: "Spouse TFSA", owner: "Spouse", accountType: .tfsa, amount: 8_000),
    ])
    #expect(flow.moneyOut == [CashFlowItem(kind: .spending, label: "Spending", amount: 20_000)])
    #expect(flow.saved == 0)
}

@Test func aShortYearSpendsOnlyWhatCameIn() {
    // 12,000 of CPP and the whole 100,000 TFSA cannot fund 200,000 of spending.
    let year = run(retiredPlan(target: 200_000)).years.first { $0.year == 2027 }!
    #expect(year.shortfall > 0)
    expectCents(year.cashFlow.moneyOut.first { $0.kind == .spending }!.amount, 112_000)
}

@Test func beforeRetirementTheCashFlowShowsSavingsOnly() {
    let plan = Plan(
        startYear: 2026,
        spouses: [
            Spouse(name: "Alex", birthDate: CalendarDate(1970, 5, 10), retirementDate: CalendarDate(2035, 1, 1)),
            Spouse(name: "Spouse", birthDate: CalendarDate(1976, 9, 3), retirementDate: CalendarDate(2035, 1, 1)),
        ],
        accounts: [Account(name: "Joint cash", owner: "Alex", type: .nonRegistered, balance: 0, expectedReturn: 0)],
        inflationRate: 0,
        recurringContributions: [RecurringContribution(name: "Alex's savings", amount: 1_000, frequency: .monthly, spouse: "Alex")]
    )
    let flow = run(plan).years.first { $0.year == 2027 }!.cashFlow

    #expect(flow.moneyIn == [CashFlowItem(kind: .savings, label: "Alex's savings", amount: 12_000)])
    #expect(flow.moneyOut.isEmpty)
    #expect(flow.saved == 12_000)
}

@Test func theCashFlowFiltersToOneSpousesOwnItems() {
    let flow = run(retiredPlan(target: 20_000)).years.first { $0.year == 2027 }!.cashFlow

    #expect(flow.owned(by: "Alex").moneyIn.map(\.label) == ["CPP"])
    #expect(flow.owned(by: "Spouse").moneyIn.map(\.label) == ["Spouse TFSA"])
    #expect(flow.owned(by: "Spouse").moneyOut.isEmpty)
    #expect(flow.owned(by: nil) == flow)
}

// MARK: - Taxes view and lifetime totals

/// Alex and Spouse (both born 1960) are 67 in 2027, each with a 60,000 Workplace Pension, so pension
/// splitting cannot help, and they spend 10,000 a year. Zero inflation keeps the 2026 rules.
private func pensionPlan() -> Plan {
    let pension = WorkplacePension(yearlyAmount: 60_000, startAge: 60)
    return Plan(
        startYear: 2026,
        spouses: [
            Spouse(name: "Alex", birthDate: CalendarDate(1960, 1, 1), retirementDate: CalendarDate(2020, 1, 1),
                   oasResidenceYears: 0, workplacePension: pension),
            Spouse(name: "Spouse", birthDate: CalendarDate(1960, 1, 1), retirementDate: CalendarDate(2020, 1, 1),
                   oasResidenceYears: 0, workplacePension: pension),
        ],
        accounts: [],
        inflationRate: 0,
        spendingPhases: [SpendingPhase(name: "Go-go", fromAge: 60, toAge: 95, yearlyTarget: 10_000)]
    )
}

/// The worked example in TaxTests: 60,000 of pension income at 67.
private let federalOn60k = 4_908.533
private let ontarioOn60k = 2_910.43975

@Test func theTaxesViewShowsFederalOntarioAndOASRecoveryEachYear() {
    let year = run(pensionPlan()).years.first { $0.year == 2027 }!

    let lines = year.taxLines(for: nil)
    #expect(lines.map(\.kind) == [.federal, .provincial, .capitalGains, .oasRecovery])
    expectCents(lines[0].amount, 2 * federalOn60k)
    expectCents(lines[1].amount, 2 * ontarioOn60k)
    #expect(lines[2].amount == 0)
    #expect(lines[3].amount == 0)
    let spouses = year.taxLines(for: "Spouse")
    expectCents(spouses[0].amount, federalOn60k)
    expectCents(spouses[1].amount, ontarioOn60k)
}

/// Alex (born 1951) at 76 with 160,000 of Workplace Pension repays part of his OAS; Spouse has no OAS.
@Test func oasRecoveryShowsAsItsOwnLineAndCountsClawbackYears() {
    let alex = Spouse(name: "Alex", birthDate: CalendarDate(1951, 1, 1), retirementDate: CalendarDate(2016, 1, 1),
                     planEndAge: 80, oasResidenceYears: 40,
                     workplacePension: WorkplacePension(yearlyAmount: 160_000, startAge: 60))
    let spouse = Spouse(name: "Spouse", birthDate: CalendarDate(1951, 1, 1), retirementDate: CalendarDate(2016, 1, 1),
                        planEndAge: 80, oasResidenceYears: 0,
                        workplacePension: WorkplacePension(yearlyAmount: 160_000, startAge: 60))
    let projection = run(Plan(startYear: 2026, spouses: [alex, spouse], accounts: [], inflationRate: 0))
    let year = projection.years.first { $0.year == 2027 }!

    let recovery = year.taxLines(for: "Alex").first { $0.kind == .oasRecovery }!.amount
    expectCents(recovery, year.taxes[0].tax.oasRecovery)
    #expect(recovery > 0)
    // 2027 to 2031, when both reach 80.
    #expect(projection.lifetimeTotals(for: nil).yearsWithOASClawback == 5)
    #expect(projection.lifetimeTotals(for: "Spouse").yearsWithOASClawback == 0)
}

@Test func everyTaxLineAddsUpToTheTotal() {
    for year in run(lifetimePlan()).years {
        for spouse in year.taxes {
            expectCents(spouse.tax.lines.reduce(0) { $0 + $1.amount }, spouse.tax.total)
        }
    }
}

@Test func lifetimeTotalsAddUpEveryYearOfTheProjection() {
    let projection = run(pensionPlan())
    // 2027 to 2055 (both reach 95): 29 years of income; the Snapshot year has none.
    let totals = projection.lifetimeTotals(for: nil)
    expectCents(totals.tax, 29 * 2 * (federalOn60k + ontarioOn60k))
    #expect(totals.oas == 0)
    expectCents(totals.spending, 29 * 10_000)
    #expect(totals.yearsWithOASClawback == 0)
    expectCents(projection.lifetimeTotals(for: "Alex").tax, 29 * (federalOn60k + ontarioOn60k))

    // Alex's CPP of 12,000 from 2027 until Spouse reaches 95 in 2055.
    let cpp = run(retiredPlan(target: 20_000))
    expectCents(cpp.lifetimeTotals(for: nil).cpp, 29 * 12_000)
    expectCents(cpp.lifetimeTotals(for: "Alex").cpp, 29 * 12_000)
    #expect(cpp.lifetimeTotals(for: "Spouse").cpp == 0)
}

// MARK: - Phases shaded on the yearly charts

@Test func chartPhasesRunFromSavingThroughTheBridgeAndBenefitsToRRIFYears() {
    // Both stop working on 1 January 2028. Alex (born June 1966) starts CPP and OAS at 65 in July 2031
    // and turns 72 in 2038; Spouse (born 1968) reaches 95 in 2063.
    let plan = Plan(
        startYear: 2026,
        spouses: [
            Spouse(name: "Alex", birthDate: CalendarDate(1966, 6, 10), retirementDate: CalendarDate(2028, 1, 1),
                   cppEstimate: 12_000),
            Spouse(name: "Spouse", birthDate: CalendarDate(1968, 3, 1), retirementDate: CalendarDate(2028, 1, 1)),
        ],
        accounts: [Account(name: "Alex RRSP", owner: "Alex", type: .rrsp, balance: 500_000, expectedReturn: 0)],
        inflationRate: 0
    )
    let phases = run(plan).phases(for: plan)

    #expect(phases == [
        ChartPhase(kind: .saving, years: 2026...2027),
        ChartPhase(kind: .bridge, years: 2028...2030),
        ChartPhase(kind: .benefits, years: 2031...2037),
        ChartPhase(kind: .rrif, years: 2038...2063),
    ])
    #expect(phases.map(\.label) == ["Saving", "Bridge to benefits", "Benefits start", "RRIF years"])
}

@Test func aSpouseStillWorkingKeepsTheYearInSaving() {
    // Alex retires in 2028; Spouse works until 1 April 2030, so 2030 still has three months of saving.
    let plan = Plan(
        startYear: 2026,
        spouses: [
            Spouse(name: "Alex", birthDate: CalendarDate(1966, 6, 10), retirementDate: CalendarDate(2028, 1, 1)),
            Spouse(name: "Spouse", birthDate: CalendarDate(1968, 3, 1), retirementDate: CalendarDate(2030, 4, 1)),
        ],
        accounts: [],
        inflationRate: 0
    )
    #expect(run(plan).phases(for: plan).first == ChartPhase(kind: .saving, years: 2026...2030))
}

@Test func spendingBandsFollowTheSpendingPhasesAndSkipUncoveredYears() {
    // Alex (born 1966) is 62 in 2028: Go-go covers 2028 to 2035, No-go starts in 2036; 2026 and 2027 have no phase.
    var plan = Plan(
        startYear: 2026,
        spouses: [Spouse(name: "Alex", birthDate: CalendarDate(1966, 6, 10), retirementDate: CalendarDate(2028, 1, 1))],
        accounts: [],
        inflationRate: 0
    )
    plan.spendingPhases = [
        SpendingPhase(name: "Go-go", fromAge: 62, toAge: 69, yearlyTarget: 0),
        SpendingPhase(name: "No-go", fromAge: 70, toAge: 95, yearlyTarget: 0),
    ]
    let bands = run(plan).spendingBands(for: plan)

    #expect(bands.first == ChartPhase(name: "Go-go", years: 2028...2035))
    #expect(bands.dropFirst().first?.years.lowerBound == 2036)
    #expect(bands.map(\.label) == ["Go-go", "No-go"])
}

// MARK: - Year Detail stepping

@Test func theYearDetailStepsYearByYearAndStopsAtTheEnds() {
    let projection = run(pensionPlan()) // 2026 to 2055
    #expect(projection.year(2030, steppedBy: 1) == 2031)
    #expect(projection.year(2030, steppedBy: -1) == 2029)
    #expect(projection.year(2026, steppedBy: -1) == 2026)
    #expect(projection.year(2055, steppedBy: 1) == 2055)
}
