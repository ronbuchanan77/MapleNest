import Charts
import MapleNestEngine
import SwiftUI

/// Overview: the headline answer, the large year-by-year net worth chart and Opportunities. Each thing
/// is said once (UX review B4): the header strip carries the key numbers, and the year-by-year table
/// lives on Results > Year by year.
struct OverviewScreen: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let projection = workspace.projection
        let spouses = workspace.plan.spouses
        VStack(alignment: .leading, spacing: 14) {
            RoomReminder()
            HStack(alignment: .bottom, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Headline.title(projection, plan: workspace.plan) ?? "Net worth, year by year")
                        .font(.system(size: 24, weight: .semibold))
                        .tracking(-0.48)
                    // Blank while the affordable amount is worked out, so the chart doesn't move.
                    Text(workspace.plan.spendingPhases.isEmpty
                         ? "Add a spending phase to see if your money lasts."
                         : Headline.detail(projection, plan: workspace.plan) ?? " ")
                        .foregroundStyle(Theme.ink2)
                }
            }
            .padding(.bottom, 2)
            Card {
                if workspace.plan.spouses.count > 1 {
                    HStack {
                        Spacer()
                        WhoFilter()
                    }
                    .padding(.bottom, 8)
                }
                BalanceChart(projection: projection, spouses: spouses, grouping: .accountType, owner: workspace.owner,
                             phases: workspace.phases, selectedYear: workspace.selectedYear,
                             onSelect: { workspace.selectedYear = $0 })
                    .containerRelativeFrame(.vertical) { height, _ in max(420, height - 300) }
            }
            OpportunitiesCard()
        }
    }
}

/// The one Spouse / Both filter, shown when there are two, for charts (a view setting, not an engine input).
struct WhoFilter: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        @Bindable var workspace = workspace
        if workspace.plan.spouses.count > 1 {
            Segmented(
                options: workspace.plan.spouses.map { (Optional($0.name), $0.name) } + [(nil, "Both")],
                selection: $workspace.owner,
                label: "Whose money"
            )
        }
    }
}

struct Legend: View {
    let items: [(String, Color)]

    var body: some View {
        HStack(spacing: 14) {
            ForEach(items.indices, id: \.self) { i in
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 3).fill(items[i].1).frame(width: 10, height: 10)
                    Text(items[i].0)
                }
            }
        }
        .font(.system(size: 12.5))
        .foregroundStyle(Theme.ink2)
    }
}
