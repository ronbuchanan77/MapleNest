import Charts
import MapleNestEngine
import SwiftUI

/// Overview: the headline answer, the large year-by-year net worth chart, "Will our money last?",
/// Opportunities, then the Projection table it is all drawn from.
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
                    Text(Headline.detail(projection, plan: workspace.plan)
                         ?? "Every Account from today until the end of the plan, with what you keep saving and your One-time Events. Hover any year for its values.")
                        .foregroundStyle(Theme.ink2)
                }
                Spacer()
                WhoFilter()
            }
            .padding(.bottom, 2)
            Card {
                BalanceChart(projection: projection, spouses: spouses, grouping: .accountType, owner: workspace.owner,
                             phases: workspace.phases, selectedYear: workspace.selectedYear,
                             onSelect: { workspace.selectedYear = $0 })
                    .containerRelativeFrame(.vertical) { height, _ in max(420, height - 300) }
            }
            AnswerCard()
            OpportunitiesCard()
            ProjectionTable(projection: projection, spouseNames: spouses.map(\.name), owner: workspace.owner)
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

/// The engine's Projection, one row per year. The Account columns are folded into Account Groups:
/// each shows its total, and its Accounts when expanded.
struct ProjectionTable: View {
    let projection: Projection
    let spouseNames: [String]
    /// Limits the table to one Spouse's Accounts; nil shows both.
    var owner: String? = nil
    @State private var expanded: Set<AccountGroup> = []

    private var hasHome: Bool { projection.years.contains { $0.homeValue > 0 } }
    private var hasMortgage: Bool { projection.years.contains { $0.mortgageBalance > 0 } }

    private var groups: [AccountGroup] { projection.years.first?.groups(owner: owner) ?? [] }

    private func accountNames(in group: AccountGroup) -> [String] {
        projection.years.first?.balances(in: group, owner: owner).map(\.accountName) ?? []
    }

    var body: some View {
        Card {
            Text("Projection").font(.system(size: 14, weight: .semibold))
            Text("Every year from the engine, in the dollars chosen above. Click a group to see its Accounts.")
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.ink2)
                .padding(.bottom, 10)
            ScrollView(.horizontal) {
                Grid(alignment: .trailing, horizontalSpacing: 20, verticalSpacing: 0) {
                    GridRow {
                        header("Year").gridColumnAlignment(.leading)
                        ForEach(spouseNames, id: \.self) { header("\($0)'s age") }
                        ForEach(groups, id: \.self) { group in
                            groupHeader(group)
                            if expanded.contains(group) {
                                ForEach(accountNames(in: group), id: \.self) { header($0) }
                            }
                        }
                        if owner == nil {
                            header("Saved")
                            header("One-time")
                        }
                        if hasHome { header("Home") }
                        if hasMortgage { header("Mortgage") }
                        header("Net worth")
                        ForEach(spouseNames, id: \.self) { header("\($0)'s tax") }
                        if owner == nil {
                            header("Spending target")
                            header("Shortfall")
                        }
                    }
                    .padding(.vertical, 8)
                    Rectangle().fill(Theme.line2).frame(height: 1).gridCellUnsizedAxes(.horizontal)
                    ForEach(projection.years) { year in
                        GridRow {
                            Text(String(year.year))
                            ForEach(year.ages.indices, id: \.self) { Text("\(year.ages[$0])") }
                            ForEach(groups, id: \.self) { group in
                                Text(Money.full(year.total(of: group, owner: owner)))
                                if expanded.contains(group) {
                                    ForEach(year.balances(in: group, owner: owner), id: \.accountName) {
                                        Text(Money.full($0.amount)).foregroundStyle(Theme.ink2)
                                    }
                                }
                            }
                            if owner == nil {
                                amountOrDash(year.contributions)
                                amountOrDash(year.oneTimeEvents)
                            }
                            if hasHome { Text(Money.full(year.homeValue(owner: owner))) }
                            if hasMortgage { amountOrDash(-year.mortgageBalance(owner: owner)) }
                            Text(Money.full(year.netWorth(owner: owner))).fontWeight(.medium)
                            ForEach(year.taxes, id: \.spouseName) { Text(Money.full($0.tax.total)) }
                            if owner == nil {
                                amountOrDash(year.target)
                                if year.shortfall > 0 {
                                    Text(Money.full(year.shortfall)).foregroundStyle(CheckInFormat.bad)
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

    @ViewBuilder private func amountOrDash(_ amount: Double) -> some View {
        if amount == 0 { Text("–").foregroundStyle(Theme.ink3) } else { Text(Money.full(amount)) }
    }

    private func header(_ text: String) -> some View {
        Text(text).fontWeight(.medium).foregroundStyle(Theme.ink2)
    }

    /// The heading over a group's total, which expands and collapses the group.
    private func groupHeader(_ group: AccountGroup) -> some View {
        let isExpanded = expanded.contains(group)
        return Button {
            expanded.formSymmetricDifference([group])
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isExpanded ? "chevron.down" : "chevron.right").imageScale(.small)
                header(isExpanded ? "\(group.rawValue) total" : group.rawValue)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(group.rawValue) accounts")
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
    }
}
