import MapleNestEngine
import SwiftUI

/// The colour of each Account that ever gets a deposit, on the deposits chart and in the Year Detail
/// panel's Deposits section. Only those Accounts take a colour, so a plan with many Accounts still
/// gets a different colour for each, and the colours stay put when the filter changes.
enum DepositColors {
    static func colors(_ projection: Projection) -> [String: Color] {
        let names = projection.years.first?.balances.map(\.accountName) ?? []
        let receiving = names.filter { name in
            projection.years.contains { year in year.deposits(owner: nil).contains { $0.accountName == name } }
        }
        return Dictionary(uniqueKeysWithValues: receiving.enumerated().map { i, name in
            (name, Theme.series[i % Theme.series.count])
        })
    }
}

/// Spending and goals: which Accounts the money coming in lands in each year, as stacked bars by
/// Account. Click a year to list, under the chart, where each deposit went and why it was split.
/// The detail stays in the card because the Year Detail panel would squeeze this screen's tables.
struct DepositsCard: View {
    @Environment(Workspace.self) private var workspace
    @State private var filter: DepositFilter = .oneTimeEvents
    @State private var selectedYear: Int?

    var body: some View {
        let projection = workspace.projection
        let owner = workspace.owner
        let colors = DepositColors.colors(projection)
        let names = projection.years.first?.balances.map(\.accountName) ?? []
        let series = names.compactMap { name in colors[name].map { ChartSeries(name: name, color: $0) } }
        let stacks = projection.years.map { year in
            YearStack(year: year, up: year.depositTotals(owner: owner, filter: filter).compactMap { total in
                series.first { $0.name == total.accountName }.map { ($0, total.amount) }
            })
        }
        let anything = stacks.contains { !$0.up.isEmpty }
        Card {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    CardTitle(title: "Where the money goes",
                          subtitle: filter == .oneTimeEvents
                              ? "Which Accounts each incoming One-time Event lands in. MapleNest fills each Account's Contribution Room in the Allocation order, then puts the rest in the next one."
                              : "Every deposit by Account: savings, reinvested refunds, incoming One-time Events and any surplus saved in retirement, placed in the Allocation order within Contribution Room.")
                }
                Spacer()
                WhoFilter()
                Segmented(options: [(DepositFilter.oneTimeEvents, "One-time Events"), (DepositFilter.all, "All deposits")],
                          selection: $filter, label: "Deposits shown")
            }
            if anything {
                StackedYearChart(
                    stacks: stacks, series: series, phases: workspace.phases,
                    spouseNames: workspace.plan.spouses.map(\.name), selectedYear: selectedYear,
                    onSelect: { selectedYear = selectedYear == $0 ? nil : $0 },
                    accessibilityLabel: "Deposits by Account, by year"
                )
                .frame(height: 300)
                if let selectedYear, let year = projection.years.first(where: { $0.year == selectedYear }) {
                    yearDetail(year, owner: owner, colors: colors)
                }
            } else {
                Text(filter == .oneTimeEvents ? "No incoming One-time Events land in an Account in this plan."
                                              : "Nothing is deposited in this plan.")
                    .foregroundStyle(Theme.ink3)
                    .frame(maxWidth: .infinity, minHeight: 80)
            }
        }
    }

    private func yearDetail(_ year: ProjectionYear, owner: String?, colors: [String: Color]) -> some View {
        let sources = year.depositSources(owner: owner, filter: filter)
        return VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(Theme.line).frame(height: 1)
            HStack {
                Text(YearText.title(year, spouseNames: workspace.plan.spouses.map(\.name))).fontWeight(.semibold)
                Spacer()
                Button("Close") { selectedYear = nil }.buttonStyle(.plain).foregroundStyle(Theme.ink2)
            }
            if sources.isEmpty {
                Text("Nothing deposited this year.").foregroundStyle(Theme.ink3)
            } else {
                Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 5) {
                    ForEach(Array(sources.enumerated()), id: \.offset) { _, source in
                        DepositSourceRows(source: source, colors: colors)
                    }
                }
                .frame(maxWidth: 520, alignment: .leading)
            }
        }
        .font(.system(size: 13))
        .monospacedDigit()
        .padding(.top, 6)
    }
}

/// A year's deposits, in the card and the Year Detail panel's Deposits section: each piece of money that came in, the Accounts it went
/// to, and why it was split.
struct DepositSourceRows: View {
    let source: DepositSource
    let colors: [String: Color]

    var body: some View {
        GridRow {
            Text(Self.title(source)).foregroundStyle(Theme.ink2)
            Text(Money.full(source.total)).fontWeight(.medium).gridColumnAlignment(.trailing)
        }
        ForEach(source.placements, id: \.accountName) { placement in
            GridRow {
                HStack(spacing: 7) {
                    RoundedRectangle(cornerRadius: 2).fill(colors[placement.accountName] ?? Theme.ink3)
                        .frame(width: 9, height: 9)
                    Text(placement.accountName).foregroundStyle(Theme.ink2)
                }
                .padding(.leading, 12)
                Text(Money.full(placement.amount)).foregroundStyle(Theme.ink2)
            }
        }
        if let note = source.overflowNote {
            Text(note)
                .font(.system(size: 11))
                .foregroundStyle(Theme.ink3)
                .padding(.leading, 12)
                .fixedSize(horizontal: false, vertical: true)
                .gridCellColumns(2)
        }
    }

    static func title(_ source: DepositSource) -> String {
        switch source.kind {
        case .surplusSaved: "Surplus saved"
        case .taxRefund: "Tax refunds reinvested"
        default: source.label
        }
    }
}
