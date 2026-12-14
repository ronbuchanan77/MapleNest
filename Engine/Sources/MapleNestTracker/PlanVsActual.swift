import Foundation
import MapleNestEngine

/// Plan-vs-Actual: each complete InvestmentTracker month's Actuals against the baseline Projection,
/// from the plan's tracking start month on.
///
/// The baseline Projection starts from the tracking start month's balances with today's plan inputs,
/// so later Snapshots don't move it. Its year `k` is read as the balance `k` years after that month,
/// and months in between are interpolated in a straight line. Only Accounts mapped to the tracker
/// are compared. Incomplete months are left out and listed in `incompleteMonths`.
public struct PlanVsActual: Sendable, Equatable {
    /// The month the comparison starts from, or nil when there is no complete month to start from.
    public var startMonth: String?
    /// Every complete month from the start month on, oldest first.
    public var months: [CheckInMonth]
    /// Months from the start month on with an Account's balance missing: flagged and left out.
    public var incompleteMonths: [String]

    /// The latest complete month: the check-in status.
    public var latest: CheckInMonth? { months.last }

    public init(plan: Plan, read: LedgerRead, rules: Rules) {
        let complete = read.months.filter(\.isComplete)
        let linked = plan.accounts.filter { $0.tracker != nil }
        guard let requested = plan.trackingStartMonth ?? plan.snapshotMonth,
              let start = complete.first(where: { $0.month >= requested }),
              !linked.isEmpty else {
            startMonth = nil
            months = []
            incompleteMonths = []
            return
        }
        startMonth = start.month
        incompleteMonths = read.months.filter { !$0.isComplete && $0.month >= start.month }.map(\.month)

        var baseline = plan
        baseline.startYear = start.year
        baseline.accounts = linked.map { account in
            var account = account
            account.balance = start.balances[account.tracker!.id] ?? 0
            return account
        }
        let years = project(baseline, rules: rules, goal: baseline.optimizationGoal).years
        let startIndex = monthIndex(start.month)

        months = complete.filter { $0.month >= start.month }.compactMap { month in
            let elapsed = monthIndex(month.month) - startIndex
            let k = elapsed / 12, fraction = Double(elapsed % 12) / 12
            guard k < years.count else { return nil }
            let next = years[min(k + 1, years.count - 1)]
            let accounts = linked.indices.map { i in
                let account = linked[i]
                let projected = years[k].balances[i].amount * (1 - fraction) + next.balances[i].amount * fraction
                return CheckInLine(
                    name: account.name, owner: account.owner, type: account.type,
                    comparison: Comparison(actual: month.balances[account.tracker!.id] ?? 0, projection: projected))
            }
            return CheckInMonth(month: month.month, accounts: accounts, spouseNames: plan.spouses.map(\.name))
        }
    }
}

extension PlanVsActual {
    /// The CSV export: per month, a row for the Household, then each Spouse, Account Type and Account.
    /// Dollars to the cent, the difference % to two places (1.00 is 1%). An incomplete month gets one
    /// row saying it was left out.
    public func csv() -> String {
        var rows = ["Month,Breakdown,Name,Actual,Projection,Difference,Difference %,Status"]
        let incomplete = incompleteMonths.map { ($0, nil as CheckInMonth?) }
        let all = (months.map { ($0.month, Optional($0)) } + incomplete).sorted { $0.0 < $1.0 }
        for (month, checkIn) in all {
            guard let checkIn else {
                rows.append("\(month),Household,Total,,,,,Incomplete (left out)")
                continue
            }
            func row(_ breakdown: String, _ name: String, _ c: Comparison) {
                let percent = c.percent.map { cents($0 * 100) } ?? ""
                rows.append([month, breakdown, csvField(name), cents(c.actual), cents(c.projection),
                             cents(c.difference), percent, c.status.rawValue].joined(separator: ","))
            }
            row("Household", "Total", checkIn.total)
            for line in checkIn.spouses { row("Spouse", line.name, line.comparison) }
            for line in checkIn.accountTypes { row("Account Type", line.name, line.comparison) }
            for line in checkIn.accounts { row("Account", line.name, line.comparison) }
        }
        return rows.joined(separator: "\n") + "\n"
    }
}

/// Two decimal places, never "-0.00".
private func cents(_ value: Double) -> String {
    let text = String(format: "%.2f", value)
    return text == "-0.00" ? "0.00" : text
}

/// Quotes a field holding a comma, quote or line break, doubling any quotes (RFC 4180).
private func csvField(_ text: String) -> String {
    guard text.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return text }
    return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
}

/// One month's Plan-vs-Actual, in total and broken down by Account, Spouse and Account Type.
public struct CheckInMonth: Sendable, Equatable, Identifiable {
    /// "YYYY-MM".
    public var month: String
    public var total: Comparison
    /// Each mapped Account, in plan order.
    public var accounts: [CheckInLine]
    /// Each Spouse's Accounts added up, in plan order.
    public var spouses: [CheckInLine]
    /// Each Account Type held, added up across both Spouses.
    public var accountTypes: [CheckInLine]

    public var id: String { month }

    init(month: String, accounts: [CheckInLine], spouseNames: [String]) {
        self.month = month
        self.accounts = accounts
        total = Comparison(summing: accounts)
        spouses = spouseNames.map { name in
            CheckInLine(name: name, owner: name, type: nil,
                        comparison: Comparison(summing: accounts.filter { $0.owner == name }))
        }
        accountTypes = AccountType.allCases.compactMap { type in
            let held = accounts.filter { $0.type == type }
            guard !held.isEmpty else { return nil }
            return CheckInLine(name: type.rawValue, owner: nil, type: type, comparison: Comparison(summing: held))
        }
    }
}

/// One row of a breakdown: an Account, a Spouse or an Account Type.
public struct CheckInLine: Sendable, Equatable {
    public var name: String
    /// The Spouse, for an Account or a Spouse row.
    public var owner: String?
    /// The Account Type, for an Account or an Account Type row.
    public var type: AccountType?
    public var comparison: Comparison
}

/// Actuals against the Projection for one month.
public struct Comparison: Sendable, Equatable {
    public var actual: Double
    /// The baseline Projection, interpolated within the year.
    public var projection: Double

    public init(actual: Double, projection: Double) {
        self.actual = actual
        self.projection = projection
    }

    init(summing lines: [CheckInLine]) {
        self.init(actual: lines.reduce(0) { $0 + $1.comparison.actual },
                  projection: lines.reduce(0) { $0 + $1.comparison.projection })
    }

    /// Actual minus Projection: positive when ahead.
    public var difference: Double { actual - projection }
    /// The difference as a fraction of the Projection (0.01 is 1%), or nil when the Projection is zero.
    public var percent: Double? { projection == 0 ? nil : difference / projection }
    /// On track at or above the Projection, behind below it.
    public var status: CheckInStatus { actual >= projection ? .onTrack : .behind }
}

public enum CheckInStatus: String, Sendable, Equatable {
    case onTrack = "On track"
    case behind = "Behind"
}

/// Months counted from year 0, so "2027-01" minus "2026-11" is 2.
private func monthIndex(_ month: String) -> Int {
    let parts = month.split(separator: "-").compactMap { Int($0) }
    guard parts.count == 2 else { return 0 }
    return parts[0] * 12 + parts[1] - 1
}
