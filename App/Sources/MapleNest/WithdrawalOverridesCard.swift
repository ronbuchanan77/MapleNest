import Foundation
import MapleNestEngine
import SwiftUI

/// The withdrawal split for each Spending Phase as a small stacked bar, a Withdrawal Override
/// Alex can set in its place with Customize, and what the overrides cost against the plan without them.
struct WithdrawalOverridesCard: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let plan = workspace.plan
        let optimized = workspace.projection(of: plan.withoutWithdrawalOverrides)
        Card {
            CardTitle(title: "Withdrawal overrides by spending phase",
                      subtitle: "If an account type runs out, the strategy's order covers the rest.")
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 10) {
                GridRow {
                    Text("Phase")
                    Text("Split")
                    ForEach(plan.withdrawalSources, id: \.self) { Text(Self.name($0)) }
                    Text("")
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.ink3)
                // Overrides are keyed by phase name, so phases sharing a name share one row.
                ForEach(Array(NSOrderedSet(array: plan.spendingPhases.map(\.name))) as! [String], id: \.self) { phase in
                    // A customized phase shows what its override draws, the others MapleNest's own split.
                    let source = plan.withdrawalOverride(forPhase: phase) == nil ? optimized : workspace.projection
                    row(phase, split: source.withdrawalSplit(forPhase: phase))
                }
            }
            .font(.system(size: 13))
            .monospacedDigit()
            if !plan.overriddenPhases.isEmpty {
                Text("Effect of your overrides").font(.system(size: 12.5, weight: .medium)).padding(.top, 12)
                OverrideEffect().padding(.top, 4)
            }
        }
    }

    @ViewBuilder
    private func row(_ phase: String, split: [WithdrawalSource: Double]) -> some View {
        GridRow {
            HStack(spacing: 8) {
                Text(phase).fontWeight(.medium)
                if workspace.plan.withdrawalOverride(forPhase: phase) != nil { OutlineTag(text: "Your split") }
            }
            SplitBar(split: split)
                .help(Self.describe(split))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(phase) split: \(Self.describe(split))")
            if workspace.plan.withdrawalOverride(forPhase: phase) != nil {
                ForEach(workspace.plan.withdrawalSources, id: \.self) { source in
                    PercentField(label: "\(phase) \(Self.name(source)) share", value: share(source, phase: phase))
                }
                Button("Clear") { workspace.plan.clearWithdrawalOverride(forPhase: phase) }
                    .buttonStyle(OutlineButtonStyle())
                    .help("Go back to MapleNest's split")
            } else {
                ForEach(workspace.plan.withdrawalSources, id: \.self) { _ in Color.clear.frame(width: 1, height: 1) }
                Button("Customize") {
                    // Start from the current split, or all from Non-registered money if nothing was drawn.
                    workspace.plan.setWithdrawalOverride(
                        WithdrawalOverride(phase: phase, shares: split.isEmpty ? [.nonRegistered: 1] : split))
                }
                .buttonStyle(OutlineButtonStyle())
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

    static func name(_ source: WithdrawalSource) -> String {
        switch source {
        case .cash: "Cash"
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

/// What the Withdrawal Overrides change against the plan without them, on one line.
struct OverrideEffect: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let optimized = workspace.projection(of: workspace.plan.withoutWithdrawalOverrides)
        let changes = HeadlineNumbers(workspace.projection).compared(with: HeadlineNumbers(optimized))
            .filter { TimingGrid.measures.contains($0.measure) }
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

/// A small outlined label, e.g. "In use" or "Your split".
struct OutlineTag: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11.5))
            .padding(.horizontal, 7).padding(.vertical, 1)
            .background(Theme.background, in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.line))
            .fixedSize()
    }
}

/// A phase's split of withdrawals across the kinds of account, as one small stacked bar.
private struct SplitBar: View {
    let split: [WithdrawalSource: Double]

    private func color(_ source: WithdrawalSource) -> Color {
        switch source {
        case .cash: WithdrawalSeries.cash.color
        case .nonRegistered: WithdrawalSeries.nonRegistered.color
        case .registered: WithdrawalSeries.registered.color
        case .tfsa: WithdrawalSeries.tfsa.color
        }
    }

    var body: some View {
        let total = WithdrawalSource.allCases.reduce(0.0) { $0 + max(0, split[$1] ?? 0) }
        GeometryReader { proxy in
            HStack(spacing: 0) {
                if total > 0 {
                    ForEach(WithdrawalSource.allCases, id: \.self) { source in
                        Rectangle().fill(color(source))
                            .frame(width: proxy.size.width * max(0, split[source] ?? 0) / total)
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .leading)
            .background(Theme.line)
        }
        .frame(width: 140, height: 10)
        .clipShape(RoundedRectangle(cornerRadius: 3))
    }
}
