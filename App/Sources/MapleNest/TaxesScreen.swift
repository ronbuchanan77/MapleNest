import MapleNestEngine
import SwiftUI

/// Colours for the Taxes chart's lines, in `TaxLine.Kind` order. A new kind of tax gets a colour here.
enum TaxSeries {
    static func series(_ kind: TaxLine.Kind, in province: Province) -> ChartSeries {
        let name = kind.label(in: province)
        return switch kind {
        case .federal: ChartSeries(name: name, color: Theme.series[0])
        case .provincial: ChartSeries(name: name, color: Theme.series[1])
        case .capitalGains: ChartSeries(name: name, color: Theme.series[4])
        case .oasRecovery: ChartSeries(name: name, color: Theme.series[7])
        }
    }

    static func all(in province: Province) -> [ChartSeries] { TaxLine.Kind.allCases.map { series($0, in: province) } }
}

/// Results > Taxes: federal, provincial and OAS recovery each year, and lifetime totals.
struct TaxesScreen: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let projection = workspace.projection
        let owner = workspace.owner
        let province = workspace.plan.province
        let shown = Self.yearsShown(projection)
        let totals = projection.lifetimeTotals(for: owner)
        let clawback = projection.years.reduce(0) { sum, year in
            sum + (year.taxLines(for: owner).first { $0.kind == .oasRecovery }?.amount ?? 0)
        }
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom, spacing: 16) {
                ScreenTitle(title: "Taxes",
                            lead: "Tax on the final return is not included.")
                Spacer()
                WhoFilter()
            }
            HStack(spacing: 14) {
                stat("Lifetime tax", Money.short(totals.tax), nil)
                stat("Average tax rate in retirement", averageRate(shown, owner: owner), nil)
                stat("OAS clawback", Money.short(clawback),
                     totals.yearsWithOASClawback == 1 ? "1 year" : "\(totals.yearsWithOASClawback) years")
            }
            Card {
                StackedYearChart(
                    stacks: shown.map { year in
                        YearStack(year: year, up: year.taxLines(for: owner).map { (TaxSeries.series($0.kind, in: province), $0.amount) })
                    },
                    series: TaxSeries.all(in: province), phases: workspace.phases, spouseNames: workspace.plan.spouses.map(\.name),
                    selectedYear: workspace.selectedYear, onSelect: { workspace.selectedYear = $0 },
                    accessibilityLabel: "Tax by year"
                )
                .containerRelativeFrame(.vertical) { height, _ in max(380, height - 400) }
            }
            Card {
                CardTitle(title: "Lifetime totals")
                Grid(alignment: .leading, horizontalSpacing: 40, verticalSpacing: 6) {
                    row("Spending", Money.full(totals.spending))
                    row("Tax", Money.full(totals.tax))
                    row("CPP", Money.full(totals.cpp))
                    row("OAS", Money.full(totals.oas))
                    row("Years with OAS clawback", "\(totals.yearsWithOASClawback)")
                }
                .font(.system(size: 13))
                .monospacedDigit()
                .frame(maxWidth: 420, alignment: .leading)
            }
        }
    }

    /// The years from the first with a spending target or any tax: earlier years have no income to tax.
    static func yearsShown(_ projection: Projection) -> [ProjectionYear] {
        let first = projection.years.firstIndex { $0.target > 0 || $0.taxes.contains { $0.tax.total > 0 } }
        return first.map { Array(projection.years[$0...]) } ?? projection.years
    }

    private func averageRate(_ years: [ProjectionYear], owner: String?) -> String {
        let taxes = years.flatMap(\.taxes).filter { owner == nil || $0.spouseName == owner }
        let income = taxes.reduce(0) { $0 + $1.taxableIncome }
        guard income > 0 else { return "—" }
        return Headline.percent(taxes.reduce(0) { $0 + $1.tax.total } / income)
    }

    private func stat(_ label: String, _ value: String, _ note: String?) -> some View {
        Card {
            Text(label).foregroundStyle(Theme.ink3)
            Text(value).font(.system(size: 24, weight: .semibold))
            if let note { Text(note).foregroundStyle(Theme.ink3) }
        }
        .monospacedDigit()
    }

    private func row(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(Theme.ink2)
            Text(value).fontWeight(.medium).gridColumnAlignment(.trailing)
        }
    }
}
