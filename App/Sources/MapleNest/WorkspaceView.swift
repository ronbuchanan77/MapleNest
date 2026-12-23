import SwiftUI

/// The planning workspace: custom sidebar, header on every screen, and the selected screen.
struct WorkspaceView: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        HStack(spacing: 0) {
            Sidebar()
                .frame(minWidth: 248, idealWidth: 248, maxWidth: 248)
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(2)
            Rectangle().fill(Theme.line).frame(width: 1)
            VStack(spacing: 0) {
                Header()
                HStack(spacing: 0) {
                ScrollView {
                    Group {
                        switch workspace.screen {
                        case .overview: OverviewScreen()
                        case .people: PeopleScreen()
                        case .accounts: AccountsScreen()
                        case .saving: SavingScreen()
                        case .assumptions: AssumptionsScreen()
                        case .yearByYear: YearByYearScreen()
                        case .spending: SpendingScreen()
                        case .benefits: BenefitsScreen()
                        case .netWorth: NetWorthScreen()
                        case .cashFlow: CashFlowScreen()
                        case .taxes: TaxesScreen()
                        case .stress: StressTestScreen()
                        case .scenarios: ScenariosScreen()
                        case .checkIn: CheckInScreen()
                        case .thisYear: ThisYearScreen()
                        case .withdrawals: WithdrawalStrategyScreen()
                        case .timing: TimingScreen()
                        }
                    }
                    .padding(EdgeInsets(top: 22, leading: 24, bottom: 60, trailing: 24))
                    // The zero minimum keeps a page that is too wide against the left edge, not centred and cut on both sides.
                    .frame(minWidth: 0, maxWidth: 1280, alignment: .leading)
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                }
                .background(Theme.background)
                    if workspace.selectedYear != nil && workspace.screen.hasYearlyCharts {
                        Rectangle().fill(Theme.line).frame(width: 1)
                        YearDetailPanel().frame(width: 330)
                    }
                }
            }
            // The content gives way on a narrow window, never the sidebar.
            .frame(minWidth: 0, maxWidth: .infinity)
            .clipped()
        }
        .foregroundStyle(Theme.ink)
        .font(.system(size: 14))
        .ignoresSafeArea(edges: .top)
    }
}

struct PlaceholderScreen: View {
    let screen: Screen

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(screen.title)
                .font(.system(size: 24, weight: .semibold))
                .tracking(-0.4)
            Card {
                Text("Coming in a later ticket.")
                    .foregroundStyle(Theme.ink2)
                    .frame(maxWidth: .infinity, minHeight: 200)
            }
        }
    }
}

/// A white rounded panel with a hairline border.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(EdgeInsets(top: 16, leading: 18, bottom: 16, trailing: 18))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line))
    }
}
