import MapleNestEngine
import SwiftUI

/// Results > Year by year: the engine's Projection, one row per year, full width (UX review B5).
/// The header row stays at the top and the Year column stays at the left while the table scrolls.
/// Columns come in groups: Ages, Balances, Money in, Money out and Tax. Account groups expand to
/// show their Accounts.
struct YearByYearScreen: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom, spacing: 16) {
                ScreenTitle(title: "Year by year",
                            lead: "Every year of the plan, in the dollars chosen above. Click an account group to see its accounts.")
                Spacer()
                WhoFilter()
            }
            Card {
                ProjectionTable(projection: workspace.projection,
                                spouseNames: workspace.plan.spouses.map(\.name),
                                owner: workspace.owner)
                    .containerRelativeFrame(.vertical) { height, _ in max(420, height - 230) }
            }
        }
    }
}

/// The Projection as a table with a sticky header row and a sticky Year column.
struct ProjectionTable: View {
    let projection: Projection
    let spouseNames: [String]
    /// Limits the table to one Spouse's Accounts; nil shows both.
    var owner: String? = nil
    @State private var expanded: Set<AccountGroup> = []
    /// How far the table is scrolled sideways, so the Year column can stay put.
    @State private var scrollX: CGFloat = 0

    private let yearWidth: CGFloat = 64
    private let ageWidth: CGFloat = 72
    private let amountWidth: CGFloat = 116
    private let rowHeight: CGFloat = 34

    private var hasHome: Bool { projection.years.contains { $0.homeValue > 0 } }
    private var hasMortgage: Bool { projection.years.contains { $0.mortgageBalance > 0 } }
    private var groups: [AccountGroup] { projection.years.first?.groups(owner: owner) ?? [] }

    private func accountNames(in group: AccountGroup) -> [String] {
        projection.years.first?.balances(in: group, owner: owner).map(\.accountName) ?? []
    }

    /// One column group: its title and how many amount columns it spans.
    private struct ColumnGroup {
        let title: String
        let width: CGFloat
    }

    private var balanceColumns: Int {
        groups.reduce(0) { $0 + 1 + (expanded.contains($1) ? accountNames(in: $1).count : 0) }
            + (hasHome ? 1 : 0) + (hasMortgage ? 1 : 0) + 1
    }

    private var columnGroups: [ColumnGroup] {
        var result = [ColumnGroup(title: "Ages", width: ageWidth * CGFloat(spouseNames.count)),
                      ColumnGroup(title: "Balances", width: amountWidth * CGFloat(balanceColumns))]
        if owner == nil {
            result.append(ColumnGroup(title: "Money in", width: amountWidth * 2))
            result.append(ColumnGroup(title: "Money out", width: amountWidth * 2))
        }
        result.append(ColumnGroup(title: "Tax", width: amountWidth * CGFloat(spouseNames.count)))
        return result
    }

