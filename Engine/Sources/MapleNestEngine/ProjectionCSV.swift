import Foundation

/// The Projection as CSV, one row per year, so the numbers outlive the app. Amounts are in whichever
/// dollars the Projection is valued in, to the cent.
extension Projection {
    public func csv(spouseNames: [String], province: Province) -> String {
        let accounts = years.first?.balances.map(\.accountName) ?? []
        var header = ["Year"]
        header += spouseNames.map { "\($0) age" }
        header += accounts.map { "\($0) balance" }
        header += ["Saved", "One-time events"]
        for name in spouseNames { header += ["\(name) CPP", "\(name) OAS", "\(name) workplace pension"] }
        header += accounts.map { "\($0) withdrawal" }
        for name in spouseNames { header += ["\(name) taxable income", "\(name) federal tax", "\(name) \(province.taxLabel)", "\(name) OAS recovery"] }
        header += ["Spending phase", "Target", "After-tax income", "Shortfall", "Surplus", "Home", "Mortgage", "Mortgage payments",
                   "Net worth"]

        var lines = [header.map(Self.field).joined(separator: ",")]
        for year in years {
            var row = [String(year.year)]
            row += year.ages.map(String.init)
            row += accounts.map { name in Self.money(year.balances.first { $0.accountName == name }?.amount ?? 0) }
            row += [Self.money(year.contributions), Self.money(year.oneTimeEvents)]
            for name in spouseNames {
                let b = year.benefits.first { $0.spouseName == name }
                row += [Self.money(b?.cpp ?? 0), Self.money(b?.oas ?? 0), Self.money(b?.workplacePension ?? 0)]
            }
            row += accounts.map { name in
                Self.money(year.withdrawals.filter { $0.accountName == name }.reduce(0) { $0 + $1.amount })
            }
            for name in spouseNames {
                let t = year.taxes.first { $0.spouseName == name }
                row += [Self.money(t?.taxableIncome ?? 0), Self.money(t?.tax.federal ?? 0), Self.money(t?.tax.provincial ?? 0),
                        Self.money(t?.tax.oasRecovery ?? 0)]
            }
            row += [year.spendingPhase ?? "", Self.money(year.target), Self.money(year.afterTaxIncome),
                    Self.money(year.shortfall), Self.money(year.surplus), Self.money(year.homeValue), Self.money(year.mortgageBalance),
                    Self.money(year.mortgagePayments), Self.money(year.netWorth)]
            lines.append(row.map(Self.field).joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func money(_ amount: Double) -> String {
        let rounded = (amount * 100).rounded() / 100
        return String(format: "%.2f", rounded == 0 ? 0 : rounded)
    }

    /// Quotes a field that holds a comma, quote or line break.
    static func field(_ text: String) -> String {
        guard text.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return text }
        return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
