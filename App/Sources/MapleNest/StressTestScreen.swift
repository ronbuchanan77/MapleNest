import Charts
import MapleNestEngine
import SwiftUI

/// Results > Stress test: the Success Rate and a fan chart of net worth across many simulated markets.
struct StressTestScreen: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let stress = workspace.stressTest
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom, spacing: 16) {
                ScreenTitle(
                    title: "Stress test",
                    lead: "The plan is run \(StressTest.defaultRuns.formatted()) times with returns that vary each year. Success means all spending is funded."
                )
                Spacer()
                // UX review B3: volatility and the stock share are assumptions, so they live on the Assumptions page.
                Button("Change assumptions") { workspace.screen = .assumptions }
                    .buttonStyle(OutlineButtonStyle())
            }
            if let stress {
                StressResults(stress: stress, hasSpending: !workspace.plan.spendingPhases.isEmpty
                              || !workspace.plan.spendingGoals.isEmpty)
            } else {
                Card {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text("Running the stress test…").foregroundStyle(Theme.ink2)
                    }
                    .frame(maxWidth: .infinity, minHeight: 200)
                }
            }
        }
    }
}

private struct StressResults: View {
    @Environment(Workspace.self) private var workspace
    let stress: StressTest
    let hasSpending: Bool

    var body: some View {
        let markets = workspace.badMarkets
        let selected = markets.flatMap { workspace.marketPick.result(in: $0) }
        let last = stress.years.last
        // UX review C12: name the end of the plan by its year, not one person's age.
        let end = last.map { "end of plan (\(String($0.year)))" } ?? "the end of the plan"
        HStack(spacing: 14) {
            Card {
                Text("Success rate").foregroundStyle(Theme.ink3)
                // Beside the number, so this card stays the same height as the other two.
                HStack(spacing: 10) {
                    if let rate = stress.successRate {
                        Text(Headline.percent(rate)).font(.system(size: 30, weight: .semibold))
                        StrengthPill(rate: rate)
                    } else {
                        Text("—").font(.system(size: 30, weight: .semibold)).foregroundStyle(Theme.line2)
                        if !hasSpending { Text("Add a Spending Phase to see it").foregroundStyle(Theme.ink3) }
                    }
                }
            }
            stat("Typical net worth, \(end)", last?.median)
            stat("Worst 10%, \(end)", last?.p10)
        }
        .monospacedDigit()
        Card {
            CardTitle(title: "Range of net worth")
            FanChart(stress: stress, spouseNames: workspace.plan.spouses.map(\.name), badMarket: selected)
                // Leaves room for the Bad Markets, so a row and the line it draws are on screen together.
                .containerRelativeFrame(.vertical) { height, _ in max(240, height - 694) }
        }
        BadMarketsCard(results: markets, plan: workspace.projection, hasSpending: hasSpending,
                       selected: selected?.market) { market in
            workspace.marketPick = market.map(MarketPick.market) ?? .none
        }
    }

    private func stat(_ label: String, _ amount: Double?) -> some View {
        Card {
            Text(label).foregroundStyle(Theme.ink3)
            Text(amount.map(Money.short) ?? "—").font(.system(size: 30, weight: .semibold))
        }
    }
}

/// Which Bad Market the fan chart draws: the hardest on the plan until one is clicked, and none once that is
/// clicked again.
enum MarketPick: Equatable {
    case worst
    case none
    case market(BadMarket)

    func result(in results: [BadMarketResult]) -> BadMarketResult? {
        switch self {
        case .worst: results.worst
        case .none: nil
        case .market(let market): results.first { $0.market == market }
        }
    }
}

/// Strong at 85% or more, Watch from 70%, otherwise At risk, as in the prototype.
private struct StrengthPill: View {
    let rate: Double

    var body: some View {
        let (text, color, background): (String, Color, Color) =
            rate >= 0.85 ? ("Strong", CheckInFormat.good, CheckInFormat.goodBackground)
            : rate >= 0.70 ? ("Watch", FanChart.warn, FanChart.warnBackground)
            : ("At risk", CheckInFormat.bad, CheckInFormat.badBackground)
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background(background, in: Capsule())
    }
}

