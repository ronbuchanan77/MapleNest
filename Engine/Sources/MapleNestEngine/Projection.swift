import Foundation

/// The year-by-year forecast from the Snapshot year until both Spouses reach their Plan End Age.
public struct Projection: Sendable, Equatable {
    public var years: [ProjectionYear]
    /// The plan's Inflation Rate, kept so the Projection can be read in today's dollars.
    public var inflationRate: Double
    /// The most spending the plan supports as a share of the spending planned: the largest factor every
    /// Spending Phase target can be multiplied by with no Shortfall in any year. Nil without Spending Phases.
    public var fundedPercent: Double?
    /// The tax on the final return, on registered money left at the end of the plan, in the dollars
    /// of the last year (Estate.swift).
    public var estateTax: Double = 0
    /// The plan's Legacy Target in the dollars of the last year, or nil without one.
    public var legacyTarget: Double?
    /// The Withdrawal Strategy every year's withdrawals follow.
    public var strategy: WithdrawalStrategy = .nonRegisteredFirst
    /// What every year's spending is multiplied by: above 1 only when the highest-spending goal raises
    /// it past the plan's own targets (Optimizer.swift). `fundedPercent` stays a share of those targets.
    public var spendingScale: Double = 1

    /// The Projection in today's or future (nominal) dollars. A view setting, not an engine input.
    public func valued(in dollars: Dollars) -> Projection {
        guard dollars == .today, let startYear = years.first?.year else { return self }
        var copy = self
        for i in copy.years.indices {
            let factor = pow(1 + inflationRate, Double(copy.years[i].year - startYear))
            for j in copy.years[i].balances.indices {
                copy.years[i].balances[j].amount /= factor
                copy.years[i].balances[j].contributed /= factor
                copy.years[i].balances[j].costBase? /= factor
            }
            copy.years[i].contributions /= factor
            copy.years[i].oneTimeEvents /= factor
            copy.years[i].unplaced /= factor
            copy.years[i].homeValue /= factor
            copy.years[i].mortgageBalance /= factor
            copy.years[i].mortgagePayments /= factor
            for j in copy.years[i].taxes.indices {
                copy.years[i].taxes[j] = copy.years[i].taxes[j].scaled(by: 1 / factor)
            }
            copy.years[i].scaleIncome(by: 1 / factor)
        }
        if let last = years.last {
            let factor = pow(1 + inflationRate, Double(last.year - startYear))
            copy.estateTax /= factor
            copy.legacyTarget = legacyTarget.map { $0 / factor }
        }
        return copy
    }
}

/// Whether amounts are shown in today's dollars or in the nominal dollars of each future year.
public enum Dollars: String, Sendable, CaseIterable {
    case today
    case future
}

public struct ProjectionYear: Sendable, Equatable, Identifiable {
    public var year: Int
    /// Each Spouse's age in this year, in the plan's Spouse order.
    public var ages: [Int]
    /// Account balances in this year, in nominal (future) dollars.
    public var balances: [AccountBalance]
    /// Each Spouse's taxable income and tax in this year, in the plan's Spouse order.
    public var taxes: [SpouseTax]
    /// Recurring Contributions saved during this year.
    public var contributions: Double = 0
    /// One-time Events in this year, net: money in minus money out.
    public var oneTimeEvents: Double = 0
    /// Each Spouse's CPP, OAS and Workplace Pension, in the plan's Spouse order.
    public var benefits: [SpouseBenefits] = []
    /// Withdrawals the Withdrawal Strategy made from each Account this year.
    public var withdrawals: [AccountWithdrawal] = []
    /// The Spending Phase covering the Reference Spouse's age this year, if any.
    public var spendingPhase: String?
    /// The Spending Goals landing this year, after tax. Part of `target`.
    public var spendingGoals: Double = 0
    /// The after-tax spending target for this year: the Spending Phase plus any Spending Goals. Zero
    /// before the Reference Spouse retires.
    public var target: Double = 0
    /// Benefits and withdrawals less tax, for both Spouses.
    public var afterTaxIncome: Double = 0
    /// How far after-tax income falls short of the target. Never hidden by lowering the target.
    public var shortfall: Double = 0
    /// After-tax income above the target, saved back into an Account.
    public var surplus: Double = 0
    /// Savings and incoming One-time Events that did not fit in any Contribution Room because the
    /// plan has no Non-registered or Cash Account. Not in any balance.
    public var unplaced: Double = 0
    /// Money in by source against money out, and what was saved.
    public var cashFlow = CashFlow()
    /// What the Home is worth at the end of this year. Zero without one.
    public var homeValue: Double = 0
    /// What is still owed on the Mortgage at the end of this year. Zero without one.
    public var mortgageBalance: Double = 0
    /// Mortgage payments made during this year.
    public var mortgagePayments: Double = 0
    /// Every movement of money into or out of an Account this year, signed for the Account. With
    /// growth they are all a balance does: see `AccountFlow`.
    public var accountFlows: [AccountFlow] = []