    var body: some View {
        ScrollView([.horizontal, .vertical]) {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                Section {
                    ForEach(projection.years) { year in
                        row(year)
                    }
                } header: {
                    header
                }
            }
            .font(.system(size: 13.5))
            .monospacedDigit()
        }
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            max(0, geometry.contentOffset.x + geometry.contentInsets.leading)
        } action: { _, x in
            scrollX = x
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Color.clear.frame(width: yearWidth)
                ForEach(columnGroups.indices, id: \.self) { i in
                    let group = columnGroups[i]
                    VStack(alignment: .leading, spacing: 3) {
                        Text(group.title)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.ink3)
                            .textCase(.uppercase)
                        Rectangle().fill(Theme.line2).frame(height: 1)
                    }
                    .padding(.horizontal, 8)
                    .frame(width: group.width, alignment: .leading)
                }
            }
            .padding(.top, 4)
            HStack(spacing: 0) {
                stickyYear(Text("Year").fontWeight(.medium).foregroundStyle(Theme.ink2))
                ForEach(spouseNames, id: \.self) { headerCell("\($0)'s age", width: ageWidth) }
                ForEach(groups, id: \.self) { group in
                    groupHeader(group)
                    if expanded.contains(group) {
                        ForEach(accountNames(in: group), id: \.self) { headerCell($0, width: amountWidth) }
                    }
                }
                if hasHome { headerCell("Home", width: amountWidth) }
                if hasMortgage { headerCell("Mortgage", width: amountWidth) }
                headerCell("Net worth", width: amountWidth)
                if owner == nil {
                    headerCell("Saved", width: amountWidth)
                    headerCell("One-time", width: amountWidth)
                    headerCell("Spending target", width: amountWidth)
                    headerCell("Shortfall", width: amountWidth)
                }
                ForEach(spouseNames, id: \.self) { headerCell("\($0)'s tax", width: amountWidth) }
            }
            .frame(minHeight: rowHeight)
            Rectangle().fill(Theme.line2).frame(height: 1)
        }
        .background(Theme.card)
    }

    private func headerCell(_ text: String, width: CGFloat) -> some View {
        Text(text)
            .fontWeight(.medium)
            .foregroundStyle(Theme.ink2)
            .lineLimit(2)
            .multilineTextAlignment(.trailing)
            .help(text)
            .padding(.horizontal, 8)
            .frame(width: width, alignment: .trailing)
    }

    /// The heading over a group's total, which expands and collapses the group.
    private func groupHeader(_ group: AccountGroup) -> some View {
        let isExpanded = expanded.contains(group)
        return Button {
            expanded.formSymmetricDifference([group])
        } label: {
            HStack(spacing: 4) {
                Spacer(minLength: 0)
                Image(systemName: isExpanded ? "chevron.down" : "chevron.right").imageScale(.small)
                Text(isExpanded ? "\(group.rawValue) total" : group.rawValue)
                    .fontWeight(.medium)
                    .lineLimit(2)
                    .multilineTextAlignment(.trailing)
            }
            .foregroundStyle(Theme.ink2)
            .padding(.horizontal, 8)
            .frame(width: amountWidth, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(group.rawValue) accounts")
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
    }

    // MARK: Rows

    private func row(_ year: ProjectionYear) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                stickyYear(Text(String(year.year)))
                ForEach(year.ages.indices, id: \.self) { cell(Text("\(year.ages[$0])"), width: ageWidth) }
                ForEach(groups, id: \.self) { group in
                    cell(Text(Money.full(year.total(of: group, owner: owner))))
                    if expanded.contains(group) {
                        ForEach(year.balances(in: group, owner: owner), id: \.accountName) {
                            cell(Text(Money.full($0.amount)).foregroundStyle(Theme.ink2))
                        }
                    }
                }
                if hasHome { cell(Text(Money.full(year.homeValue(owner: owner)))) }
                if hasMortgage { amountOrDash(-year.mortgageBalance(owner: owner)) }
                cell(Text(Money.full(year.netWorth(owner: owner))).fontWeight(.medium))
                if owner == nil {
                    amountOrDash(year.contributions)
                    amountOrDash(year.oneTimeEvents)
                    amountOrDash(year.target)
                    if year.shortfall > 0 {
                        cell(Text(Money.full(year.shortfall)).foregroundStyle(CheckInFormat.bad))
                    } else {
                        cell(Text("–").foregroundStyle(Theme.ink3))
                    }
                }
                ForEach(year.taxes, id: \.spouseName) { cell(Text(Money.full($0.tax.total))) }
            }
            .frame(height: rowHeight)
            Rectangle().fill(Theme.line).frame(height: 1)
        }
    }

    /// A Year cell that stays at the left edge while the rest of the row scrolls under it.
    private func stickyYear<Label: View>(_ label: Label) -> some View {
        label
            .padding(.horizontal, 8)
            .frame(width: yearWidth, height: rowHeight, alignment: .leading)
            .background(Theme.card)
            .overlay(alignment: .trailing) {
                if scrollX > 0 { Rectangle().fill(Theme.line2).frame(width: 1) }
            }
            .offset(x: scrollX)
            .zIndex(1)
    }

    private func cell<Content: View>(_ content: Content, width: CGFloat? = nil) -> some View {
        content
            .lineLimit(1)
            .padding(.horizontal, 8)
            .frame(width: width ?? amountWidth, alignment: .trailing)
    }

    @ViewBuilder private func amountOrDash(_ amount: Double) -> some View {
        if amount == 0 { cell(Text("–").foregroundStyle(Theme.ink3)) } else { cell(Text(Money.full(amount))) }
    }
}
