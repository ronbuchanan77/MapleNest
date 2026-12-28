import MapleNestEngine
import SwiftUI

/// The Cash Flow chart's series, grouped as in the prototype: benefits, withdrawals by Account Type,
/// One-time Events and savings in; spending, Spending Goals, Mortgage, tax and One-time Events out.
/// Money out uses quiet but distinct tones (slate, plum, teal, brown) and short names so the legend fits one line.
enum CashFlowSeries {
    static let savings = ChartSeries(name: "Savings", color: Color(hex: 0x9DC8F7))
    static let cpp = ChartSeries(name: "CPP", color: Theme.series[0])
    static let oas = ChartSeries(name: "OAS", color: Theme.series[1])
    static let pension = ChartSeries(name: "Pensions", color: Theme.series[5])
    static let registered = ChartSeries(name: "RRSP and RRIF", color: Theme.series[2])
    static let tfsa = ChartSeries(name: "TFSA", color: Theme.series[3])
    static let nonRegistered = ChartSeries(name: "Non-registered", color: Theme.series[4])
    static let cash = ChartSeries(name: "Cash", color: Theme.cash)
    static let eventIn = ChartSeries(name: "One-time in", color: Theme.series[6])
    static let spending = ChartSeries(name: "Spending", color: Color(hex: 0x5B7088))
    static let goals = ChartSeries(name: "Goals", color: Color(hex: 0x8A6B8F))
    static let mortgage = ChartSeries(name: "Mortgage", color: Color(hex: 0x5F9591))
    static let tax = ChartSeries(name: "Tax", color: Color(hex: 0x8F6F52))
    static let eventOut = ChartSeries(name: "One-time out", color: Color(hex: 0xA7ADBA))

    static let moneyIn = [savings, cpp, oas, pension, registered, tfsa, nonRegistered, cash, eventIn]
    static let moneyOut = [spending, goals, mortgage, tax, eventOut]

    /// The series an item belongs to.
    static func series(of item: CashFlowItem, out: Bool) -> ChartSeries {
        switch item.kind {
        case .savings, .taxRefund: savings
        case .cpp: cpp
        case .oas: oas
        case .workplacePension: pension
        case .withdrawal, .minimumWithdrawal:
            switch item.accountType.map(NetWorthSeries.init) {
            case .tfsa: tfsa
            case .nonRegistered: nonRegistered
            case .cash: cash
            default: registered
            }
        case .oneTimeEvent: out ? eventOut : eventIn
        case .spending: spending
        case .spendingGoal: goals
        case .mortgage: mortgage
        case .tax: tax
        }
    }

    /// Items added up by series, in legend order.
    static func totals(_ items: [CashFlowItem], out: Bool) -> [(series: ChartSeries, amount: Double)] {
        (out ? moneyOut : moneyIn).compactMap { s in
            let amount = items.filter { series(of: $0, out: out) == s }.reduce(0) { $0 + $1.amount }
            return amount > 0 ? (s, amount) : nil
        }
    }

    /// How an item reads in the Year Detail panel and the table: "From Alex RRSP", "Alex's CPP".
    static func label(_ item: CashFlowItem, showOwner: Bool) -> String {
        switch item.kind {
        case .withdrawal: return "From \(item.label)"
        case .minimumWithdrawal: return "Minimum from \(item.label)"
        case .savings, .oneTimeEvent, .spending, .spendingGoal, .mortgage: return item.label
        case .tax:
            guard showOwner, let owner = item.owner else { return "Tax" }
            return "\(owner)'s tax"
        case .cpp, .oas, .workplacePension, .taxRefund:
            guard showOwner, let owner = item.owner else { return item.label }
            return "\(owner)'s \(item.label)"
        }
    }
}

/// Results > Cash flow: money in by source above the line, money out below, with a net line. A
/// third view shows which Accounts each year's deposits land in.
struct CashFlowScreen: View {
    @Environment(Workspace.self) private var workspace
    @State private var showing: Showing = .chart

    enum Showing: Hashable { case chart, deposits, table }