    public var id: Int { year }
    /// Every Account plus the Home, less the Mortgage.
    public var netWorth: Double { accountsTotal + homeValue - mortgageBalance }
    /// Every Account's balance added up.
    public var accountsTotal: Double { balances.reduce(0) { $0 + $1.amount } }
    /// Whether every Account is empty, to the dollar, but there is still a Home.
    public var hasOnlyHome: Bool { homeValue > 0 && accountsTotal < 1 }
    /// Whether this year's target is met in full.
    public var isFunded: Bool { shortfall == 0 }

    mutating func scaleIncome(by factor: Double) {
        benefits = benefits.map { $0.scaled(by: factor) }
        for j in withdrawals.indices {
            withdrawals[j].amount *= factor
            withdrawals[j].capitalGain *= factor
            withdrawals[j].minimum *= factor
        }
        for j in accountFlows.indices { accountFlows[j].amount *= factor }
        spendingGoals *= factor
        target *= factor
        afterTaxIncome *= factor
        shortfall *= factor
        surplus *= factor
        cashFlow = cashFlow.scaled(by: factor)
    }
}

/// Money moving into (positive) or out of (negative) one Account in one year. Flows land after the
/// year's growth, so they earn nothing in the year they land: the Snapshot year's balance is the
/// Snapshot plus its flows, and every later balance is last year's grown at the Account's Expected
/// Return plus that year's flows. Converting an RRSP to a RRIF or a LIRA to a LIF moves no money.
public struct AccountFlow: Sendable, Equatable {
    public enum Kind: String, Sendable, CaseIterable {
        /// A Recurring Contribution placed by the Allocation.
        case contribution
        /// An RRSP or FHSA tax refund reinvested from a Marginal Rate.
        case taxRefund
        /// An incoming One-time Event (or the Home equity a downsizing releases).
        case oneTimeEventIn
        /// An outgoing One-time Event.
        case oneTimeEventOut
        /// The required minimum from a RRIF or LIF.
        case minimumWithdrawal
        /// Money the Withdrawal Strategy drew beyond any minimum.
        case withdrawal
        /// After-tax income above the year's target, saved back through the Allocation.
        case surplusSaved
    }

    public var accountName: String
    public var owner: String
    /// The Account Type during this year, after any conversion at its start.
    public var type: AccountType
    public var kind: Kind
    /// The Recurring Contribution or One-time Event behind the flow, or the kind of flow.
    public var label: String
    /// When the engine dates the money: 1 January for savings and refunds, the event's date for
    /// One-time Events, 31 December for withdrawals and surplus.
    public var date: CalendarDate
    public var amount: Double
}

/// One Spouse's taxable income and the federal and provincial tax on it, for one year.
public struct SpouseTax: Sendable, Equatable {
    public var spouseName: String
    /// Income taxed to this Spouse after pension splitting and Spousal RRSP attribution, before the
    /// OAS recovery tax is deducted.
    public var taxableIncome: Double
    /// Federal and provincial tax and the OAS recovery tax.
    public var tax: TaxBreakdown
    /// Eligible pension income received from the other Spouse (positive) or allocated to them (negative).
    public var pensionSplit: Double = 0
    /// Withdrawals from the other Spouse's Spousal RRSP taxed to this Spouse as the contributor.
    public var attributedIncome: Double = 0

    func scaled(by factor: Double) -> SpouseTax {
        SpouseTax(spouseName: spouseName, taxableIncome: taxableIncome * factor, tax: tax.scaled(by: factor),
                  pensionSplit: pensionSplit * factor, attributedIncome: attributedIncome * factor)
    }
}

