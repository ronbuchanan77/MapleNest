import Testing
import MapleNestEngine

/// A couple with every kind of money movement: savings with reinvested refunds, a One-time Event in
/// and one out, RRIF minimums, a LIRA that becomes a LIF, withdrawals and a surplus saved back.
private func busyPlan() -> Plan {
    var alex = Spouse(name: "Alex", birthDate: CalendarDate(1962, 3, 1), retirementDate: CalendarDate(2028, 3, 1),
                      planEndAge: 90, cppEstimate: 12_000, cppStartAge: 65, oasStartAge: 65)
    alex.workplacePension = WorkplacePension(yearlyAmount: 20_000, startAge: 65, indexed: true)
    let sam = Spouse(name: "Sam", birthDate: CalendarDate(1965, 8, 1), retirementDate: CalendarDate(2030, 1, 1),
                     planEndAge: 88, cppEstimate: 9_000, cppStartAge: 67, oasStartAge: 67)
    var plan = Plan(
        startYear: 2026,
        spouses: [alex, sam],
        accounts: [
            Account(name: "Alex RRSP", owner: "Alex", type: .rrsp, balance: 400_000, expectedReturn: 0.05),
            Account(name: "Sam RRSP", owner: "Sam", type: .rrsp, balance: 250_000, expectedReturn: 0.055),
            Account(name: "Alex TFSA", owner: "Alex", type: .tfsa, balance: 90_000, expectedReturn: 0.045),
            Account(name: "Sam LIRA", owner: "Sam", type: .lira, balance: 120_000, expectedReturn: 0.05),
            Account(name: "Joint cash", owner: "Alex", type: .nonRegistered, balance: 60_000, expectedReturn: 0.04,
                    costBase: 40_000),
        ],
        inflationRate: 0.02,
        recurringContributions: [RecurringContribution(name: "Sam saves", amount: 1_000, frequency: .monthly, spouse: "Sam")],
        oneTimeEvents: [
            OneTimeEvent(name: "Inheritance", date: CalendarDate(2029, 6, 1), amount: 150_000, direction: .moneyIn),
            OneTimeEvent(name: "Roof", date: CalendarDate(2031, 5, 1), amount: 30_000, direction: .moneyOut,
                         account: "Joint cash"),
        ],
        spendingPhases: [SpendingPhase(name: "Go-go", fromAge: 60, toAge: 90, yearlyTarget: 70_000)]
    )
    plan.contributionRoom = [
        ContributionRoom(spouse: "Alex", rrspDeductionLimit: 5_000, tfsaRoom: 7_000),
        ContributionRoom(spouse: "Sam", rrspDeductionLimit: 20_000, tfsaRoom: 7_000, newRRSPRoomPerYear: 15_000,
                         marginalRate: 0.3),
    ]
    return plan
}

/// The money movements of each year, by Account, are all a balance ever does besides growing:
/// the Snapshot year is the Snapshot plus its flows, every later year is last year's balance grown
/// at the Account's Expected Return plus that year's flows.
@Test func everyBalanceIsLastYearsGrownPlusTheYearsAccountFlows() {
    let plan = busyPlan()
    for strategy in WithdrawalStrategy.candidates(for: plan) {
        let years = project(plan, rules: .rules2026, strategy: strategy).years
        for (y, year) in years.enumerated() {
            for (i, account) in plan.accounts.enumerated() {
                let flows = year.accountFlows.filter { $0.accountName == account.name }.reduce(0) { $0 + $1.amount }
                let opening = y == 0 ? account.balance : years[y - 1].balances[i].amount * (1 + account.expectedReturn)
                let closing = year.balances[i].amount
                #expect(abs(opening + flows - closing) < 0.000_001 * max(1, closing),
                        "\(strategy.name) \(year.year) \(account.name): \(opening) + \(flows) ≠ \(closing)")
            }
        }
    }
}

/// Each flow says what it is, and the withdrawals and deposits match the year's other figures.
@Test func accountFlowsAgreeWithTheYearsWithdrawalsAndSavings() {
    let plan = busyPlan()
    var kinds: Set<AccountFlow.Kind> = []
    for strategy in WithdrawalStrategy.candidates(for: plan) {
        for year in project(plan, rules: .rules2026, strategy: strategy).years {
            kinds.formUnion(year.accountFlows.map(\.kind))
            let drawn = year.accountFlows.filter { [.withdrawal, .minimumWithdrawal].contains($0.kind) }.reduce(0) { $0 - $1.amount }
            #expect(abs(drawn - year.withdrawals.reduce(0) { $0 + $1.amount }) < 0.000_1, "\(year.year)")
            let minimums = year.accountFlows.filter { $0.kind == .minimumWithdrawal }.reduce(0) { $0 - $1.amount }
            #expect(abs(minimums - year.withdrawals.reduce(0) { $0 + $1.minimum }) < 0.000_1, "\(year.year)")
            let saved = year.accountFlows.filter { [.contribution, .taxRefund].contains($0.kind) }.reduce(0) { $0 + $1.amount }
            #expect(abs(saved - year.contributions) < 0.000_1, "\(year.year)")
            for flow in year.accountFlows {
                #expect(flow.date.year == year.year)
                #expect(flow.amount != 0)
            }
        }
    }
    #expect(kinds.isSuperset(of: [.contribution, .taxRefund, .oneTimeEventIn, .oneTimeEventOut, .minimumWithdrawal,
                                  .withdrawal, .surplusSaved]))
}

/// Today's dollars deflate the flows like every other amount.
@Test func accountFlowsAreDeflatedInTodaysDollars() {
    let projection = project(busyPlan(), rules: .rules2026, goal: .largestEstate)
    let today = projection.valued(in: .today)
    let year = 5
    let factor = 1.02 * 1.02 * 1.02 * 1.02 * 1.02
    for (nominal, real) in zip(projection.years[year].accountFlows, today.years[year].accountFlows) {
        #expect(abs(nominal.amount / factor - real.amount) < 0.000_1)
    }
}
