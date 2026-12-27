import MapleNestEngine
import SwiftUI

/// Your plan > Assumptions: the plan-wide rates, each with a line of plain explanation.
struct AssumptionsScreen: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        @Bindable var workspace = workspace
        VStack(alignment: .leading, spacing: 14) {
            ScreenTitle(title: "Assumptions", lead: "The plan-wide numbers every projection uses. Change them any time.")
            Card {
                Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 24, verticalSpacing: 16) {
                    row("Inflation", "How fast prices rise each year. Spending and benefits that rise with inflation grow by this.") {
                        PercentField(label: "Inflation Rate", value: $workspace.plan.inflationRate)
                    }
                    row("Default return", "The yearly return for any account set to the default.") {
                        PercentField(label: "Default return", value: $workspace.plan.defaultReturn)
                    }
                    row("Province", "Where you live, which sets provincial tax. Only Ontario is supported today.") {
                        Text("Ontario").foregroundStyle(Theme.ink2)
                    }
                    row("Volatility", "How far a year's return can swing in the stress test. About 10% suits a balanced portfolio, 15% to 16% an all-stock one.") {
                        PercentField(label: "Volatility", value: $workspace.plan.volatility)
                    }
                }
            }
        }
    }

    @ViewBuilder private func row<Field: View>(_ name: String, _ explanation: String,
                                               @ViewBuilder field: () -> Field) -> some View {
        GridRow {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).fontWeight(.medium)
                Text(explanation).font(.system(size: 12.5)).foregroundStyle(Theme.ink2)
            }
            field()
        }
    }
}