public struct AccountBalance: Sendable, Equatable {
    public var accountName: String
    /// The name of the Spouse who owns the Account.
    public var owner: String
    public var type: AccountType
    public var amount: Double
    /// Recurring Contributions, reinvested refunds and incoming One-time Events placed in this
    /// Account during this year by the Allocation.
    public var contributed: Double = 0
    /// For a Non-registered Account, the Cost Base of `amount` at the end of the year; nil for other types.
    public var costBase: Double?

    /// Adds money placed in the Account; new money in a Non-registered Account adds to its Cost Base.
    mutating func deposit(_ part: Double) {
        amount += part
        costBase? += part
    }

    /// Takes money out, returning the capital gain realized: the withdrawn share of the gain in a
    /// Non-registered Account (average cost), zero for other types.
    @discardableResult
    mutating func take(_ part: Double) -> Double {
        var gain = 0.0
        if let cost = costBase {
            let costShare = amount > 0 ? min(1, max(0, cost / amount)) : 1
            costBase = max(0, cost - part * costShare)
            gain = part * (1 - costShare)
        }
        amount -= part
        return gain
    }

    /// The share of a withdrawal that is capital gain: zero for every type but Non-registered.
    var gainShare: Double {
        guard let cost = costBase, amount > 0 else { return 0 }
        return max(0, 1 - cost / amount)
    }
}

/// The engine's one seam: plan inputs and a rules file in, a Projection out.
///
/// The first year shows the Snapshot. Each later year grows the previous balances at their Expected
/// Returns, then adds that year's Recurring Contributions and One-time Events at year end, placed by
/// the Allocation within Contribution Room, then, from the First Spending Year on (`Plan.firstSpendingYear`),
/// that year's retirement income: benefits, the Withdrawal Strategy's withdrawals and tax, against the
/// Spending Phase target (RetirementIncome.swift). Years before it have no withdrawals, benefits or tax.
/// A surplus is saved through the Allocation. One-time Events dated in the Snapshot year show in the
/// first year.
///
/// The Withdrawal Strategy is the candidate that best meets `goal` (Optimizer.swift); the Projection
/// says which in `strategy`.
public func project(_ plan: Plan, rules: Rules, goal: OptimizationGoal) -> Projection {
    let context = Optimizer.Context(plan, rules: rules)
    return Optimizer.meeting(goal, Optimizer.project(context, goal: goal), context)
}

/// The Projection with one fixed Withdrawal Strategy instead of the optimizer's choice.
public func project(_ plan: Plan, rules: Rules, strategy: WithdrawalStrategy) -> Projection {
    Optimizer.evaluate(Optimizer.Context(plan, rules: rules), strategy: strategy, withFundedPercent: true)
}