    var body: some View {
        let projection = workspace.projection
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom, spacing: 16) {
                ScreenTitle(title: "Cash flow",
                            lead: "Salary isn't included, so only savings show before retirement.")
                Spacer()
                WhoFilter()
                Segmented(options: [(Showing.chart, "Chart"), (Showing.deposits, "Deposits"), (Showing.table, "Table")],
                          selection: $showing,
                          label: "Show as")
            }
            // Deposits do split by person, so the note would be wrong there.
            if workspace.owner != nil && showing != .deposits {
                Text("Spending, the Mortgage, savings and One-time Events show only under Both.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.ink2)
            }
            switch showing {
            case .chart:
                Card {
                    CashFlowChart(projection: projection)
                        .containerRelativeFrame(.vertical) { height, _ in max(380, height - 330) }
                }
            case .deposits:
                DepositsCard()
            case .table:
                CashFlowTable(projection: projection, owner: workspace.owner,
                              spouseNames: workspace.plan.spouses.map(\.name))
            }
        }
    }
}

/// The yearly Cash Flow bars, filtered to the chosen Spouse. Used on the Cash flow screen and the Overview.
struct CashFlowChart: View {
    @Environment(Workspace.self) private var workspace
    let projection: Projection

    var body: some View {
        let owner = workspace.owner
        let stacks = projection.years.map { year in
            let flow = year.cashFlow.owned(by: owner)
            return YearStack(year: year, up: CashFlowSeries.totals(flow.moneyIn, out: false),
                             down: CashFlowSeries.totals(flow.moneyOut, out: true), line: flow.net)
        }
        StackedYearChart(
            stacks: stacks, series: CashFlowSeries.moneyIn + CashFlowSeries.moneyOut, phases: workspace.spendingBands,
            spouseNames: workspace.plan.spouses.map(\.name), lineLabel: "Net", selectedYear: workspace.selectedYear,
            onSelect: { workspace.selectedYear = $0 }, accessibilityLabel: "Cash flow by year"
        )
    }
}

/// The Cash Flow as a table, one row per year.
private struct CashFlowTable: View {
    let projection: Projection
    let owner: String?
    let spouseNames: [String]

    var body: some View {
        let columnsIn = CashFlowSeries.moneyIn.filter { s in
            projection.years.contains { year in
                CashFlowSeries.totals(year.cashFlow.owned(by: owner).moneyIn, out: false).contains { $0.series == s }
            }
        }
        let columnsOut = CashFlowSeries.moneyOut.filter { s in
            projection.years.contains { year in
                CashFlowSeries.totals(year.cashFlow.owned(by: owner).moneyOut, out: true).contains { $0.series == s }
            }
        }
        Card {
            ScrollView(.horizontal) {
                Grid(alignment: .trailing, horizontalSpacing: 18, verticalSpacing: 0) {
                    GridRow {
                        header("Year").gridColumnAlignment(.leading)
                        header("Ages")
                        ForEach(columnsIn, id: \.name) { header($0.name) }
                        ForEach(columnsOut, id: \.name) { header($0.name) }
                        header("Net")
                        if owner == nil { header("Shortfall") }
                    }
                    .padding(.vertical, 8)
                    Rectangle().fill(Theme.line2).frame(height: 1).gridCellUnsizedAxes(.horizontal)
                    ForEach(projection.years) { year in
                        let flow = year.cashFlow.owned(by: owner)
                        let ins = CashFlowSeries.totals(flow.moneyIn, out: false)
                        let outs = CashFlowSeries.totals(flow.moneyOut, out: true)
                        GridRow {
                            Text(String(year.year))
                            Text(year.ages.map(String.init).joined(separator: "/"))
                            ForEach(columnsIn, id: \.name) { s in amount(ins.first { $0.series == s }?.amount ?? 0) }
                            ForEach(columnsOut, id: \.name) { s in amount(outs.first { $0.series == s }?.amount ?? 0) }
                            Text(Money.full(flow.net)).fontWeight(.medium)
                            if owner == nil {
                                if year.shortfall > 0 {
                                    Text(Money.short(year.shortfall)).foregroundStyle(CheckInFormat.bad)
                                } else {
                                    Text("–").foregroundStyle(Theme.ink3)
                                }
                            }
                        }
                        .padding(.vertical, 9)
                        Rectangle().fill(Theme.line).frame(height: 1).gridCellUnsizedAxes(.horizontal)
                    }
                }
                .font(.system(size: 13.5))
                .monospacedDigit()
            }
        }
    }

    @ViewBuilder private func amount(_ value: Double) -> some View {
        if value.magnitude < 0.5 { Text("–").foregroundStyle(Theme.ink3) } else { Text(Money.short(value)) }
    }

    private func header(_ text: String) -> some View {
        Text(text).fontWeight(.medium).foregroundStyle(Theme.ink2)
    }
}
