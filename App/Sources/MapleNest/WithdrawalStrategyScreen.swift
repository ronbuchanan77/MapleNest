import MapleNestEngine
import SwiftUI

/// Decisions > Withdrawal strategy: the three Optimization Goals side by side, the strategy in use and
/// how it compares with the other candidates, and the withdrawals it makes each year.
struct WithdrawalStrategyScreen: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let projection = workspace.projection
        let optimization = workspace.optimization
        let overridden = workspace.plan.overriddenPhases
        // While strategies are still being compared, overrides on every phase are taken to decide everything.
        let splitsDecide = !overridden.isEmpty
            && (optimization?.everyStrategyTies ?? Set(workspace.plan.spendingPhases.map(\.name)).isSubset(of: overridden))
        VStack(alignment: .leading, spacing: 14) {
            ScreenTitle(
                title: "Withdrawal strategy",
                lead: "Pick a goal. The plan uses the strategy that meets it best."
            )
            if !overridden.isEmpty {
                OverridesNotice(phases: overridden, splitsDecide: splitsDecide)
            } else if let note = optimization?.sameResultsNote(for: workspace.plan) {
                Text(note).font(.system(size: 13.5, weight: .medium))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.sidebar, in: RoundedRectangle(cornerRadius: 8))
            }
            HStack(alignment: .top, spacing: 10) {
                ForEach(OptimizationGoal.allCases, id: \.self) { goal in
                    GoalCard(goal: goal, inUse: workspace.plan.optimizationGoal == goal,
                             result: optimization?.result(for: goal).valued(in: workspace.dollars)) {
                        workspace.plan.optimizationGoal = goal
                    }
                }
            }
            Card {
                CardTitle(title: splitsDecide ? "Strategies compared" : "Strategy in use",
                          subtitle: splitsDecide ? nil : projection.strategy.summary(
                              rules: .rules2026, hasCash: workspace.plan.accounts.contains { $0.type == .cash }))
                CandidateTable(candidates: optimization?.candidates(for: workspace.plan.optimizationGoal),
                               inUse: splitsDecide ? nil : projection.strategy, dollars: workspace.dollars)
            }
            WithdrawalOverridesCard()
            Card {
                CardTitle(title: "Withdrawals by account", subtitle: "Before tax")
                StackedYearChart(
                    stacks: WithdrawalSeries.years(projection).map { year in
                        YearStack(year: year, up: WithdrawalSeries.amounts(year))
                    },
                    series: WithdrawalSeries.all, phases: workspace.phases,
                    spouseNames: workspace.plan.spouses.map(\.name),
                    selectedYear: workspace.selectedYear, onSelect: { workspace.selectedYear = $0 },
                    accessibilityLabel: "Withdrawals by year"
                )
                .frame(height: 260)
            }
        }
    }
}

/// Says that Withdrawal Overrides stand in for the strategy, what they change, and clears them.
private struct OverridesNotice: View {
    @Environment(Workspace.self) private var workspace
    let phases: [String]
    /// Whether the overrides leave no strategy to choose.
    let splitsDecide: Bool

    var body: some View {
        Notice(tint: Theme.warn, background: Theme.warnBackground) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(splitsDecide
                         ? "Your own splits are in use, so goals can't change which accounts are drawn."
                         : "Your own splits are in use for \(phases.formatted(.list(type: .and))). Goals change which accounts are drawn only in the other phases.")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    OverrideEffect()
                }
                Spacer(minLength: 0)
                Button("Clear all") { workspace.plan = workspace.plan.withoutWithdrawalOverrides }
                    .buttonStyle(OutlineButtonStyle())
            }
        }
    }
}

/// One Optimization Goal's card: what its chosen strategy leaves, pays in tax, supports in spending,
/// and how it fares in the Stress Test. Clicking it makes it the plan's goal.
private struct GoalCard: View {
    @Environment(Workspace.self) private var workspace
    let goal: OptimizationGoal
    let inUse: Bool
    /// The goal's chosen Projection, valued in the selected dollars, or nil while the strategies are compared.
    let result: Projection?
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(alignment: .leading, spacing: 2) {
                Text(goal.title).font(.system(size: 14, weight: .semibold))
                // Keeps its line on every card, so the figures line up.
                Text("In use").foregroundStyle(Theme.ink3).opacity(inUse ? 1 : 0).accessibilityHidden(!inUse)
                if let result {
                    Text(result.strategy.name).font(.system(size: 13, weight: .medium)).padding(.top, 6)
                    Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 5) {
                        row("Estate at \(endAge(result)), after tax", Money.short(result.afterTaxEstate))
                        row("Lifetime tax, with final return", Money.short(result.lifetimeTaxWithFinalReturn))
                        if let phase = workspace.plan.spendingPhases.first, let spending = result.spendingPaid(in: phase) {
                            row("\(phase.name) spending a year", Money.short(spending))
                        }
                        GridRow {
                            Text("Success rate").foregroundStyle(Theme.ink2)
                            successRate(result).gridColumnAlignment(.trailing)
                        }
                    }
                    .font(.system(size: 13))
                    .padding(.top, 8)
                } else {
                    // Placeholder bars the size of the real rows, so nothing moves when results arrive.
                    VStack(alignment: .leading, spacing: 5) {
                        SkeletonBar(width: 120, height: 16).padding(.top, 6)
                        ForEach(0..<4, id: \.self) { _ in SkeletonBar(width: nil, height: 16) }
                    }
                    .padding(.top, 8)
                    .accessibilityLabel("Comparing strategies")
                }
            }
            .monospacedDigit()
            .padding(EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14))
            .frame(maxWidth: .infinity, minHeight: 176, alignment: .topLeading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(inUse ? Theme.ink : Theme.line2, lineWidth: inUse ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(inUse ? .isSelected : [])
    }

    private func endAge(_ projection: Projection) -> String {
        projection.years.last?.ages.first.map(String.init) ?? "the end"
    }

    @ViewBuilder private func successRate(_ result: Projection) -> some View {
        if let test = workspace.stressTest(of: workspace.plan, strategy: result.strategy,
                                           spendingScale: result.spendingScale) {
            Text(test.successRate.map(Headline.percent) ?? "—").fontWeight(.medium)
        } else {
            ProgressView().controlSize(.mini).accessibilityLabel("Running the Stress Test")
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(Theme.ink2)
            Text(value).fontWeight(.medium).gridColumnAlignment(.trailing)
        }
    }
}