/// Every year of the Projection with each Spending Phase target multiplied by `spendingScale`.
/// `yearRules` holds `rules` indexed to each year, from the Snapshot year on. `returns`, when given,
/// replaces each Account's Expected Return: `returns[y][i]` is Account `i`'s return in the year `y`
/// years after the Snapshot year (the Stress Test).
func projectYears(_ plan: Plan, rules: Rules, yearRules: [Rules], spendingScale: Double,
                  strategy: WithdrawalStrategy, returns: [[Double]]? = nil) -> [ProjectionYear] {
    let endYear = plan.startYear + yearRules.count - 1
    var balances = plan.accounts.map {
        AccountBalance(accountName: $0.name, owner: $0.owner, type: $0.type, amount: $0.balance,
                       costBase: $0.type == .nonRegistered ? max(0, $0.costBase ?? $0.balance) : nil)
    }
    var years: [ProjectionYear] = []
    var allocation = Allocation(plan: plan, rules: rules)
    var attribution = SpousalAttribution(rules: rules)
    var mortgageBalance = plan.mortgage?.balance ?? 0
    var homeValue = plan.home?.value ?? 0
    for year in plan.startYear...endYear {
        var mortgagePayments = [Double](repeating: 0, count: 12)
        if year > plan.startYear, let mortgage = plan.mortgage {
            (mortgagePayments, mortgageBalance) = mortgage.year(from: mortgageBalance)
        }
        var contributed = 0.0
        var unplaced = 0.0
        var flow = CashFlow()
        var accountFlows: [AccountFlow] = []
        func record(_ kind: AccountFlow.Kind, _ label: String, _ amount: Double, into i: Int, on date: CalendarDate) {
            guard amount != 0 else { return }
            accountFlows.append(AccountFlow(accountName: balances[i].accountName, owner: balances[i].owner,
                                            type: balances[i].type, kind: kind, label: label, date: date, amount: amount))
        }
        for i in balances.indices { balances[i].contributed = 0 }
        func put(_ amount: Double, on date: CalendarDate, tiedTo spouse: String?, pinnedTo pinned: Int? = nil,
                 as kind: AccountFlow.Kind, label: String) {
            flow.saved += amount
            let placed = allocation.place(amount, on: date, tiedTo: spouse, pinnedTo: pinned)
            for (i, part) in placed {
                balances[i].deposit(part)
                balances[i].contributed += part
                attribution.record(part, into: plan.accounts[i], in: year, plan: plan)
                record(kind, label, part, into: i, on: date)
            }
            let total = placed.reduce(0) { $0 + $1.amount }
            contributed += total
            unplaced += amount - total
        }
        // RRIF and LIF minimums and the LIF maximum are shares of the 1 January balance.
        let opening = balances.map(\.amount)
        var newLIFs: Set<Int> = []
        if year > plan.startYear {
            newLIFs = RetirementIncome.convert(&balances, in: year, plan: plan, rules: yearRules[year - plan.startYear])
            for (i, account) in plan.accounts.enumerated() {
                balances[i].amount *= 1 + (returns?[year - plan.startYear][i] ?? account.expectedReturn)
            }
            homeValue *= 1 + (plan.home?.growthRate ?? 0)
            let refunds = allocation.startNextYear()
            for contribution in plan.recurringContributions {
                let amount = SavingYears.amount(of: contribution, in: year, plan: plan)
                guard amount > 0 else { continue }
                flow.moneyIn.append(CashFlowItem(kind: .savings, label: contribution.name, amount: amount))
                put(amount, on: CalendarDate(year, 1, 1), tiedTo: contribution.spouse, as: .contribution,
                    label: contribution.name)
            }
            for refund in refunds {
                flow.moneyIn.append(CashFlowItem(kind: .taxRefund, label: "Tax refund reinvested", owner: refund.spouse,
                                                 amount: refund.amount))
                put(refund.amount, on: CalendarDate(year, 1, 1), tiedTo: refund.spouse, as: .taxRefund,
                    label: "Tax refund reinvested")
            }
        }
        var eventsNet = 0.0
        var events = plan.oneTimeEvents.filter { $0.date.year == year }
        if let downsizing = plan.downsizingEvent(in: year, homeValue: homeValue) {
            // The equity leaves the Home and comes into the Household like any One-time Event.
            homeValue -= downsizing.amount
            events.append(downsizing)
        }
        for event in events.sorted(by: { $0.date < $1.date }) {
            let pinned = event.account.flatMap { name in plan.accounts.firstIndex { $0.name == name } }
            if event.direction == .moneyIn {
                let before = contributed
                flow.moneyIn.append(CashFlowItem(kind: .oneTimeEvent, label: event.name, amount: event.amount))
                put(event.amount, on: event.date, tiedTo: nil, pinnedTo: pinned, as: .oneTimeEventIn, label: event.name)
                // An incoming One-time Event counts as an event, not as saving.
                eventsNet += contributed - before
                contributed = before
            } else if let i = pinned ?? SavingYears.accountForMoneyOut(in: plan) {
                balances[i].take(event.amount)
                record(.oneTimeEventOut, event.name, -event.amount, into: i, on: event.date)
                allocation.withdraw(event.amount, from: i)
                eventsNet -= event.amount
                // The money comes out of an Account: in as a withdrawal, out as the event.
                flow.moneyIn.append(CashFlowItem(kind: .withdrawal, label: balances[i].accountName, owner: balances[i].owner,
                                                 accountType: balances[i].type, amount: event.amount))
                flow.moneyOut.append(CashFlowItem(kind: .oneTimeEvent, label: event.name, amount: event.amount))
            }
        }
        let ages = plan.spouses.map { $0.age(in: year) }
        guard year > plan.startYear, year >= plan.firstSpendingYear else {
            // The Snapshot year already happened in the balances, so it has no income or tax of its own.
            // Before the First Spending Year the Household only saves: MapleNest never models work income, so it
            // draws nothing, counts no benefits and works out no tax (ADR 0003).
            let taxes = plan.spouses.map { SpouseTax(spouseName: $0.name, taxableIncome: 0, tax: .zero) }
            let benefits = plan.spouses.map { SpouseBenefits(spouseName: $0.name, cpp: 0, oas: 0, workplacePension: 0) }
            years.append(ProjectionYear(year: year, ages: ages, balances: balances, taxes: taxes,
                                        contributions: contributed, oneTimeEvents: eventsNet, benefits: benefits,
                                        unplaced: unplaced, cashFlow: flow, homeValue: homeValue,
                                        mortgageBalance: mortgageBalance, mortgagePayments: mortgagePayments.reduce(0, +),
                                        accountFlows: accountFlows))
            continue
        }
        let income = RetirementIncome.year(year, plan: plan, rules: yearRules[year - plan.startYear],
                                           balances: &balances, opening: opening, newLIFs: newLIFs,
                                           lastReturns: plan.accounts.indices.map { i in
                                               returns?[max(0, year - 1 - plan.startYear)][i] ?? plan.accounts[i].expectedReturn
                                           },
                                           attribution: &attribution, spendingScale: spendingScale,
                                           mortgagePayments: mortgagePayments, strategy: strategy)
        let yearEnd = CalendarDate(year, 12, 31)
        for draw in income.draws { allocation.withdraw(draw.amount, from: draw.account) }
        for (w, draw) in zip(income.withdrawals, income.draws) {
            record(.minimumWithdrawal, "RRIF or LIF minimum", -w.minimum, into: draw.account, on: yearEnd)
            record(.withdrawal, "Withdrawal", -(w.amount - w.minimum), into: draw.account, on: yearEnd)
        }
        if income.surplus > 0 {
            // Placed like money coming in, but shown as the surplus, not as saving.
            let placed = allocation.place(income.surplus, on: yearEnd, tiedTo: nil)
            for (i, part) in placed {
                balances[i].deposit(part)
                attribution.record(part, into: plan.accounts[i], in: year, plan: plan)
                record(.surplusSaved, "Surplus saved", part, into: i, on: yearEnd)
            }
            unplaced += income.surplus - placed.reduce(0) { $0 + $1.amount }
            flow.saved += income.surplus
        }
        flow.add(income)
        years.append(ProjectionYear(
            year: year, ages: ages, balances: balances, taxes: income.taxes,
            contributions: contributed, oneTimeEvents: eventsNet,
            benefits: income.benefits, withdrawals: income.withdrawals, spendingPhase: income.spendingPhase,
            spendingGoals: income.spendingGoals, target: income.target, afterTaxIncome: income.afterTaxIncome,
            shortfall: income.shortfall, surplus: income.surplus, unplaced: unplaced, cashFlow: flow, homeValue: homeValue,
            mortgageBalance: mortgageBalance, mortgagePayments: mortgagePayments.reduce(0, +), accountFlows: accountFlows
        ))
    }
    return years
}

