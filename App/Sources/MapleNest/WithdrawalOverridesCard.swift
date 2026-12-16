import Foundation
import MapleNestEngine
import SwiftUI

/// The optimizer's withdrawal split for each Spending Phase, a Withdrawal Override Alex can set in its
/// place, and what the overrides cost against the optimized plan.
struct WithdrawalOverridesCard: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let plan = workspace.plan
        let optimized = workspace.projection(of: plan.withoutWithdrawalOverrides)
        Card {
            CardTitle(title: "Withdrawal overrides by spending phase",
                      subtitle: "The optimizer's split of each phase's withdrawals, RRIF and LIF minimums included. Override a phase to set your own shares; if one kind of account runs out, the strategy's order covers the rest.")
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 10) {
                GridRow {
                    Text("Phase")
                    Text("Optimizer's split")
                    ForEach(WithdrawalSource.allCases, id: \.self) { Text(Self.name($0)) }
                    Text("")
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.ink3)
                // Overrides are keyed by phase name, so phases sharing a name share one row.
                ForEach(Array(NSOrderedSet(array: plan.spendingPhases.map(\.name))) as! [String], id: \.self) { phase in
                    row(phase, split: optimized.withdrawalSplit(forPhase: phase))
                }
            }
            .font(.system(size: 13))
            .monospacedDigit()
            if !plan.withdrawalOverrides.isEmpty {
                cost(against: optimized)
            }
        }
    }

    @ViewBuilder
    private func row(_ phase: String, split: [WithdrawalSource: Double]) -> some View {
        GridRow {
            Text(phase).fontWeight(.medium)
            Text(Self.describe(split)).foregroundStyle(Theme.ink2)
            if workspace.plan.withdrawalOverride(forPhase: phase) != nil {
                ForEach(WithdrawalSource.allCases, id: \.self) { source in
                    PercentField(label: "\(phase) \(Self.name(source)) share", value: share(source, phase: phase))
                }
                Button("Clear") { workspace.plan.clearWithdrawalOverride(forPhase: phase) }
                    .buttonStyle(OutlineButtonStyle())
                    .help("Returns \(phase) to the optimizer")
            } else {
                ForEach(WithdrawalSource.allCases, id: \.self) { _ in Text("optimizer").foregroundStyle(Theme.ink3) }
                Button("Override") {
                    // Start from the optimizer's split, or all from Non-registered money if nothing was drawn.
                    workspace.plan.setWithdrawalOverride(
                        WithdrawalOverride(phase: phase, shares: split.isEmpty ? [.nonRegistered: 1] : split))
                }
                .buttonStyle(OutlineButtonStyle())
                .help("Sets your own shares for \(phase)")
            }
        }
    }

    /// One source's share of a phase's override, as entered: shares are read as proportions.
    private func share(_ source: WithdrawalSource, phase: String) -> Binding<Double> {
        Binding(
            get: { workspace.plan.withdrawalOverride(forPhase: phase)?.shares[source] ?? 0 },
            set: { value in
                guard var override = workspace.plan.withdrawalOverride(forPhase: phase) else { return }
                override.shares[source] = max(0, value)
                workspace.plan.setWithdrawalOverride(override)
            })
    }

    private func cost(against optimized: Projection) -> some View {
        let changes = HeadlineNumbers(workspace.projection).compared(with: HeadlineNumbers(optimized))
            .filter { TimingGrid.measures.contains($0.measure) }
        return VStack(alignment: .leading, spacing: 4) {
            Text("With your overrides, against the optimized plan").font(.system(size: 12.5, weight: .medium))
                .padding(.top, 12)
            HStack(spacing: 24) {
                ForEach(changes, id: \.measure) { change in
                    HStack(spacing: 6) {
                        Text(TimingFormat.title(change.measure)).foregroundStyle(Theme.ink2)
                        Text(TimingFormat.change(change)).fontWeight(.medium)
                            .foregroundStyle(TimingFormat.color(change.verdict))
                    }
                }
            }
            .font(.system(size: 13))
            .monospacedDigit()
        }
    }

    static func name(_ source: WithdrawalSource) -> String {
        switch source {
        case .nonRegistered: "Non-registered"
        case .registered: "RRSP, RRIF, LIF"
        case .tfsa: "TFSA"
        }
    }

    /// e.g. "Non-registered 40%, RRSP, RRIF, LIF 60%", or "no withdrawals".
    static func describe(_ split: [WithdrawalSource: Double]) -> String {
        let parts = WithdrawalSource.allCases.compactMap { source in
            split[source].map { "\(name(source)) \(Headline.percent($0))" }
        }
        return parts.isEmpty ? "no withdrawals" : parts.joined(separator: " · ")
    }
}
