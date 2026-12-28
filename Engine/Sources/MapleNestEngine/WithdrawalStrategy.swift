import Foundation

/// One way of drawing on the Accounts each retirement year: which kinds of Account come first, and
/// whether registered money is drawn early or spread between the Spouses. The optimizer chooses among
/// `candidates(for:)` and the best `steadyIncome` it finds for the goal; every one of them funds each year's target where the money allows.
///
/// In every strategy RRIFs and LIFs first pay their minimums, LIFs never pay more than their maximum,
/// LIRAs stay locked, only Accounts of retired Spouses are drawn, Cash goes just before Non-registered
/// money (it costs no tax and earns the least), and TFSAs come last, except in `steadyIncome`.
public enum WithdrawalStrategy: Hashable, Sendable {
    /// Non-registered Accounts first, then RRSPs, Spousal RRSPs, RRIFs, LIFs and FHSAs, then TFSAs.
    case nonRegisteredFirst
    /// RRSPs, Spousal RRSPs, RRIFs, LIFs and FHSAs first, then Non-registered, then TFSAs.
    case registeredFirst
    /// Registered money first, always from the Spouse with the lower taxable income so far, which
    /// evens out the Spouses' taxable incomes; then Non-registered, then TFSAs.
    case equalizeSpouses
    /// Each year every retired Spouse draws their RRSPs, Spousal RRSPs and RRIFs up to a taxable
    /// income at the top of federal bracket `bracket` (1 is the lowest bracket), whether or not the
    /// target needs it; money not spent is saved through the Allocation. Then as `nonRegisteredFirst`.
    case meltdown(bracket: Int)
    /// Each year every retired Spouse draws their RRSPs, Spousal RRSPs and RRIFs up to the same taxable
    /// income, in today's dollars, and TFSAs pay for what is left before any more registered money does.
    /// It avoids years of high tax. SteadyIncome.swift searches for the level.
    case steadyIncome(Double)

    /// The fixed strategies, in order of preference when two do equally well.
    public static let family: [WithdrawalStrategy] = [
        .nonRegisteredFirst, .registeredFirst, .equalizeSpouses, .meltdown(bracket: 1), .meltdown(bracket: 2),
    ]

    /// The fixed strategies the optimizer ranks for `plan`: the whole family, except that a meltdown needs a
    /// Non-registered or Cash Account, because without one the money it saves beyond TFSA room has nowhere to go,
    /// and evening out incomes needs a spouse.
    public static func candidates(for plan: Plan) -> [WithdrawalStrategy] {
        family.filter {
            if case .meltdown = $0 { return plan.holdsSurplus }
            return $0 != .equalizeSpouses || plan.spouses.count > 1
        }
    }

    /// A short name for the UI.
    public var name: String {
        switch self {
        case .nonRegisteredFirst: "Non-registered first"
        case .registeredFirst: "RRSP and RRIF first"
        case .equalizeSpouses: "Even out taxable income"
        case .meltdown(let bracket): "Early RRSP meltdown to the \(Self.ordinal(bracket)) bracket"
        case .steadyIncome(let level): "Steady taxable income, \(Self.dollars(level))"
        }
    }

    /// The order the strategy draws accounts in, for the UI. `rules` gives the bracket ceiling in
    /// today's dollars. `hasCash` names Cash too, for a plan with a Cash Account.
    public func summary(rules: Rules, hasCash: Bool = false) -> String {
        let nonRegistered = hasCash ? "cash and non-registered" : "non-registered"
        return switch self {
        case .nonRegisteredFirst:
            "\(hasCash ? "Cash and non-registered" : "Non-registered") first, then RRSPs and RRIFs, then TFSAs."
        case .registeredFirst:
            "RRSPs and RRIFs first, then \(nonRegistered), then TFSAs."
        case .equalizeSpouses:
            "RRSPs and RRIFs from whoever has less taxable income, then \(nonRegistered), then TFSAs."
        case .meltdown(let bracket):
            "RRSPs and RRIFs up to \(Self.dollars(meltdownCeiling(bracket, rules: rules) ?? 0)) of taxable income each a year, then \(nonRegistered), then TFSAs."
        case .steadyIncome(let level):
            "RRSPs and RRIFs up to \(Self.dollars(level)) of taxable income each a year, then \(nonRegistered), then TFSAs, then more from RRSPs and RRIFs."
        }
    }

    /// The order the Account Types are drawn in to meet the target.
    var drawOrder: [Set<AccountType>] {
        switch self {
        case .nonRegisteredFirst, .meltdown: [[.cash], [.nonRegistered], Self.registered, [.tfsa]]
        case .registeredFirst, .equalizeSpouses: [Self.registered, [.cash], [.nonRegistered], [.tfsa]]
        case .steadyIncome: [[.cash], [.nonRegistered], [.tfsa], Self.registered]
        }
    }

    /// The registered Account Types that can be drawn on. LIRAs are locked.
    static let registered: Set<AccountType> = [.rrsp, .spousalRRSP, .rrif, .lif, .fhsa]

    /// The taxable income a meltdown draws each Spouse up to: the threshold where federal bracket
    /// `bracket + 1` starts, in the dollars of `rules`. Nil if the rules have no such bracket.
    func meltdownCeiling(_ bracket: Int, rules: Rules) -> Double? {
        let brackets = rules.federal.brackets
        return brackets.indices.contains(bracket) ? brackets[bracket].threshold.value : nil
    }

    private static func ordinal(_ n: Int) -> String {
        switch n {
        case 1: "first"
        case 2: "second"
        case 3: "third"
        default: "\(n)th"
        }
    }

    private static func dollars(_ amount: Double) -> String {
        "$" + Int(amount.rounded()).formatted(.number.grouping(.automatic))
    }
}

extension Plan {
    /// Whether money drawn beyond the target always has somewhere to go: an Account without a limit.
    var holdsSurplus: Bool { accounts.contains { [.nonRegistered, .cash].contains($0.type) } }
}