/// How the saving years move money into Accounts. Internal to the engine.
enum SavingYears {
    /// Dollars a Recurring Contribution saves in `year`: the Snapshot-year amount grown by its yearly
    /// increase, for the months from its start and before its end (or its Spouse's Retirement Date).
    static func amount(of contribution: RecurringContribution, in year: Int, plan: Plan) -> Double {
        guard let spouse = plan.spouse(named: contribution.spouse) else { return 0 }
        let perYear = contribution.frequency == .monthly ? contribution.amount * 12 : contribution.amount
        let grown = perYear * pow(1 + contribution.yearlyIncrease, Double(year - plan.startYear))
        let months = Self.months(of: year, before: contribution.end ?? spouse.retirementDate)
            - (contribution.start.map { Self.months(of: year, before: $0) } ?? 0)
        return grown * Double(max(0, months)) / 12
    }

    /// The months of `year` before the Spouse's Retirement Date.
    static func monthsWorked(by spouse: Spouse, in year: Int) -> Int {
        months(of: year, before: spouse.retirementDate)
    }

    /// The months of `year` before the month of `date`.
    static func months(of year: Int, before date: CalendarDate) -> Int {
        if year < date.year { return 12 }
        if year == date.year { return date.month - 1 }
        return 0
    }

    /// An unpinned One-time Event out of the Household comes from the first Non-registered Account,
    /// or else the first Cash Account, or the first Account if there is neither.
    static func accountForMoneyOut(in plan: Plan) -> Int? {
        plan.accounts.firstIndex { $0.type == .nonRegistered }
            ?? plan.accounts.firstIndex { $0.type == .cash } ?? plan.accounts.indices.first
    }
}
