import Charts
import MapleNestEngine
import SwiftUI

/// How a balance chart stacks its bars: by Account Type group (the net worth view) or one colour per Account.
enum BalanceGrouping {
    case accountType
    case account
}

/// Groups Account Types into the chart's net worth series, as in the prototype.
enum NetWorthSeries: String, CaseIterable {
    case registered = "RRSP, RRIF and LIRA"
    case tfsa = "TFSA"
    case nonRegistered = "Non-registered"
    case cash = "Cash"

    init(_ type: AccountType) {
        switch type {
        case .rrsp, .spousalRRSP, .rrif, .lira, .lif: self = .registered
        case .tfsa, .fhsa: self = .tfsa
        case .nonRegistered: self = .nonRegistered
        case .cash: self = .cash
        }
    }

    var color: Color {
        switch self {
        case .registered: Theme.series[0]
        case .tfsa: Theme.series[1]
        case .nonRegistered: Theme.series[2]
        case .cash: Theme.cash
        }
    }
}

/// The Home and Mortgage series, as in the prototype: the Home stacks on the Accounts, the Mortgage
/// hangs below zero.
enum PropertySeries {
    static let home = ChartSeries(name: "Home", color: Color(hex: 0xB7894C))
    static let mortgage = ChartSeries(name: "Mortgage", color: Color(hex: 0x9AA3B5))
}

extension ProjectionYear {
    /// The Home and Mortgage belong to the Household, so one Spouse's view shows half of each.
    static func householdShare(owner: String?) -> Double { owner == nil ? 1 : 0.5 }

    /// The Home's value in `owner`'s view: all of it for both Spouses, half for one.
    func homeValue(owner: String?) -> Double { homeValue * Self.householdShare(owner: owner) }

    /// What is owed on the Mortgage in `owner`'s view: all of it for both Spouses, half for one.
    func mortgageBalance(owner: String?) -> Double { mortgageBalance * Self.householdShare(owner: owner) }

    /// Net worth in `owner`'s view: their Accounts plus their share of the Home, less their share of the Mortgage.
    func netWorth(owner: String?) -> Double {
        balances.filter { owner == nil || $0.owner == owner }.reduce(0) { $0 + $1.amount }
            + homeValue(owner: owner) - mortgageBalance(owner: owner)
    }
}

/// One stacked layer of the chart.
private struct Series: Identifiable {
    let id: String
    let color: Color
    /// The layer's amount in one year, already limited to the Spouse shown.
    let amount: (ProjectionYear) -> Double
    /// Whether the layer hangs below zero, like the Mortgage.
    var below = false
}

private struct Segment: Identifiable {
    let age: Int
    let series: Series
    let start: Double
    let end: Double
    var id: String { "\(age)-\(series.id)" }
}

/// The large year-by-year stacked bar chart of balances, keyed to the Reference Spouse's age.
/// `owner` limits it to one Spouse's Accounts; nil shows both.
struct BalanceChart: View {
    let projection: Projection
    let spouses: [Spouse]
    let grouping: BalanceGrouping
    let owner: String?
    /// The phases shaded behind the bars.
    var phases: [ChartPhase] = []
    /// Each year's Estate Value, drawn as a dashed line; empty for none.
    var estate: [YearlyEstate] = []
    /// The year open in the Year Detail panel, highlighted.
    var selectedYear: Int?
    /// Called with the Projection year clicked.
    var onSelect: ((Int) -> Void)?
    @State private var hoveredAge: Int?
    @State private var hoveredSegment: ChartSegment?

    private var spouseNames: [String] { spouses.map(\.name) }

    private var series: [Series] {
        let owner = self.owner
        func total(_ year: ProjectionYear, _ include: (AccountBalance) -> Bool) -> Double {
            year.balances.filter { (owner == nil || $0.owner == owner) && include($0) }.reduce(0) { $0 + $1.amount }
        }
        let accounts: [Series]
        switch grouping {
        case .accountType:
            accounts = NetWorthSeries.allCases.map { group in
                Series(id: group.rawValue, color: group.color) { total($0) { NetWorthSeries($0.type) == group } }
            }
        case .account:
            let names = projection.years.first?.balances.map(\.accountName) ?? []
            accounts = names.enumerated().map { i, name in
                Series(id: name, color: Theme.series[i % Theme.series.count]) { total($0) { $0.accountName == name } }
            }
        }
        return accounts + [
            Series(id: PropertySeries.home.name, color: PropertySeries.home.color) { $0.homeValue(owner: owner) },
            Series(id: PropertySeries.mortgage.name, color: PropertySeries.mortgage.color,
                   amount: { $0.mortgageBalance(owner: owner) }, below: true),
        ]
    }

    private var segments: [Segment] {
        let series = self.series
        return projection.years.flatMap { year -> [Segment] in
            var top = 0.0
            var bottom = 0.0
            return series.compactMap { s in
                let amount = s.amount(year)
                guard amount > 0 else { return nil }
                if s.below {
                    defer { bottom -= amount }
                    return Segment(age: year.ages[0], series: s, start: bottom - amount, end: bottom)
                }
                defer { top += amount }
                return Segment(age: year.ages[0], series: s, start: top, end: top + amount)
            }
        }
    }

    /// Whether the plan has a Home or Mortgage, so the net worth line differs from the stacked Accounts.
    private var hasProperty: Bool {
        projection.years.contains { $0.homeValue > 0 || $0.mortgageBalance > 0 }
    }

