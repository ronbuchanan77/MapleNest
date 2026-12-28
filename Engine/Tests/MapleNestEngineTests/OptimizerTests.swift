import Testing
import MapleNestEngine

// The optimizer: the family of candidate Withdrawal Strategies and how each Optimization Goal ranks them.
// Plans are tiny (a few years, one Spouse with money) so each case can be checked by hand and runs fast.
// Inflation is zero; returns are zero unless a test says otherwise.

/// Alex, 70 in 2026, retired. Plan ends at `endAge`, so the Projection runs 2026 to 1956 + endAge.
private func alex(endAge: Int = 73) -> Spouse {
    Spouse(name: "Alex", birthDate: CalendarDate(1956, 1, 10), retirementDate: CalendarDate(2020, 1, 1),
           planEndAge: endAge, oasResidenceYears: 0)
}

/// Spouse, also retired, ends the plan the same year as Alex.
private func spouse(endAge: Int = 73) -> Spouse {
    Spouse(name: "Spouse", birthDate: CalendarDate(1956, 3, 1), retirementDate: CalendarDate(2020, 1, 1),
           planEndAge: endAge, oasResidenceYears: 0)
}

private func account(_ name: String, _ type: AccountType, _ balance: Double, owner: String = "Alex",
                     return rate: Double = 0) -> Account {
    Account(name: name, owner: owner, type: type, balance: balance, expectedReturn: rate)
}

private func plan(accounts: [Account], spending: Double, endAge: Int = 73) -> Plan {
    Plan(startYear: 2026, spouses: [alex(endAge: endAge), spouse(endAge: endAge)], accounts: accounts,
         inflationRate: 0,
         spendingPhases: [SpendingPhase(name: "Retirement", fromAge: 60, toAge: 110, yearlyTarget: spending)])
}

private func withdrawn(_ projection: Projection, _ year: Int, from name: String) -> Double {
    projection.years.first { $0.year == year }!.withdrawals.first { $0.accountName == name }?.amount ?? 0
}

private func expectCents(_ actual: Double, _ expected: Double, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(abs(actual - expected) < 0.01, "\(actual) is not \(expected)", sourceLocation: sourceLocation)
}

// MARK: - The candidate Withdrawal Strategies

@Test func registeredFirstDrawsTheRRSPBeforeNonRegisteredMoney() {
    let p = plan(accounts: [account("Cash", .nonRegistered, 100_000), account("RRSP", .rrsp, 100_000)],
                 spending: 10_000)
    let projection = project(p, rules: .rules2026, strategy: .registeredFirst)

    // $10,000 from the RRSP is under Alex's basic personal amount, so no tax and no gross-up.
    expectCents(withdrawn(projection, 2027, from: "RRSP"), 10_000)
    #expect(withdrawn(projection, 2027, from: "Cash") == 0)
    #expect(projection.strategy == .registeredFirst)
}

@Test func aMeltdownDrawsRRSPsUpToTheTopOfTheBracketAndSavesWhatIsNotSpent() {
    let p = plan(accounts: [account("RRSP", .rrsp, 200_000), account("Cash", .nonRegistered, 0)], spending: 10_000)
    let projection = project(p, rules: .rules2026, strategy: .meltdown(bracket: 1))

    // The second federal bracket starts at $58,523 (2026 rules, no inflation), well above $10,000 of spending.
    expectCents(withdrawn(projection, 2027, from: "RRSP"), 58_523)
    let year = projection.years.first { $0.year == 2027 }!
    #expect(year.surplus > 40_000)
    #expect(year.balances.first { $0.accountName == "Cash" }!.amount == year.surplus)
}

@Test func eveningDrawsFromTheSpouseWithLessTaxableIncome() {
    var p = plan(accounts: [account("Alex RRSP", .rrsp, 100_000),
                            account("Spouse RRSP", .rrsp, 100_000, owner: "Spouse")], spending: 35_000)
    p.spouses[0].workplacePension = WorkplacePension(yearlyAmount: 30_000, startAge: 60, indexed: false)

    let even = project(p, rules: .rules2026, strategy: .equalizeSpouses)
    // Alex already has $30,000 of pension, so the top-up comes from the Spouse's RRSP.
    #expect(withdrawn(even, 2027, from: "Alex RRSP") == 0)
    #expect(withdrawn(even, 2027, from: "Spouse RRSP") > 5_000)

    // RRSP and RRIF first takes Alex's RRSP, first in plan order.
    let first = project(p, rules: .rules2026, strategy: .registeredFirst)
    #expect(withdrawn(first, 2027, from: "Spouse RRSP") == 0)
}

// MARK: - Each Optimization Goal ranks the candidates

/// Alex has a $200,000 RRSP growing at 10% and $200,000 of cash (no gain) at 0%, and spends $20,000 a
/// year from 2027 to 2030.
private func growingRRSPPlan() -> Plan {
    plan(accounts: [account("RRSP", .rrsp, 200_000, return: 0.10), account("Cash", .nonRegistered, 200_000)],
         spending: 20_000, endAge: 74)
}

