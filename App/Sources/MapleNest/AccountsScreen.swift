import MapleNestEngine
import SwiftUI

/// Your plan > Accounts and property: the Accounts read from InvestmentTracker, and the Home and Mortgage.
struct AccountsScreen: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom, spacing: 16) {
                ScreenTitle(
                    title: "Accounts and property",
                    lead: "Accounts come from InvestmentTracker. Map each one to an owner and account type once; new accounts get flagged."
                )
                Spacer()
                Button("Refresh from InvestmentTracker") { workspace.refreshTracker() }
                    .buttonStyle(OutlineButtonStyle())
            }
            InvestmentAccountsCard()
            PropertyCard()
        }
    }
}

/// One Account's Expected Return: its own rate, or the plan-wide default.
struct ExpectedReturnField: View {
    @Environment(Workspace.self) private var workspace
    let accountIndex: Int

    var body: some View {
        @Bindable var workspace = workspace
        if workspace.plan.accounts.indices.contains(accountIndex) {
            let account = workspace.plan.accounts[accountIndex]
            HStack(spacing: 8) {
                QuietMenu(label: "\(account.name) Expected Return",
                          options: [(true, "Default \(percent(workspace.plan.defaultReturn))"), (false, "Custom…")],
                          selection: Binding(
                    get: { account.usesDefaultReturn },
                    set: { workspace.plan.setUsesDefaultReturn($0, forAccountAt: accountIndex) }
                ), width: account.usesDefaultReturn ? RowWidth.expectedReturn : RowWidth.expectedReturn - 8 - 76)
                .help("Follow the plan-wide default return, or type one for this account")
                if !account.usesDefaultReturn {
                    PercentField(label: "\(account.name) Expected Return",
                                 value: $workspace.plan.accounts[accountIndex].expectedReturn)
                }
            }
            .frame(width: RowWidth.expectedReturn, alignment: .leading)
        }
    }

    private func percent(_ rate: Double) -> String {
        rate.formatted(.percent.precision(.fractionLength(0...2)))
    }
}