/// Net worth percentiles by the Reference Spouse's age: the 10th to 90th and 25th to 75th bands and the median.
struct FanChart: View {
    let stress: StressTest
    let spouseNames: [String]
    /// The Bad Market drawn over the bands, if one is picked.
    var badMarket: BadMarketResult?
    @State private var hoveredAge: Int?

    static let outer = Color(hex: 0xCCE3FD)
    static let inner = Color(hex: 0x84B9F3)
    static let typical = Color(hex: 0x0E3D7E)
    /// Dark enough to follow across both bands, and dashed to stand apart from the typical line.
    static let badMarket = Color(hex: 0x9E3D00)
    static let badMarketDash: [CGFloat] = [5, 4]
    static let warn = Color(hex: 0x9A6200)
    static let warnBackground = Color(hex: 0xFFF3D6)

    private var axis: YearAxis { YearAxis(stress.years) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Legend(items: [("80% of outcomes", Self.outer), ("50% of outcomes", Self.inner)],
                   lines: [LegendLine(name: "Typical", color: Self.typical)]
                       + (badMarket.map { [LegendLine(name: $0.market.title, dash: Self.badMarketDash, color: Self.badMarket)] } ?? []))
            chart
        }
    }

    private var chart: some View {
        let axis = self.axis
        return Chart {
            ForEach(stress.years) { year in
                AreaMark(x: .value("Age", Double(year.ages[0])), yStart: .value("Low", year.p10),
                         yEnd: .value("High", year.p90), series: .value("Band", "80%"))
                    .foregroundStyle(Self.outer)
            }
            ForEach(stress.years) { year in
                AreaMark(x: .value("Age", Double(year.ages[0])), yStart: .value("Low", year.p25),
                         yEnd: .value("High", year.p75), series: .value("Band", "50%"))
                    .foregroundStyle(Self.inner)
            }
            ForEach(stress.years) { year in
                LineMark(x: .value("Age", Double(year.ages[0])), y: .value("Typical", year.median),
                         series: .value("Line", "Typical"))
                    .foregroundStyle(Self.typical)
                    .lineStyle(StrokeStyle(lineWidth: 2))
            }
            if let badMarket {
                ForEach(badMarket.years) { year in
                    LineMark(x: .value("Age", Double(year.age)), y: .value("Bad market", year.netWorth),
                             series: .value("Line", "Bad market"))
                        .foregroundStyle(Self.badMarket)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineJoin: .round, dash: Self.badMarketDash))
                }
            }
            hover
        }
        .chartXScale(domain: axis.domain)
        .chartXAxis { YearChartAxes.ages }
        .chartYAxis { YearChartAxes.money }
        .chartOverlay { proxy in
            YearTracker(proxy: proxy, axis: axis, hoveredAge: $hoveredAge, onSelect: nil)
        }
        .accessibilityLabel("Range of net worth by year" + (badMarket.map { ", with \($0.market.spokenTitle)" } ?? ""))
    }

    @ChartContentBuilder private var hover: some ChartContent {
        if let hoveredAge, let year = stress.years.first(where: { $0.ages[0] == hoveredAge }) {
            RuleMark(x: .value("Age", Double(hoveredAge)))
                .foregroundStyle(Theme.ink.opacity(0.15))
                .annotation(position: .top, alignment: .center, spacing: 0,
                            overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(String(year.year)), \(YearText.ages(year.ages, spouseNames: spouseNames))").fontWeight(.semibold)
                        row("Best 10%", year.p90)
                        row("Typical", year.median)
                        row("Worst 10%", year.p10)
                        if let badMarket, let bad = badMarket.years.first(where: { $0.age == hoveredAge }) {
                            row(badMarket.market.title, bad.netWorth)
                        }
                    }
                    .tooltipCard()
                }
        }
    }

    private func row(_ label: String, _ amount: Double) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(Money.full(amount)).fontWeight(.semibold)
        }
    }
}

extension YearAxis {
    init(_ years: [StressTestYear]) {
        let first = years.first
        let firstAge = first?.ages.first ?? 0
        offset = (first?.year ?? 0) - firstAge
        ages = firstAge...max(firstAge, years.last?.ages.first ?? firstAge)
    }
}