@Test func theLargestEstateGoalMeltsTheRRSPDownWhenThatLeavesTheMostAfterTax() {
    let p = growingRRSPPlan()
    let chosen = project(p, rules: .rules2026, goal: .largestEstate)
    let cashFirst = project(p, rules: .rules2026, strategy: .nonRegisteredFirst)

    // Spending from cash first leaves the RRSP to grow to about $293,000, all of it income on the final
    // return, mostly taxed at 43% and more. Drawing it down evenly each year pays about 20% instead, so
    // more is left even after giving up some of the RRSP's growth.
    #expect(chosen.strategy == .steadyIncome(28_000))
    #expect(chosen.afterTaxEstate > cashFirst.afterTaxEstate + 40_000)
    // The chosen Projection carries its Funded Percent like any other.
    #expect(chosen.fundedPercent != nil)
}

@Test func theHighestSpendingGoalPicksTheStrategyThatSupportsTheMostSpending() {
    let p = growingRRSPPlan()
    let chosen = project(p, rules: .rules2026, goal: .highestSpending)
    let meltdown = project(p, rules: .rules2026, strategy: .meltdown(bracket: 1))

    // The goal ranks every candidate by the most it can spend, and picks the one that spends the most.
    for strategy in WithdrawalStrategy.candidates(for: p) {
        let other = project(p, rules: .rules2026, strategy: strategy)
        #expect(chosen.fundedPercent! >= other.fundedPercent! - 0.0005, "\(strategy.name) spends more")
    }
    #expect(chosen.fundedPercent! >= meltdown.fundedPercent! - 0.0005)
}

@Test func theHighestSpendingGoalSpendsTheMostThePlanSupports() {
    let p = growingRRSPPlan()
    let planned = project(p, rules: .rules2026, goal: .largestEstate)
    let most = project(p, rules: .rules2026, goal: .highestSpending)

    #expect(planned.spendingScale == 1)
    #expect(planned.years.first { $0.year == 2027 }!.target == 20_000)
    // Spending rises to the Funded Percent, still a share of the plan's own $20,000, and stays funded.
    #expect(most.spendingScale == most.fundedPercent!)
    #expect(most.spendingScale > 1.5)
    #expect(abs(most.years.first { $0.year == 2027 }!.target - 20_000 * most.spendingScale) < 0.01)
    #expect(abs(most.spendingPaid(in: p.spendingPhases[0])! - 20_000 * most.spendingScale) < 0.01)
    #expect(most.moneyLasts)
    #expect(most.afterTaxEstate < planned.afterTaxEstate / 20)
    let compared = optimize(p, rules: .rules2026)
    #expect(compared.result(for: .highestSpending) == most)
    #expect(compared.result(for: .largestEstate) == planned)

    // The Stress Test runs at the raised spending, so it succeeds less often.
    func successRate(_ projection: Projection) -> Double {
        stressTest(p, rules: .rules2026, strategy: projection.strategy, spendingScale: projection.spendingScale,
                   runs: 200).successRate!
    }
    #expect(successRate(most) < successRate(planned))
}

@Test func theHighestSpendingGoalNeverLowersSpendingThatFallsShort() {
    var p = growingRRSPPlan()
    p.spendingPhases[0].yearlyTarget = 300_000
    let most = project(p, rules: .rules2026, goal: .highestSpending)
    #expect(most.fundedPercent! < 1)
    #expect(most.spendingScale == 1)
    #expect(most.totalShortfall > 0)
}

@Test func theHighestSpendingGoalStillLeavesTheLegacyTarget() {
    var p = growingRRSPPlan()
    let free = project(p, rules: .rules2026, goal: .highestSpending)
    p.legacyTarget = 100_000
    let most = project(p, rules: .rules2026, goal: .highestSpending)
    #expect(most.legacyTargetMet == true)
    #expect(most.spendingScale > 1)
    #expect(most.spendingScale < free.spendingScale)
    #expect(most.valued(in: .today).afterTaxEstate < 102_000)

    // A target the planned spending already misses leaves spending as planned.
    p.legacyTarget = 5_000_000
    #expect(project(p, rules: .rules2026, goal: .highestSpending).spendingScale == 1)
}

