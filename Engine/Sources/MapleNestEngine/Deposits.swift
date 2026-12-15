import Foundation

/// Which deposits a view of the year's Account Flows shows.
public enum DepositFilter: String, Sendable, CaseIterable {
    /// Recurring Contributions, reinvested tax refunds, incoming One-time Events and the surplus saved.
    case all
    /// Only incoming One-time Events, such as an inheritance or a downsizing.
    case oneTimeEvents

    func includes(_ kind: AccountFlow.Kind) -> Bool {
        switch self {
        case .all: [.contribution, .taxRefund, .oneTimeEventIn, .surplusSaved].contains(kind)
        case .oneTimeEvents: kind == .oneTimeEventIn
        }
    }
}

/// One piece of money coming in during a year (a Recurring Contribution, a One-time Event, the
/// reinvested refunds or the surplus) and the Accounts the Allocation put it in.
public struct DepositSource: Sendable, Equatable {
    public struct Placement: Sendable, Equatable {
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

    public var kind: AccountFlow.Kind
    public var label: String
    /// Where the money went, in the order the Allocation filled the Accounts.
    public var placements: [Placement]

    public init(kind: AccountFlow.Kind, label: String, placements: [Placement]) {
        self.kind = kind
        self.label = label
        self.placements = placements
    }

    public var total: Double { placements.reduce(0) { $0 + $1.amount } }

    /// Why the money is split, when it is: every Account but the last was filled to its Contribution
    /// Room (or a pinned Account took what fitted) before the next took the rest. Nil for one Account.
    public var overflowNote: String? {
        guard placements.count > 1, let last = placements.last else { return nil }
        let filled = placements.dropLast().map(\.accountName)
        let list = filled.count == 1 ? filled[0]
            : filled.dropLast().joined(separator: ", ") + " and " + filled[filled.count - 1]
        return "Filled the room in \(list), then the rest went to \(last.accountName)."
    }
}

extension ProjectionYear {
    /// The money put into Accounts this year, one flow per piece placed, limited to `owner`'s Accounts
    /// (nil shows both). Withdrawals and outgoing One-time Events are never deposits.
    public func deposits(owner: String?, filter: DepositFilter = .all) -> [AccountFlow] {
        accountFlows.filter { filter.includes($0.kind) && $0.amount > 0 && (owner == nil || $0.owner == owner) }
    }

    /// Each Account's deposits this year, in the order of `balances`, leaving out Accounts that got nothing.
    public func depositTotals(owner: String?, filter: DepositFilter = .all) -> [(accountName: String, amount: Double)] {
        let flows = deposits(owner: owner, filter: filter)
        return balances.compactMap { balance in
            let amount = flows.filter { $0.accountName == balance.accountName }.reduce(0) { $0 + $1.amount }
            return amount > 0 ? (balance.accountName, amount) : nil
        }
    }

    /// This year's deposits by where the money came from, in the order it landed, each with the
    /// Accounts it went to. Refunds for both Spouses read as one source.
    public func depositSources(owner: String?, filter: DepositFilter = .all) -> [DepositSource] {
        var sources: [DepositSource] = []
        for flow in deposits(owner: owner, filter: filter) {
            let placement = DepositSource.Placement(accountName: flow.accountName, owner: flow.owner, type: flow.type,
                                                    amount: flow.amount)
            guard let s = sources.firstIndex(where: { $0.kind == flow.kind && $0.label == flow.label }) else {
                sources.append(DepositSource(kind: flow.kind, label: flow.label, placements: [placement]))
                continue
            }
            if let p = sources[s].placements.firstIndex(where: { $0.accountName == flow.accountName }) {
                sources[s].placements[p].amount += flow.amount
            } else {
                sources[s].placements.append(placement)
            }
        }
        return sources
    }
}
