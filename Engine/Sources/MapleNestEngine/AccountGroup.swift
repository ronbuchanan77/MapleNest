/// The groups the Projection table folds its Account columns into, in the order shown.
public enum AccountGroup: String, Sendable, CaseIterable {
    /// The RRSP family, whose money is taxed as income when it comes out: RRSP,
    /// Spousal RRSP, RRIF, LIRA and LIF. FHSA sits in Other.
    case rrsp = "RRSP"
    case tfsa = "TFSA"
    case other = "Other"

    public init(_ type: AccountType) {
        switch type {
        case .rrsp, .spousalRRSP, .rrif, .lira, .lif: self = .rrsp
        case .tfsa: self = .tfsa
        case .fhsa, .nonRegistered, .cash: self = .other
        }
    }
}

extension ProjectionYear {
    /// The groups with at least one Account, in `owner`'s view; nil shows both Spouses.
    public func groups(owner: String? = nil) -> [AccountGroup] {
        AccountGroup.allCases.filter { !balances(in: $0, owner: owner).isEmpty }
    }

    /// The Accounts in `group`, in plan order.
    public func balances(in group: AccountGroup, owner: String? = nil) -> [AccountBalance] {
        balances.filter { AccountGroup($0.type) == group && (owner == nil || $0.owner == owner) }
    }

    public func total(of group: AccountGroup, owner: String? = nil) -> Double {
        balances(in: group, owner: owner).reduce(0) { $0 + $1.amount }
    }
}
