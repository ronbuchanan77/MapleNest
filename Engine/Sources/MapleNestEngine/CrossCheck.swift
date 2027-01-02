import Foundation

/// Three files that let another tool recompute the Projection's balances without reading the engine
/// (docs/cross-check.md):
///
/// - `config.json`: every assumption the Projection used: the Inflation Rate, each Account's
///   Snapshot balance and Expected Return, the Spouses, savings, One-time Events, Spending Phases,
///   benefits, the tax rules and the Withdrawal Strategy the optimizer chose.
/// - `transactions.csv`: every dollar in and out, by year. Account rows (`affects_balance` yes) move
///   an Account's balance; household rows (benefits, tax, spending) do not.
/// - `balances.csv`: each Account's balance at the end of every year, and the total, in nominal and
///   today's dollars. This is the file the other tool checks.
///
/// Amounts are nominal (future) dollars to the cent unless a column says otherwise.
public struct CrossCheckFiles: Sendable, Equatable {
    public var config: String
    public var transactions: String
    public var balances: String

    public static let configName = "config.json"
    public static let transactionsName = "transactions.csv"
    public static let balancesName = "balances.csv"

    /// Writes the three files into `folder`, creating it if needed.
    public func write(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, text) in [(Self.configName, config), (Self.transactionsName, transactions), (Self.balancesName, balances)] {
            try Data(text.utf8).write(to: folder.appendingPathComponent(name), options: .atomic)
        }
    }
}

/// The cross-check files for `plan` projected under `goal` (the plan's own Optimization Goal in the
/// app). `scenario` names the plan in `config.json`.
public func crossCheckFiles(_ plan: Plan, rules: Rules, goal: OptimizationGoal, scenario: String) -> CrossCheckFiles {
    let projection = project(plan, rules: rules, goal: goal)
    return CrossCheckFiles(
        config: CrossCheck.config(plan, rules: rules, goal: goal, scenario: scenario, projection: projection),
        transactions: CrossCheck.transactions(projection, province: plan.province),
        balances: CrossCheck.balances(projection)
    )
}

enum CrossCheck {
    static let formatVersion = 1

    /// How the engine moves money, for a tool that rebuilds the balances.
    static let conventions = [
        "The Projection is yearly. Every balance in balances.csv is the Account's balance on 31 December of its year.",
        "The first year (startYear) is the Snapshot: its balance is the Account's startingBalance plus that year's account rows in transactions.csv, with no growth.",
        "Every later year: balance = last year's balance × (1 + the Account's expectedReturn) + the sum of that year's account rows for the Account.",
        "Account rows are signed for the Account: positive is money in, negative is money out. Money lands after the year's growth, so it earns nothing in the year it lands, whatever its date.",
        "Household rows (affects_balance no) are signed for the Household: CPP, OAS and workplace pension are money in (positive); tax, spending, Spending Goals and Mortgage payments are money out (negative). They explain where withdrawals went but never move a balance.",
        "Nothing is withdrawn and no CPP, OAS, workplace pension or tax is counted before the first Spouse's (the Reference Spouse's) retirement year, the first year of spending, even for a Spouse who retired earlier: the planner models no work income, so it models no tax before then. One-time Events are never taxed. Non-registered gains are taxed only when withdrawn.",
        "An RRSP becomes a RRIF, and a LIRA a LIF, at the start of the year shown in balances.csv's account_type; the conversion moves no money.",
        "Spending targets, CPP, OAS and indexed pensions are in today's dollars in the plan and grow by inflationRate each year after startYear. Tax rules are indexed the same way from taxRulesYear.",
        "balance_today_dollars = balance / (1 + inflationRate)^(year - startYear).",
    ]

    static let britishColumbiaConvention = "British Columbia's indexed tax values stay at their taxRulesYear amounts through indexingPausedThrough, then grow by inflationRate each year after it."

    struct Config: Encodable {
        var format = "MapleNest cross-check"
        var formatVersion = CrossCheck.formatVersion
        var scenario: String
        var startYear: Int
        var endYear: Int
        var inflationRate: Double
        var accounts: [AccountAssumption]
        var optimizationGoal: OptimizationGoal
        var withdrawalStrategy: String
        /// What every Spending Phase and Spending Goal was multiplied by, when the goal raised spending.
        var spendingScale: Double?
        var taxRulesYear: Int
        var conventions: [String]
        /// Every plan input, as in MapleNest's plan JSON (docs/plan-json-format.md).
        var plan: Plan
        /// The tax and benefit rules for `taxRulesYear`, before indexing.
        var rules: RulesInForce
    }

    /// The rules as the Projection used them: the plan's own province only, so a reader can't pick up the other's.
    struct RulesInForce: Encodable {
        var rules: Rules

        private enum CodingKeys: String, CodingKey {
            case taxYear, federal, ontario, britishColumbia, benefits, contributionLimits, withdrawals, couple
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(rules.taxYear, forKey: .taxYear)
            try c.encode(rules.federal, forKey: .federal)
            switch rules.province {
            case .ontario: try c.encode(rules.ontario, forKey: .ontario)
            case .britishColumbia: try c.encode(rules.britishColumbia, forKey: .britishColumbia)
            }
            try c.encode(rules.benefits, forKey: .benefits)
            try c.encode(rules.contributionLimits, forKey: .contributionLimits)
            try c.encode(rules.withdrawals, forKey: .withdrawals)
            try c.encode(rules.couple, forKey: .couple)
        }
    }