/// Every candidate strategy's results, so Alex can see why the one in use was picked.
private struct CandidateTable: View {
    /// Each strategy as the plan's goal would use it, or nil while they are compared.
    let candidates: [Projection]?
    /// Nil when Withdrawal Overrides replace every strategy.
    let inUse: WithdrawalStrategy?
    let dollars: Dollars

    var body: some View {
        if let candidates {
            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 0) {
                GridRow {
                    header("Strategy")
                    header("Estate, after tax").gridColumnAlignment(.trailing)
                    header("Lifetime tax").gridColumnAlignment(.trailing)
                    header("Plan funded").gridColumnAlignment(.trailing)
                    header("Years short").gridColumnAlignment(.trailing)
                }
                ForEach(candidates.map { $0.valued(in: dollars) }, id: \.strategy) { candidate in
                    Divider().gridCellUnsizedAxes(.horizontal)
                    GridRow {
                        HStack(spacing: 8) {
                            Text(candidate.strategy.name)
                            if candidate.strategy == inUse {
                                OutlineTag(text: "In use")
                            }
                        }
                        Text(Money.short(candidate.afterTaxEstate))
                        Text(Money.short(candidate.lifetimeTaxWithFinalReturn))
                        Text(candidate.fundedPercent.map(Headline.percent) ?? "—")
                        Text("\(candidate.yearsShort)")
                    }
                    .fontWeight(candidate.strategy == inUse ? .semibold : .regular)
                    .padding(.vertical, 8)
                }
            }
            .font(.system(size: 13.5))
            .monospacedDigit()
        } else {
            // One placeholder row per candidate, each as tall as a real row (about 36 points).
            VStack(spacing: 0) {
                SkeletonBar(width: nil, height: 14).padding(.bottom, 8)
                ForEach(0..<WithdrawalStrategy.family.count, id: \.self) { _ in
                    Divider()
                    SkeletonBar(width: nil, height: 14).padding(.vertical, 11)
                }
            }
            .accessibilityLabel("Comparing \(WithdrawalStrategy.family.count) strategies")
        }
    }

    private func header(_ text: String) -> some View {
        Text(text).foregroundStyle(Theme.ink2).fontWeight(.medium).padding(.bottom, 8)
    }
}

/// A grey bar standing in for a line of text while results are computed.
private struct SkeletonBar: View {
    /// Nil fills the available width.
    let width: CGFloat?
    let height: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: 4).fill(Theme.line)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }
}

/// The Withdrawals chart's layers, as in the prototype, plus Cash.
enum WithdrawalSeries {
    static let registered = ChartSeries(name: "From RRSP and RRIF", color: Theme.series[2])
    static let tfsa = ChartSeries(name: "From TFSA", color: Theme.series[3])
    static let nonRegistered = ChartSeries(name: "From non-registered", color: Theme.series[4])
    static let cash = ChartSeries(name: "From cash", color: Theme.cash)
    static let all = [registered, tfsa, nonRegistered, cash]

    /// The years from the first with a withdrawal or spending target.
    static func years(_ projection: Projection) -> [ProjectionYear] {
        let first = projection.years.firstIndex { $0.target > 0 || !$0.withdrawals.isEmpty }
        return first.map { Array(projection.years[$0...]) } ?? []
    }

    static func amounts(_ year: ProjectionYear) -> [(series: ChartSeries, amount: Double)] {
        func total(_ types: Set<AccountType>) -> Double {
            year.withdrawals.filter { types.contains($0.type) }.reduce(0) { $0 + $1.amount }
        }
        return [
            (registered, total([.rrsp, .spousalRRSP, .rrif, .lif, .lira, .fhsa])),
            (tfsa, total([.tfsa])),
            (nonRegistered, total([.nonRegistered])),
            (cash, total([.cash])),
        ]
    }
}
