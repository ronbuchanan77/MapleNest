import MapleNestEngine
import SwiftUI

/// The inspector-style Year Detail panel: one year's net worth, money in, money out and tax, opened
/// by clicking a year in any chart and stepped year by year.
struct YearDetailPanel: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let projection = workspace.projection
        if let selected = workspace.selectedYear, let year = projection.years.first(where: { $0.year == selected }) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header(year)
                    stepper(year, projection: projection)
                    status(year).padding(.bottom, 8)
                    details(year)
                }
                .padding(EdgeInsets(top: 16, leading: 18, bottom: 60, trailing: 18))
            }
            .background(Theme.card)
            .monospacedDigit()
            .onKeyPress(.leftArrow) { workspace.stepYear(by: -1); return .handled }
            .onKeyPress(.rightArrow) { workspace.stepYear(by: 1); return .handled }
            .onKeyPress(.escape) { workspace.selectedYear = nil; return .handled }
            .focusable()
            .focusEffectDisabled()
        }
    }

    private var spouseNames: [String] { workspace.plan.spouses.map(\.name) }

    private func header(_ year: ProjectionYear) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(year.year)).font(.system(size: 16, weight: .semibold))
                Text(YearText.ages(year, spouseNames: spouseNames)).foregroundStyle(Theme.ink3)
            }
            Spacer()
            Button { workspace.selectedYear = nil } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.ink2)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Close")
            .accessibilityLabel("Close")
        }
    }

    private func stepper(_ year: ProjectionYear, projection: Projection) -> some View {
        let first = Double(projection.years.first?.year ?? year.year)
        let last = Double(projection.years.last?.year ?? year.year)
        return HStack(spacing: 8) {
            stepButton("chevron.left", "Previous year", -1)
            Slider(value: Binding(get: { Double(year.year) },
                                  set: { workspace.selectedYear = Int($0.rounded()) }),
                   in: first...max(first + 1, last), step: 1)
                .tint(Theme.ink)
                .accessibilityLabel("Year")
            stepButton("chevron.right", "Next year", 1)
        }
        .padding(.vertical, 12)
    }

    private func stepButton(_ symbol: String, _ label: String, _ step: Int) -> some View {
        Button { workspace.stepYear(by: step) } label: {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.ink2)
                .frame(width: 32, height: 30)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.line2))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    @ViewBuilder private func status(_ year: ProjectionYear) -> some View {
        if year.shortfall > 0 {
            Pill(text: "Short by \(Money.full(year.shortfall))", color: CheckInFormat.bad,
                 background: CheckInFormat.badBackground)
        } else if year.target > 0 {
            Pill(text: "Fully funded", color: CheckInFormat.good, background: CheckInFormat.goodBackground)
        } else {
            Pill(text: "Saving", color: Color(hex: 0x9A6200), background: Color(hex: 0xFFF3D6))
        }
    }

    private func details(_ year: ProjectionYear) -> some View {
        let owner = workspace.owner
        let household = owner == nil
        let owned = year.balances.filter { household || $0.owner == owner }
        let balances = owned.filter { $0.amount.magnitude >= 0.5 }
        let emptyCount = owned.count - balances.count
        let flow = year.cashFlow.owned(by: owner)
        let taxLines = year.taxLines(for: owner)
        let names = year.balances.map(\.accountName)
        return Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 5) {
            section("Net worth", year.netWorth(owner: owner))
            ForEach(balances, id: \.accountName) { balance in
                let index = names.firstIndex(of: balance.accountName) ?? 0
                line(balance.accountName, balance.amount, color: Theme.series[index % Theme.series.count],
                     detail: "\(balance.owner) · \(balance.type.rawValue)")
            }
            if emptyCount > 0 {
                GridRow {
                    Text(emptyCount == 1 ? "1 account empty" : "\(emptyCount) accounts empty")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.ink3)
                }
            }
            if year.homeValue > 0 {
                line(PropertySeries.home.name, year.homeValue(owner: owner), color: PropertySeries.home.color)
            }
            if year.mortgageBalance > 0 {
                line(PropertySeries.mortgage.name, -year.mortgageBalance(owner: owner), color: PropertySeries.mortgage.color)
            }
            if let estate = workspace.estateValues.first(where: { $0.year == year.year }) {
                section(BalanceChart.estateLabel, estate.amount)
                if year.year < workspace.plan.firstSpendingYear {
                    GridRow {
                        Text("High, because salary isn't counted in the tax.")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                            .gridCellColumns(2)
                    }
                }
            }
            section("Money in", flow.totalIn)
            ForEach(Array(flow.moneyIn.enumerated()), id: \.offset) { _, item in
                line(CashFlowSeries.label(item, showOwner: household), item.amount,
                     color: CashFlowSeries.series(of: item, out: false).color)
            }
            section("Money out", household ? flow.totalOut + flow.saved : flow.totalOut)
            ForEach(Array(flow.moneyOut.enumerated()), id: \.offset) { _, item in
                line(CashFlowSeries.label(item, showOwner: household), item.amount,
                     color: CashFlowSeries.series(of: item, out: true).color)
            }
            if household && flow.saved.magnitude >= 0.5 {
                line("Saved", flow.saved, color: Color(hex: 0xC9CED8))
            }
            let sources = year.depositSources(owner: owner)
            let depositColors = DepositColors.colors(workspace.projection)
            if !sources.isEmpty {
                section("Deposits", sources.reduce(0) { $0 + $1.total })
                ForEach(Array(sources.enumerated()), id: \.offset) { _, source in
                    DepositSourceRows(source: source, colors: depositColors)
                }
            }
            section("Tax detail", taxLines.reduce(0) { $0 + $1.amount })
            ForEach(taxLines, id: \.kind) { taxLine in
                line(taxLine.kind.label(in: workspace.plan.province), taxLine.amount, color: nil)
            }
        }
        .font(.system(size: 13))
    }

    @ViewBuilder private func section(_ title: String, _ total: Double) -> some View {
        Rectangle().fill(Theme.line).frame(height: 1).gridCellUnsizedAxes(.horizontal).padding(.top, 8)
        GridRow {
            Text(title).font(.system(size: 12, weight: .semibold))
            Text(Money.full(total)).fontWeight(.semibold).gridColumnAlignment(.trailing)
        }
    }

    /// `detail` is a smaller second line under the label, such as an Account's owner and type that year.
    private func line(_ label: String, _ amount: Double, color: Color?, detail: String? = nil) -> some View {
        GridRow {
            HStack(spacing: 7) {
                if let color { RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 9, height: 9) }
                VStack(alignment: .leading, spacing: 0) {
                    Text(label).foregroundStyle(Theme.ink2)
                    if let detail { Text(detail).font(.system(size: 11)).foregroundStyle(Theme.ink3) }
                }
            }
            Text(Money.full(amount)).fontWeight(.medium)
        }
    }
}

private struct Pill: View {
    let text: String
    let color: Color
    let background: Color

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .fixedSize(horizontal: false, vertical: true)
            .background(background, in: Capsule())
    }
}