    private var presentSeries: [Series] {
        let present = Set(segments.map(\.series.id))
        return series.filter { present.contains($0.id) }
    }

    private var axis: YearAxis { YearAxis(projection.years) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Legend(items: presentSeries.map { ($0.id, $0.color) },
                   lines: (hasProperty ? [LegendLine(name: "Net worth")] : [])
                       + (estate.isEmpty ? [] : [LegendLine(name: Self.estateLabel, dash: Self.estateDash)]))
            chart
        }
    }

    static let estateLabel = "Estate value, after tax"
    private static let estateDash: [CGFloat] = [5, 4]

    private var chart: some View {
        let axis = self.axis
        return Chart {
            PhaseShading(phases: phases, axis: axis)
            SelectedYearBand(age: selectedYear.map(axis.age))
            hoverBand
            bars
            if hasProperty { netWorthLine }
            estateLine
            hoverTooltip
        }
        .chartXScale(domain: axis.domain)
        .chartXAxis { YearChartAxes.ages }
        .chartYAxis { YearChartAxes.money }
        .chartYScale(domain: ChartHeadroom.domain(
            low: min(segments.map(\.start).min() ?? 0, estate.map(\.amount).min() ?? 0),
            high: max(segments.map(\.end).max() ?? 0,
                      hasProperty ? (projection.years.map { $0.netWorth(owner: owner) }.max() ?? 0) : 0)))
        .chartOverlay { proxy in PhaseLabels(phases: phases, axis: axis, proxy: proxy).allowsHitTesting(false) }
        .chartOverlay { proxy in
            YearTracker(proxy: proxy, axis: axis, hoveredAge: $hoveredAge, onSelect: onSelect, bars: extents,
                        segments: segments.map {
                            ChartSegment(age: $0.age, series: $0.series.id, bottom: $0.start, top: $0.end)
                        },
                        hoveredSegment: $hoveredSegment)
        }
        .accessibilityLabel(grouping == .account ? "Balances by Account, by year" : "Net worth by year")
    }

    private var extents: [ChartBar] {
        Dictionary(grouping: segments, by: \.age).map { age, parts in
            ChartBar(age: age, bottom: min(0, parts.map(\.start).min() ?? 0), top: max(0, parts.map(\.end).max() ?? 0))
        }
    }

    @ChartContentBuilder private var hoverBand: some ChartContent {
        if let hoveredAge {
            RectangleMark(xStart: .value("Age", Double(hoveredAge) - 0.5),
                          xEnd: .value("Age", Double(hoveredAge) + 0.5))
                .foregroundStyle(Theme.ink.opacity(0.04))
        }
    }

    @ChartContentBuilder private var hoverTooltip: some ChartContent {
        if let hoveredAge, let year = projection.years.first(where: { $0.ages[0] == hoveredAge }),
           let bar = extents.first(where: { $0.age == hoveredAge }) {
            BarTooltipMark(bar: bar, axis: axis) {
                YearTooltip(year: year, series: series, owner: owner, spouseNames: spouseNames,
                            estate: estate.first { $0.year == year.year }?.amount,
                            hovered: hoveredSegment)
            }
        }
    }

    @ChartContentBuilder private var bars: some ChartContent {
        ForEach(segments) { segment in
            RectangleMark(
                xStart: .value("Age", Double(segment.age) - YearTracker.barHalfWidth),
                xEnd: .value("Age", Double(segment.age) + YearTracker.barHalfWidth),
                yStart: .value("Balance", segment.start),
                yEnd: .value("Balance", segment.end)
            )
            .foregroundStyle(segment.series.color)
        }
    }

    @ChartContentBuilder private var netWorthLine: some ChartContent {
        ForEach(projection.years) { year in
            LineMark(x: .value("Age", Double(year.ages[0])), y: .value("Net worth", year.netWorth(owner: owner)),
                     series: .value("Line", "Net worth"))
                .foregroundStyle(Theme.ink)
                .lineStyle(StrokeStyle(lineWidth: 2, lineJoin: .round))
        }
    }

    @ChartContentBuilder private var estateLine: some ChartContent {
        ForEach(estate) { year in
            LineMark(x: .value("Age", Double(axis.age(year.year))), y: .value("Estate value", year.amount),
                     series: .value("Line", "Estate value"))
                .foregroundStyle(Theme.ink)
                .lineStyle(StrokeStyle(lineWidth: 2, lineJoin: .round, dash: Self.estateDash))
        }
    }
}

/// The hovered year, broken down by the same series as the chart's legend.
private struct YearTooltip: View {
    let year: ProjectionYear
    let series: [Series]
    /// The Spouse shown, or nil for both.
    let owner: String?
    let spouseNames: [String]
    let estate: Double?
    let hovered: ChartSegment?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(YearText.title(year, spouseNames: spouseNames)).fontWeight(.semibold)
            ForEach(series.filter { $0.amount(year) >= 0.5 }) { s in
                TooltipSeriesRow(name: s.id, color: s.color, amount: s.below ? -s.amount(year) : s.amount(year),
                                 nameColor: Theme.ink2,
                                 highlighted: hovered?.series == s.id && hovered?.isBelow == s.below)
            }
            Divider()
            total("Net worth", year.netWorth(owner: owner))
            if let estate { total(BalanceChart.estateLabel, estate) }
        }
        .tooltipCard()
    }

    private func total(_ label: String, _ amount: Double) -> some View {
        HStack(spacing: 14) {
            Text(label)
            Spacer()
            Text(Money.full(amount)).fontWeight(.semibold)
        }
    }
}