@Test func theLeastLifetimeTaxGoalCanLeaveLessThanTheLargestEstateGoal() {
    // A $100,000 RRSP growing at 15%, a $100,000 TFSA at 0%, an empty non-registered account, $20,000
    // a year of spending from 2027 to 2030.
    let p = plan(accounts: [account("RRSP", .rrsp, 100_000, return: 0.15), account("TFSA", .tfsa, 100_000),
                            account("Cash", .nonRegistered, 0)],
                 spending: 20_000, endAge: 74)
    let results = optimize(p, rules: .rules2026)
    let leastTax = results.best(for: .leastLifetimeTax)
    let largestEstate = results.best(for: .largestEstate)

    // Drawing the RRSP a little faster empties it before any of it is taxed, but moves it into 0% cash
    // sooner: no tax, smaller estate. A slightly lower income keeps more of the RRSP's 15%.
    #expect(leastTax.strategy == .steadyIncome(20_000))
    #expect(largestEstate.strategy == .steadyIncome(17_000))
    #expect(leastTax.lifetimeTaxWithFinalReturn < largestEstate.lifetimeTaxWithFinalReturn - 200)
    #expect(leastTax.afterTaxEstate < largestEstate.afterTaxEstate - 5_000)
    // Every candidate is there to show side by side, each with its Funded Percent.
    #expect(results.projections.map(\.strategy) == WithdrawalStrategy.family)
    for goal in OptimizationGoal.allCases {
        #expect(results.candidates(for: goal).map(\.strategy).dropLast() == WithdrawalStrategy.family[...])
    }
    #expect(results.projections.allSatisfy { $0.fundedPercent != nil })
}

@Test func evenOutTaxableIncomeIsTheBestFixedStrategyWhenOneSpouseHasMostOfTheRRSPs() {
    // Alex has $400,000 in his RRSP, the Spouse $50,000; $40,000 a year of spending from 2027 to 2029.
    // Both are 60, too young to split RRSP income as pension income.
    var p = plan(accounts: [account("Alex RRSP", .rrsp, 400_000),
                            account("Spouse RRSP", .rrsp, 50_000, owner: "Spouse")],
                 spending: 40_000, endAge: 73)
    for i in p.spouses.indices {
        p.spouses[i].birthDate = CalendarDate(1966, 1, 10)
        p.spouses[i].planEndAge = 63
    }
    // The Spouse dies a year before Alex, so what is left is all on Alex's final return. Dying together, the
    // Spouse's $50,000 would have a cheap return of its own, and drawing Alex's RRSP first would win.
    p.spouses[1].planEndAge = 62
    let results = optimize(p, rules: .rules2026)

    // Drawing the Spouse's RRSP alongside Alex's uses two sets of low brackets instead of one.
    let fixed = results.projections.max { $0.afterTaxEstate < $1.afterTaxEstate }!
    #expect(fixed.strategy == .equalizeSpouses)
    // With no non-registered account a meltdown's savings would have nowhere to go, so none is tried.
    #expect(results.projections.map(\.strategy) == [.nonRegisteredFirst, .registeredFirst, .equalizeSpouses])
}

// MARK: - Explaining identical results (issue #64)

/// A couple about to retire with registered, TFSA and Non-registered money, most of the RRSPs Alex's.
private func fundedCouple(accounts: [Account]? = nil) -> Plan {
    let born = CalendarDate(1966, 4, 1), retires = CalendarDate(2028, 1, 1)
    return Plan(
        startYear: 2026,
        spouses: ["Alex", "Spouse"].map {
            Spouse(name: $0, birthDate: born, retirementDate: retires, planEndAge: 92, oasResidenceYears: 40)
        },
        accounts: accounts ?? [
            account("Alex RRSP", .rrsp, 800_000, return: 0.05),
            account("Spouse RRSP", .rrsp, 100_000, owner: "Spouse", return: 0.05),
            account("Alex TFSA", .tfsa, 120_000, return: 0.05),
            account("Spouse TFSA", .tfsa, 120_000, owner: "Spouse", return: 0.05),
            account("Cash", .nonRegistered, 250_000, return: 0.05),
        ],
        inflationRate: 0.02,
        spendingPhases: [SpendingPhase(name: "Retirement", fromAge: 60, toAge: 110, yearlyTarget: 80_000)])
}

@Test func whenOneStrategyWinsEveryGoalTheResultsSayWhy() {
    // A small RRSP that fits under the tax-free amounts, and cash. Any strategy that empties the RRSP
    // before the final return pays no tax, so the first of them wins every goal.
    let p = plan(accounts: [account("RRSP", .rrsp, 30_000), account("Cash", .nonRegistered, 200_000)],
                 spending: 20_000, endAge: 74)
    let optimization = optimize(p, rules: .rules2026)
    let winner = optimization.best(for: .largestEstate)

    // The three goal results are identical, although the candidates are not.
    for goal in OptimizationGoal.allCases { #expect(optimization.best(for: goal) == winner) }
    #expect(Set(optimization.projections.map { $0.afterTaxEstate.rounded() }).count > 1)
    #expect(optimization.sameResultsNote(for: p) == "\(winner.strategy.name) is best for all three goals.")
}

@Test func whenThereIsNothingToChooseTheResultsSayEveryStrategyIsTheSame() {
    let p = fundedCouple(accounts: [account("Alex TFSA", .tfsa, 500_000, return: 0.05)])
    let note = optimize(p, rules: .rules2026).sameResultsNote(for: p)

    #expect(note?.hasPrefix("Every strategy gives the same results") == true)
}
