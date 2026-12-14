import MapleNestEngine
import SwiftUI

/// Analysis > Net worth: per-Account balances, the Home and the Mortgage over time, with the total.
struct NetWorthScreen: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let projection = workspace.projection
        let plan = workspace.plan
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom, spacing: 16) {
                ScreenTitle(title: "Net worth",
                            lead: "Every Account, the Home and the Mortgage through retirement. Hover any year for its values, or click it for the detail.")
                Spacer()
                WhoFilter()
            }
            Card {
                BalanceChart(projection: projection, spouses: plan.spouses, grouping: .account, owner: workspace.owner,
                             phases: workspace.phases, selectedYear: workspace.selectedYear,
                             onSelect: { workspace.selectedYear = $0 })
                    .containerRelativeFrame(.vertical) { height, _ in max(380, height - 330) }
            }
            HStack(spacing: 14) {
                if let first = projection.years.first {
                    stat("Net worth today", first)
                }
                if let retirement = plan.spouses.map(\.retirementDate.year).max(),
                   let year = projection.years.first(where: { $0.year == retirement }) {
                    stat(plan.spouses.count > 1 ? "When you have both retired" : "When you retire", year)
                }
                if let last = projection.years.last {
                    stat("At the end of the plan", last)
                }
            }
        }
    }

    private func stat(_ label: String, _ year: ProjectionYear) -> some View {
        let total = year.netWorth(owner: workspace.owner)
        let ages = zip(workspace.plan.spouses.map(\.name), year.ages).map { "\($0) \($1)" }.joined(separator: ", ")
        return Card {
            Text(label).foregroundStyle(Theme.ink3)
            Text(Money.short(total)).font(.system(size: 24, weight: .semibold))
            Text("\(String(year.year)), \(ages)").foregroundStyle(Theme.ink3)
        }
        .monospacedDigit()
    }
}
