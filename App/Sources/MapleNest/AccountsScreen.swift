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
                if account.usesDefaultReturn {
                    Text(account.expectedReturn.formatted(.percent.precision(.fractionLength(0...2))))
                        .foregroundStyle(Theme.ink2)
                } else {
                    PercentField(label: "\(account.name) Expected Return",
                                 value: $workspace.plan.accounts[accountIndex].expectedReturn)
                }
                Toggle("Default", isOn: Binding(
                    get: { account.usesDefaultReturn },
                    set: { workspace.plan.setUsesDefaultReturn($0, forAccountAt: accountIndex) }
                ))
                .toggleStyle(.checkbox)
                .fixedSize()
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.ink2)
                .help("Follow the plan-wide default return")
            }
        }
    }
}

