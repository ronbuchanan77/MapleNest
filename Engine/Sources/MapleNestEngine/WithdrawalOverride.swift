/// A kind of Account a Withdrawal Override sets a share for. Registered covers every registered
/// Account Type that can be drawn on (RRSP, Spousal RRSP, RRIF, LIF and FHSA); LIRAs are locked.
public enum WithdrawalSource: String, Sendable, CaseIterable, Codable, CodingKeyRepresentable {
    case cash, nonRegistered, registered, tfsa

    /// The Account Types this source draws from.
    public var types: Set<AccountType> {
        switch self {
        case .cash: [.cash]
        case .nonRegistered: [.nonRegistered]
        case .registered: WithdrawalStrategy.registered
        case .tfsa: [.tfsa]
        }
    }

    /// The source an Account Type's withdrawals count towards, or nil for a LIRA.
    public static func of(_ type: AccountType) -> WithdrawalSource? {
        allCases.first { $0.types.contains(type) }
    }
}

/// Shares Alex sets for drawing on each kind of Account during one Spending Phase, replacing the
/// optimizer's choice for that phase (RetirementIncome.swift).
public struct WithdrawalOverride: Sendable, Equatable, Codable {
    /// The name of the Spending Phase it applies to.
    public var phase: String
    /// Each source's share, read as proportions: 1 and 3 are a quarter and three quarters.
    public var shares: [WithdrawalSource: Double]

    public init(phase: String, shares: [WithdrawalSource: Double]) {
        self.phase = phase
        self.shares = shares
    }

    /// The fraction of the year's withdrawals that comes from `source`, 0 to 1.
    public func share(of source: WithdrawalSource) -> Double {
        let total = shares.values.reduce(0) { $0 + max(0, $1) }
        return total > 0 ? max(0, shares[source] ?? 0) / total : 0
    }
}

extension Plan {
    public func withdrawalOverride(forPhase phase: String) -> WithdrawalOverride? {
        withdrawalOverrides.first { $0.phase == phase }
    }

    /// The names of the Spending Phases with an override, in plan order and each once. An override left
    /// behind by a renamed or removed phase does nothing, so it does not count.
    public var overriddenPhases: [String] {
        spendingPhases.map(\.name).reduce(into: []) { names, name in
            if !names.contains(name), withdrawalOverride(forPhase: name) != nil { names.append(name) }
        }
    }

    /// The sources worth showing: Cash only when the plan has a Cash Account or an override that uses one.
    public var withdrawalSources: [WithdrawalSource] {
        let usesCash = accounts.contains { $0.type == .cash } || withdrawalOverrides.contains { ($0.shares[.cash] ?? 0) > 0 }
        return WithdrawalSource.allCases.filter { $0 != .cash || usesCash }
    }

    /// Sets the override for its phase, replacing any earlier one.
    public mutating func setWithdrawalOverride(_ override: WithdrawalOverride) {
        if let i = withdrawalOverrides.firstIndex(where: { $0.phase == override.phase }) {
            withdrawalOverrides[i] = override
        } else {
            withdrawalOverrides.append(override)
        }
    }

    /// Returns the phase to the optimizer.
    public mutating func clearWithdrawalOverride(forPhase phase: String) {
        withdrawalOverrides.removeAll { $0.phase == phase }
    }

    /// The plan with every phase left to the optimizer: what an override's cost is measured against.
    public var withoutWithdrawalOverrides: Plan {
        var copy = self
        copy.withdrawalOverrides = []
        return copy
    }
}

extension Projection {
    /// Each source's share of every withdrawal (RRIF and LIF minimums included) in the years of the
    /// Spending Phase named `phase`. Sources with nothing drawn are left out; empty if nothing was drawn.
    public func withdrawalSplit(forPhase phase: String) -> [WithdrawalSource: Double] {
        var sums: [WithdrawalSource: Double] = [:]
        for year in years where year.spendingPhase == phase {
            for w in year.withdrawals where w.amount > 0 {
                guard let source = WithdrawalSource.of(w.type) else { continue }
                sums[source, default: 0] += w.amount
            }
        }
        let total = sums.values.reduce(0, +)
        guard total > 0 else { return [:] }
        return sums.mapValues { $0 / total }
    }
}
