import MapleNestEngine
import SwiftUI

/// Your plan > Assumptions: the plan-wide rates, with a line of explanation where one is easy to get wrong.
struct AssumptionsScreen: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        @Bindable var workspace = workspace
        VStack(alignment: .leading, spacing: 14) {
            ScreenTitle(title: "Assumptions")
            Card {
                Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 24, verticalSpacing: 16) {
                    row("Inflation") {
                        PercentField(label: "Inflation Rate", value: $workspace.plan.inflationRate)
                    }
                    row("Default return", "Before subtracting inflation. Used by accounts set to Default.") {
                        PercentField(label: "Default return", value: $workspace.plan.defaultReturn)
                    }
                    row("Province", workspace.plan.hasMarginalRateFromAnotherProvince(rules: .rules2026) ? "Pick your marginal rates on Saving again for this province." : nil) {
                        QuietMenu(label: "Province", options: Province.allCases.map { ($0, $0.name) },
                                  selection: $workspace.plan.province)
                    }
                    row("Stocks", "The rest is bonds. Used for the stress test's bad markets.") {
                        PercentField(label: "Stocks", value: Binding(
                            get: { workspace.plan.stockShare },
                            set: { workspace.plan.stockShare = min(1, max(0, $0)) }
                        ))
                    }
                    row("Volatility", "How much returns swing in the stress test.") {
                        HStack(spacing: 12) {
                            PercentField(label: "Volatility", value: $workspace.plan.volatility)
                            if workspace.plan.volatilityMatchesStocks {
                                Text("Matches stocks").foregroundStyle(Theme.ink2)
                            } else {
                                Button("Match stocks") { workspace.plan.matchVolatilityToStocks() }
                                    .buttonStyle(OutlineButtonStyle())
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private func row<Field: View>(_ name: String, _ explanation: String? = nil,
                                               @ViewBuilder field: () -> Field) -> some View {
        GridRow {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).fontWeight(.medium)
                if let explanation { Text(explanation).font(.system(size: 12.5)).foregroundStyle(Theme.ink2) }
            }
            field()
        }
    }
}
