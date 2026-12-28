/// The headline answer, read from the Projection: does the money last, the age it would run out,
/// the surplus or Shortfall, and the most income the plan can support.
extension Projection {
    /// True when every year's Spending Phase target is met in full.
    public var moneyLasts: Bool { years.allSatisfy(\.isFunded) }

    /// The first year with a Shortfall, or nil if the money lasts. Its `ages[0]` is the Reference
    /// Spouse's run-out age.
    public var runOutYear: ProjectionYear? { years.first { !$0.isFunded } }

    /// The Reference Spouse's age in the first year with a Shortfall, or nil if the money lasts.
    public var runOutAge: Int? { runOutYear?.ages.first }

    /// Every year's Shortfall added up.
    public var totalShortfall: Double { years.reduce(0) { $0 + $1.shortfall } }

    /// The years with a Shortfall.
    public var yearsShort: Int { years.filter { !$0.isFunded }.count }

    /// Net worth at the end of the plan (the Accounts and the Home, less any Mortgage): what is left
    /// when the money lasts.
    public var endingBalance: Double { years.last?.netWorth ?? 0 }

    /// The most after-tax spending a year the plan supports in `phase`, in today's dollars: its target
    /// times the Funded Percent. Nil without a Funded Percent.
    public func mostIncomeSupported(in phase: SpendingPhase) -> Double? {
        fundedPercent.map { phase.yearlyTarget * $0 }
    }

    /// The after-tax spending a year this Projection pays for in `phase`, in today's dollars: its target,
    /// raised by the highest-spending goal, or cut to what the plan supports. Nil without a Funded Percent.
    public func spendingPaid(in phase: SpendingPhase) -> Double? {
        fundedPercent.map { phase.yearlyTarget * min($0, spendingScale) }
    }
}

/// Finds the Funded Percent by re-running the Projection with every Spending Phase target scaled.
/// Internal to the engine.
enum FundedPercent {
    /// The search stops at ten times the planned spending; a plan funding more than that reports 10.
    static let ceiling = 10.0

    /// Whether the plan has no Shortfall in any year with its spending multiplied by `scale`.
    static func isFunded(_ context: Optimizer.Context, strategy: WithdrawalStrategy, at scale: Double) -> Bool {
        projectYears(context.plan, rules: context.rules, yearRules: context.yearRules, spendingScale: scale,
                     strategy: strategy).allSatisfy(\.isFunded)
    }

    static func search(_ context: Optimizer.Context, strategy: WithdrawalStrategy, planned: [ProjectionYear]) -> Double? {
        guard planned.contains(where: { $0.target > 0 }) else { return nil }
        let funded = { (scale: Double) in isFunded(context, strategy: strategy, at: scale) }
        var low = 0.0, high = 1.0
        if planned.allSatisfy(\.isFunded) {
            low = 1
            high = 2
            while high < ceiling, funded(high) {
                low = high
                high = min(ceiling, high * 2)
            }
            if high >= ceiling, funded(ceiling) { return ceiling }
        }
        // Bisect to a tenth of a percent.
        while high - low > 0.0005 {
            let mid = (low + high) / 2
            if funded(mid) { low = mid } else { high = mid }
        }
        return low
    }
}