    struct AccountAssumption: Encodable {
        var name: String
        var owner: String
        var type: AccountType
        var startingBalance: Double
        var expectedReturn: Double
        /// For a Non-registered Account, the Cost Base of the starting balance.
        var costBase: Double?
    }

    static func config(_ plan: Plan, rules: Rules, goal: OptimizationGoal, scenario: String, projection: Projection) -> String {
        let config = Config(
            scenario: scenario,
            startYear: plan.startYear,
            endYear: projection.years.last?.year ?? plan.startYear,
            inflationRate: plan.inflationRate,
            accounts: plan.accounts.map {
                AccountAssumption(name: $0.name, owner: $0.owner, type: $0.type, startingBalance: $0.balance,
                                  expectedReturn: $0.expectedReturn,
                                  costBase: $0.type == .nonRegistered ? ($0.costBase ?? $0.balance) : nil)
            },
            optimizationGoal: goal,
            withdrawalStrategy: projection.strategy.name,
            spendingScale: projection.spendingScale == 1 ? nil : projection.spendingScale,
            taxRulesYear: rules.taxYear,
            conventions: conventions + (plan.province == .britishColumbia ? [britishColumbiaConvention] : []),
            plan: plan,
            rules: RulesInForce(rules: rules.applying(plan.province))
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        // Every type in it encodes plainly, so this cannot fail.
        return String(decoding: try! encoder.encode(config), as: UTF8.self) + "\n"
    }

    static func transactions(_ projection: Projection, province: Province) -> String {
        var lines = [["year", "date", "account", "owner", "account_type", "type", "amount", "affects_balance", "label"]
            .joined(separator: ",")]
        func line(_ year: Int, _ date: CalendarDate, account: String, owner: String, type: String, kind: String,
                  amount: Double, affectsBalance: Bool, label: String) {
            let rounded = Projection.money(amount)
            guard rounded != "0.00" else { return }
            lines.append([String(year), date.description, account, owner, type, kind, rounded,
                          affectsBalance ? "yes" : "no", label].map(Projection.field).joined(separator: ","))
        }
        for year in projection.years {
            for flow in year.accountFlows {
                line(year.year, flow.date, account: flow.accountName, owner: flow.owner, type: flow.type.rawValue,
                     kind: flow.kind.csvName, amount: flow.amount, affectsBalance: true, label: flow.label)
            }
            let yearEnd = CalendarDate(year.year, 12, 31)
            func household(_ kind: String, owner: String = "", _ amount: Double, _ label: String) {
                line(year.year, yearEnd, account: "", owner: owner, type: "", kind: kind, amount: amount,
                     affectsBalance: false, label: label)
            }
            for b in year.benefits {
                household("cpp", owner: b.spouseName, b.cpp, "CPP")
                household("oas", owner: b.spouseName, b.oas, "OAS")
                household("workplace_pension", owner: b.spouseName, b.workplacePension, "Workplace Pension")
            }
            for t in year.taxes {
                household("federal_tax", owner: t.spouseName, -t.tax.federal, "Federal tax")
                household(province.taxCSVName, owner: t.spouseName, -t.tax.provincial, province.taxLabel)
                household("oas_recovery", owner: t.spouseName, -t.tax.oasRecovery, "OAS recovery tax")
            }
            for item in year.cashFlow.moneyOut {
                switch item.kind {
                case .spending: household("spending", -item.amount, item.label)
                case .spendingGoal: household("spending_goal", -item.amount, item.label)
                case .mortgage: household("mortgage", -item.amount, item.label)
                default: break
                }
            }
            household("unplaced", year.unplaced, "Saved but no Account had room")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func balances(_ projection: Projection) -> String {
        let today = projection.valued(in: .today)
        var lines = [["year", "account", "owner", "account_type", "balance", "balance_today_dollars"].joined(separator: ",")]
        for (year, real) in zip(projection.years, today.years) {
            for (b, r) in zip(year.balances, real.balances) {
                lines.append([String(year.year), b.accountName, b.owner, b.type.rawValue, Projection.money(b.amount),
                              Projection.money(r.amount)].map(Projection.field).joined(separator: ","))
            }
            lines.append([String(year.year), "TOTAL", "", "", Projection.money(year.accountsTotal),
                          Projection.money(real.accountsTotal)].joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

extension Province {
    /// The `type` of its tax in transactions.csv.
    var taxCSVName: String {
        switch self {
        case .ontario: "ontario_tax"
        case .britishColumbia: "british_columbia_tax"
        }
    }
}

extension AccountFlow.Kind {
    /// The `type` in transactions.csv.
    var csvName: String {
        switch self {
        case .contribution: "contribution"
        case .taxRefund: "tax_refund"
        case .oneTimeEventIn: "one_time_event_in"
        case .oneTimeEventOut: "one_time_event_out"
        case .minimumWithdrawal: "minimum_withdrawal"
        case .withdrawal: "withdrawal"
        case .surplusSaved: "surplus_saved"
        }
    }
}
