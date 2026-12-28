import MapleNestEngine
import SwiftUI

/// How the plan fares in each Bad Market, under the plan itself. Clicking a market draws it on the fan chart;
/// clicking it again clears it.
struct BadMarketsCard: View {
    /// Nil while they run.
    let results: [BadMarketResult]?
    let plan: Projection
    let hasSpending: Bool
    let selected: BadMarket?
    let select: (BadMarket?) -> Void

    @State private var hovered: BadMarket?

    private static let spendingWidth: CGFloat = 150
    private static let netWorthWidth: CGFloat = 170

    var body: some View {
        Card {
            CardTitle(title: "Bad markets", subtitle: "US market history, replayed from when you start spending.")
            if let results {
                WideRows {
                    heading(endYear: plan.years.last?.year)
                    planRow
                    ForEach(results) { row($0, endYear: plan.years.last?.year) }
                }
            } else {
                ProgressView().controlSize(.small)
                    .frame(maxWidth: .infinity, minHeight: 200)
                    .accessibilityLabel("Running the bad markets")
            }
        }
    }

    private func heading(endYear: Int?) -> some View {
        HStack(spacing: 14) {
            Text("Market").padding(.leading, 22).frame(maxWidth: .infinity, alignment: .leading)
            Text("Spending").frame(width: Self.spendingWidth, alignment: .leading)
            Text(endYear.map { "Net worth in \(String($0))" } ?? "Net worth")
                .frame(width: Self.netWorthWidth, alignment: .trailing)
        }
        .font(.system(size: 12.5))
        .foregroundStyle(Theme.ink2)
        .padding(.horizontal, 10)
        .padding(.bottom, 6)
        .accessibilityHidden(true)
    }

    /// What the markets are compared with.
    private var planRow: some View {
        let end = Self.netWorth(plan.years.last?.netWorth, onlyHome: plan.years.last?.hasOnlyHome ?? false)
        return cells(title: "Your plan", detail: "Expected returns every year", drawn: false,
                     runsOutAt: plan.runOutAge, netWorth: end)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken("Your plan, expected returns every year", runsOutAt: plan.runOutAge, netWorth: end,
                                       endYear: plan.years.last?.year))
    }

    private func row(_ result: BadMarketResult, endYear: Int?) -> some View {
        let market = result.market
        let drawn = selected == market
        let end = Self.netWorth(result.years.last?.netWorth, onlyHome: result.endsWithOnlyHome)
        return Button { select(drawn ? nil : market) } label: {
            cells(title: market.title, detail: market.detail, drawn: drawn, runsOutAt: result.firstShortAge, netWorth: end)
                .background(drawn ? FanChart.badMarket.opacity(0.12) : hovered == market ? Theme.hover : .clear,
                            in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerStyle(.link)
        .onHover { inside in
            if inside { hovered = market } else if hovered == market { hovered = nil }
        }
        .accessibilityLabel(spoken("\(market.title), \(market.detail)", runsOutAt: result.firstShortAge, netWorth: end,
                                   endYear: endYear))
        .accessibilityAddTraits(drawn ? .isSelected : [])
    }

    private func cells(title: String, detail: String, drawn: Bool, runsOutAt age: Int?, netWorth: String) -> some View {
        HStack(spacing: 14) {
            HStack(spacing: 8) {
                // Keeps its space on every row, so the names line up.
                LineSample(color: FanChart.badMarket, dash: FanChart.badMarketDash).opacity(drawn ? 1 : 0)
                Text(title).fontWeight(.medium)
                Text(detail).foregroundStyle(Theme.ink2)
            }
            .lineLimit(1)
            .fixedSize()
            .frame(maxWidth: .infinity, alignment: .leading)
            spending(runsOutAt: age).frame(width: Self.spendingWidth, alignment: .leading)
            Text(netWorth)
                .fontWeight(.medium)
                .frame(width: Self.netWorthWidth, alignment: .trailing)
        }
        .monospacedDigit()
        .padding(.horizontal, 10)
        .frame(minHeight: 34)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1).opacity(drawn ? 0 : 1) }
    }

    @ViewBuilder private func spending(runsOutAt age: Int?) -> some View {
        if !hasSpending {
            Text("—").foregroundStyle(Theme.ink3)
        } else if let age {
            Text("Runs out at \(age)").fontWeight(.medium).foregroundStyle(CheckInFormat.bad)
        } else {
            Text("Funded").fontWeight(.medium).foregroundStyle(CheckInFormat.good)
        }
    }

    private static func netWorth(_ amount: Double?, onlyHome: Bool) -> String {
        amount.map { Money.short($0) + (onlyHome ? ", home only" : "") } ?? "—"
    }

    private func spoken(_ name: String, runsOutAt age: Int?, netWorth: String, endYear: Int?) -> String {
        let spending = !hasSpending ? "" : age.map { " Runs out at \($0)." } ?? " Funded."
        return "\(name).\(spending) Net worth\(endYear.map { " in \($0)" } ?? ""), \(netWorth)."
    }
}

extension BadMarket {
    var title: String {
        switch self {
        case .earlyCrash: "Early crash"
        case .lostDecade: "Lost decade"
        default: "From \(firstYear.map(String.init) ?? "")"
        }
    }

    /// The title inside a sentence: "the market from 1929", "an early crash".
    var spokenTitle: String {
        switch self {
        case .earlyCrash: "an early crash"
        case .lostDecade: "a lost decade"
        default: "the market from \(firstYear.map(String.init) ?? "")"
        }
    }

    var detail: String {
        switch self {
        case .from1929: "Great Depression, then recovery"
        case .from1966: "Weak returns, then high inflation"
        case .from1973: "Oil crisis"
        case .from2000: "Dot-com bust, then 2008"
        case .from2008: "Financial crisis, then recovery"
        case .earlyCrash: "Stocks fall \(Headline.percent(Self.crashDrop)) in the first year"
        case .lostDecade: "No growth for \(Self.lostYears) years"
        }
    }
}
