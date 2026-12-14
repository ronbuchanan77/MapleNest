import Foundation

/// One way of drawing on the Accounts each retirement year: which kinds of Account come first, and
/// whether registered money is drawn early or spread between the Spouses. The optimizer chooses among
/// `candidates(for:)`; every one of them funds each year's target where the money allows.
///
/// In every strategy RRIFs and LIFs first pay their minimums, LIFs never pay more than their maximum,
/// LIRAs stay locked, only Accounts of retired Spouses are drawn, and TFSAs come last.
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

    /// The whole family, in order of preference when two do equally well.
    public static let family: [WithdrawalStrategy] = [
        .nonRegisteredFirst, .registeredFirst, .equalizeSpouses, .meltdown(bracket: 1), .meltdown(bracket: 2),
    ]

    /// The strategies the optimizer ranks for `plan`: the whole family, except that a meltdown needs a
    /// Non-registered Account, because without one the money it saves beyond TFSA room has nowhere to go,
    /// and evening out incomes needs a spouse.
    public static func candidates(for plan: Plan) -> [WithdrawalStrategy] {
        let hasNonRegistered = plan.accounts.contains { $0.type == .nonRegistered }
        return family.filter {
            if case .meltdown = $0 { return hasNonRegistered }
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
        }
    }

    /// One sentence on what the strategy does, for the UI. `rules` gives the bracket ceiling in
    /// today's dollars.
    public func summary(rules: Rules) -> String {
        switch self {
        case .nonRegisteredFirst:
            "Draw non-registered accounts first, then RRSPs and RRIFs, and keep TFSAs for last."
        case .registeredFirst:
            "Draw RRSPs and RRIFs first, then non-registered accounts, and keep TFSAs for last."
        case .equalizeSpouses:
            "Draw RRSPs and RRIFs from whichever of you has less taxable income, then non-registered accounts, and keep TFSAs for last."
        case .meltdown(let bracket):
            "Draw RRSPs and RRIFs each year up to \(Self.dollars(meltdownCeiling(bracket, rules: rules) ?? 0)) of taxable income each, then non-registered accounts, and keep TFSAs for last."
        }
    }

    /// The order the Account Types are drawn in to meet the target.
    var drawOrder: [Set<AccountType>] {
        switch self {
        case .nonRegisteredFirst, .meltdown: [[.nonRegistered], Self.registered, [.tfsa]]
        case .registeredFirst, .equalizeSpouses: [Self.registered, [.nonRegistered], [.tfsa]]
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
