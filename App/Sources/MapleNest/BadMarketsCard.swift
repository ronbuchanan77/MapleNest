import MapleNestEngine
import SwiftUI

/// How the plan fares in each Bad Market. Clicking a row draws it on the fan chart; clicking it again clears it.
struct BadMarketsCard: View {
    /// Nil while they run.
    let results: [BadMarketResult]?
    let hasSpending: Bool
    @Binding var selection: BadMarket?

    private static let spendingWidth: CGFloat = 150
    private static let netWorthWidth: CGFloat = 170

    var body: some View {
        Card {
            CardTitle(title: "Bad markets", subtitle: "US returns, starting the year your spending does.")
            if let results {
                WideRows {
                    heading(endYear: results.first?.years.last?.year)
                    ForEach(results) { row($0) }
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
            Text("Market").frame(maxWidth: .infinity, alignment: .leading)
            Text("Spending").frame(width: Self.spendingWidth, alignment: .leading)
            Text(endYear.map { "Net worth in \(String($0))" } ?? "Net worth")
                .frame(width: Self.netWorthWidth, alignment: .trailing)
        }
        .font(.system(size: 12.5))
        .foregroundStyle(Theme.ink3)
        .padding(.horizontal, 10)
        .padding(.bottom, 6)
    }

    private func row(_ result: BadMarketResult) -> some View {
        let selected = selection == result.market
        return Button { selection = selected ? nil : result.market } label: {
            HStack(spacing: 14) {
                HStack(spacing: 8) {
                    Text(result.market.title).fontWeight(.medium)
                    Text(result.market.detail).foregroundStyle(Theme.ink2)
                }
                .lineLimit(1)
                .fixedSize()
                .frame(maxWidth: .infinity, alignment: .leading)
                spending(result).frame(width: Self.spendingWidth, alignment: .leading)
                Text(result.years.last.map { Money.short($0.netWorth) } ?? "—")
                    .fontWeight(.medium)
                    .frame(width: Self.netWorthWidth, alignment: .trailing)
            }
            .monospacedDigit()
            .padding(.horizontal, 10)
            .frame(minHeight: 34)
            .background(selected ? FanChart.badMarket.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 8))
            .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1).opacity(selected ? 0 : 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerStyle(.link)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private func spending(_ result: BadMarketResult) -> some View {
        if !hasSpending {
            Text("—").foregroundStyle(Theme.ink3)
        } else if let age = result.firstShortAge {
            Text("Runs short at \(age)").fontWeight(.medium).foregroundStyle(CheckInFormat.bad)
        } else {
            Text("Funded").fontWeight(.medium).foregroundStyle(CheckInFormat.good)
        }
    }
}

extension BadMarket {
    var title: String {
        switch self {
        case .from1929: "1929"
        case .from1966: "1966"
        case .from1973: "1973"
        case .from2000: "2000"
        case .from2008: "2008"
        case .earlyCrash: "Early crash"
        case .lostDecade: "Lost decade"
        }
    }

    var detail: String {
        switch self {
        case .from1929: "Great Depression"
        case .from1966: "Weak returns, then high inflation"
        case .from1973: "Oil crisis"
        case .from2000: "Dot-com bust"
        case .from2008: "Financial crisis"
        case .earlyCrash: "Stocks fall \(Headline.percent(Self.crashDrop)) in the first year"
        case .lostDecade: "No growth for \(Self.lostYears) years"
        }
    }
}
