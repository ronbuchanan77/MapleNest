import Foundation

/// One year's Cash Flow: money in by source against money out, and what was saved into the Accounts.
/// Money in always equals money out plus saved.
public struct CashFlow: Sendable, Equatable {
    public var moneyIn: [CashFlowItem] = []
    public var moneyOut: [CashFlowItem] = []
    /// Money placed into Accounts this year (savings, refunds, incoming One-time Events and any surplus),
    /// including any that found no Contribution Room (the year's `unplaced`).
    public var saved: Double = 0

    public init(moneyIn: [CashFlowItem] = [], moneyOut: [CashFlowItem] = [], saved: Double = 0) {
        self.moneyIn = moneyIn
        self.moneyOut = moneyOut
        self.saved = saved
    }

    public var totalIn: Double { moneyIn.reduce(0) { $0 + $1.amount } }
    public var totalOut: Double { moneyOut.reduce(0) { $0 + $1.amount } }
    /// Money in less money out: the same as `saved`.
    public var net: Double { totalIn - totalOut }

    /// The Cash Flow limited to one Spouse's own items (their benefits, withdrawals from their Accounts,
    /// their tax). Household items such as spending, savings and One-time Events are left out, so money
    /// in and out no longer balance. Nil shows everything.
    public func owned(by owner: String?) -> CashFlow {
        guard let owner else { return self }
        return CashFlow(moneyIn: moneyIn.filter { $0.owner == owner }, moneyOut: moneyOut.filter { $0.owner == owner },
                        saved: 0)
    }

    func scaled(by factor: Double) -> CashFlow {
        CashFlow(moneyIn: moneyIn.map { $0.scaled(by: factor) }, moneyOut: moneyOut.map { $0.scaled(by: factor) },
                 saved: saved * factor)
    }
}

/// One source of money in, or one use of money out, in a year's Cash Flow.
public struct CashFlowItem: Sendable, Equatable {
    /// What kind of money this is. Later tickets add kinds (Mortgage) here.
    public enum Kind: String, Sendable, CaseIterable {
        /// Recurring Contributions, which come from pay MapleNest never asks about (ADR 0003).
        case savings
        /// RRSP and FHSA refunds reinvested from a Marginal Rate.
        case taxRefund
        case cpp
        case oas
        case workplacePension
        /// Money drawn from one Account by the Withdrawal Strategy.
        case withdrawal
        /// The required minimum from a RRIF or LIF, drawn whatever the target.
        case minimumWithdrawal
        case oneTimeEvent
        /// After-tax spending toward the Spending Phase target. Funded before the Spending Goals.
        case spending
        /// After-tax spending on the year's Spending Goals, less any Shortfall.
        case spendingGoal
        /// One Spouse's income tax.
        case tax
        /// Mortgage payments from the Reference Spouse's Retirement Date on. Earlier ones come out of pay.
        case mortgage
    }

    public var kind: Kind
    /// What the item is called: the Account or One-time Event name, or a plain label such as "CPP".
    public var label: String
    /// The Spouse the money belongs to, or nil for the Household.
    public var owner: String?
    /// For a withdrawal, the Account Type it came from.
    public var accountType: AccountType?
    public var amount: Double

    public init(kind: Kind, label: String, owner: String? = nil, accountType: AccountType? = nil, amount: Double) {
        self.kind = kind
        self.label = label
        self.owner = owner
        self.accountType = accountType
        self.amount = amount
    }

    func scaled(by factor: Double) -> CashFlowItem {
        var copy = self
        copy.amount *= factor
        return copy
    }
}

extension CashFlow {
    /// Adds a retirement year's income: benefits and withdrawals in; spending, Spending Goals and tax out.
    mutating func add(_ income: IncomeYear) {
        for b in income.benefits {
            let parts: [(CashFlowItem.Kind, String, Double)] = [
                (.cpp, "CPP", b.cpp), (.oas, "OAS", b.oas), (.workplacePension, "Workplace Pension", b.workplacePension),
            ]
            for (kind, label, amount) in parts where amount > 0 {
                moneyIn.append(CashFlowItem(kind: kind, label: label, owner: b.spouseName, amount: amount))
            }
        }
        for w in income.withdrawals where w.amount > 0 {
            if w.minimum > 0 {
                moneyIn.append(CashFlowItem(kind: .minimumWithdrawal, label: w.accountName, owner: w.owner,
                                            accountType: w.type, amount: w.minimum))
            }
            if w.amount - w.minimum > 0 {
                moneyIn.append(CashFlowItem(kind: .withdrawal, label: w.accountName, owner: w.owner, accountType: w.type,
                                            amount: w.amount - w.minimum))
            }
        }
        // What was spent pays the Mortgage first, then the Spending Phase target, then Spending Goals.
        let spent = income.afterTaxIncome - income.surplus
        let mortgage = min(income.mortgage, max(0, spent))
        let rest = spent - mortgage
        let phase = min(rest, income.target - income.spendingGoals)
        let goals = rest - phase
        if phase > 0 { moneyOut.append(CashFlowItem(kind: .spending, label: "Spending", amount: phase)) }
        if goals > RetirementIncome.tolerance {
            moneyOut.append(CashFlowItem(kind: .spendingGoal, label: "Spending Goals", amount: goals))
        }
        if mortgage > 0 { moneyOut.append(CashFlowItem(kind: .mortgage, label: "Mortgage", amount: mortgage)) }
        for t in income.taxes where t.tax.total != 0 {
            moneyOut.append(CashFlowItem(kind: .tax, label: "Tax", owner: t.spouseName, amount: t.tax.total))
        }
    }
}
