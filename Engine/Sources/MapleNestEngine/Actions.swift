import Foundation

/// What to do in one calendar year to follow the plan, read from that year of the Projection.
public struct ThisYearsActions: Sendable, Equatable {
    /// The calendar year the Actions are for: the first year after the Snapshot year.
    public var year: Int
    /// Money the Allocation puts into each Account this year, in plan order. Accounts that get nothing are left out.
    public var contributions: [PlannedContribution]
    /// RRSPs and LIRAs that must become RRIFs or LIFs this year, in plan order: every RRSP whose owner
    /// turns 71, and a LIRA the plan starts paying from.
    public var conversions: [AccountConversion]
    /// What the Withdrawal Strategy draws from each Account this year, including RRIF and LIF minimums.
    public var withdrawals: [AccountWithdrawal]
    /// A preview of the first year the Reference Spouse is retired, or nil if the Projection ends first.
    public var firstRetirementYear: RetirementPreview?
}

/// The first retirement year's income mix and where it goes.
public struct RetirementPreview: Sendable, Equatable {
    public var year: Int
    /// Each Spouse's age in this year, in the plan's Spouse order.
    public var ages: [Int]
    /// Money in by source: benefits, withdrawals by Account and One-time Events. Savings from pay are left out.
    public var income: [CashFlowItem]
    /// Both Spouses' income tax.
    public var tax: Double
    /// After-tax spending: the Spending Phase, Spending Goals and the Mortgage.
    public var spending: Double
}

/// An Account that changes Account Type this year: an RRSP or Spousal RRSP to a RRIF, a LIRA to a LIF.
public struct AccountConversion: Sendable, Equatable {
    public var accountName: String
    public var owner: String
    public var from: AccountType
    public var to: AccountType

    public init(accountName: String, owner: String, from: AccountType, to: AccountType) {
        self.accountName = accountName
        self.owner = owner
        self.from = from
        self.to = to
    }
}

/// One Account's share of this year's Recurring Contributions, refunds and incoming One-time Events.
public struct PlannedContribution: Sendable, Equatable {
    public var accountName: String
    public var owner: String
    public var type: AccountType
    public var amount: Double

    public init(accountName: String, owner: String, type: AccountType, amount: Double) {
        self.accountName = accountName
        self.owner = owner
        self.type = type
        self.amount = amount
    }
}

extension Projection {
    /// This year's Actions: what the Projection does in the first year after the Snapshot year, which
    /// already happened in the balances. Nil when the Projection has no such year.
    public func actions(for plan: Plan) -> ThisYearsActions? {
        guard years.count > 1 else { return nil }
        let year = years[1]
        return ThisYearsActions(
            year: year.year,
            contributions: year.balances.filter { $0.contributed > 0 }.map {
                PlannedContribution(accountName: $0.accountName, owner: $0.owner, type: $0.type, amount: $0.contributed)
            },
            conversions: conversions(after: 0, by: min(2, years.count - 1)),
            withdrawals: year.withdrawals.filter { $0.amount > 0 },
            firstRetirementYear: firstRetirementYear(for: plan)
        )
    }

    /// The first year after the Snapshot year in which the Reference Spouse has reached their Retirement Date.
    private func firstRetirementYear(for plan: Plan) -> RetirementPreview? {
        guard !plan.spouses.isEmpty,
              let year = years.dropFirst().first(where: { $0.year >= plan.referenceSpouse.retirementDate.year })
        else { return nil }
        let flow = year.cashFlow
        return RetirementPreview(
            year: year.year, ages: year.ages,
            income: flow.moneyIn.filter { ![.savings, .taxRefund].contains($0.kind) },
            tax: flow.moneyOut.filter { $0.kind == .tax }.reduce(0) { $0 + $1.amount },
            spending: flow.moneyOut.filter { [.spending, .spendingGoal, .mortgage].contains($0.kind) }
                .reduce(0) { $0 + $1.amount }
        )
    }

    /// Accounts whose type at the end of year `last` differs from year `first`. The engine converts an
    /// RRSP on 1 January after its owner turns 71, so looking one year past this year catches it while
    /// there is still time to act; a LIRA converts on 1 January of the year it starts paying.
    private func conversions(after first: Int, by last: Int) -> [AccountConversion] {
        zip(years[first].balances, years[last].balances).compactMap { before, after in
            guard before.type != after.type, [.rrif, .lif].contains(after.type) else { return nil }
            return AccountConversion(accountName: before.accountName, owner: before.owner, from: before.type,
                                     to: after.type)
        }
    }
}
