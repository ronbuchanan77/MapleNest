import MapleNestEngine
import MapleNestTracker
import SwiftUI

/// The header on every screen: plan title, Scenario picker, dollars toggle and the headline strip.
struct Header: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        @Bindable var workspace = workspace
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Text("\(workspace.plan.spouses.map(\.name).joined(separator: " and "))'s plan")
                    .font(.system(size: 17, weight: .semibold))
                    .tracking(-0.17)
                Spacer()
                ScenarioPicker()
                Segmented(
                    options: [(Dollars.today, "Today's dollars"), (Dollars.future, "Future dollars")],
                    selection: $workspace.dollars,
                    label: "Dollars"
                )
            }
            .padding(EdgeInsets(top: 12, leading: 24, bottom: 12, trailing: 24))
            .frame(minHeight: 58)
            Rectangle().fill(Theme.line).frame(height: 1)
            HeadlineStrip()
            Rectangle().fill(Theme.line).frame(height: 1)
        }
        .background(Theme.card)
    }
}

/// The Scenario picker: shows the Base plan or one Scenario on every screen, and starts new ones.
private struct ScenarioPicker: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        Menu {
            ForEach(workspace.allPlans, id: \.id) { entry in
                Button {
                    workspace.selectedScenarioID = entry.id
                } label: {
                    let isBaseline = entry.id == workspace.scenarios.baselineID
                    let title = entry.name + (isBaseline ? " (baseline)" : "")
                    if entry.id == workspace.selectedScenarioID {
                        Label(title, systemImage: "checkmark")
                    } else {
                        Text(title)
                    }
                }
            }
            Divider()
            Button("New scenario from \(workspace.selectedPlanName)") {
                workspace.newScenario()
                workspace.screen = .scenarios
            }
            Button("Compare scenarios") { workspace.screen = .scenarios }
        } label: {
            HStack(spacing: 10) {
                Text(workspace.selectedPlanName).font(.system(size: 13.5, weight: .medium))
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.ink2)
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 11)
            .frame(minHeight: 32)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.line2))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Scenario")
        .accessibilityValue(workspace.selectedPlanName)
    }
}

/// A quiet segmented control drawn to match the prototype instead of the system one.
struct Segmented<Value: Hashable>: View {
    let options: [(Value, String)]
    @Binding var selection: Value
    let label: String

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { i in
                let (value, title) = options[i]
                let on = selection == value
                Button { selection = value } label: {
                    Text(title)
                        .font(.system(size: 13, weight: on ? .semibold : .regular))
                        .foregroundStyle(on ? Theme.ink : Theme.ink2)
                        .padding(.horizontal, 11)
                        .frame(minHeight: 28)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: 7)
                                    .fill(Theme.card)
                                    .shadow(color: Theme.ink.opacity(0.12), radius: 1, y: 1)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Theme.background, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.line))
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// The six headline numbers. Each is empty until the ticket that computes it lands. Money lasts and
/// Plan funded come from the Projection's headline answer.
private struct HeadlineStrip: View {
    @Environment(Workspace.self) private var workspace
    private let labels = [
        "Money lasts", "Plan funded", "Success rate",
        "Estate at 95, after tax", "Lifetime tax", "Check-in",
    ]

    private var projection: Projection { workspace.projection }

    /// "Past 95" or "To 76", or nil until there are Spending Phases to fund.
    private var moneyLasts: (text: String, good: Bool)? {
        guard !workspace.plan.spendingPhases.isEmpty else { return nil }
        if let age = projection.runOutAge { return ("To \(age)", false) }
        return ("Past \(projection.years.last?.ages.first ?? workspace.plan.referenceSpouse.planEndAge)", true)
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(labels.indices, id: \.self) { i in
                if i > 0 { Rectangle().fill(Theme.line).frame(width: 1) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(labels[i])
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.ink2)
                    if labels[i] == "Check-in", let latest = workspace.planVsActual?.latest {
                        CheckInHeadline(total: latest.total)
                    } else if labels[i] == "Money lasts", let lasts = moneyLasts {
                        Text(lasts.text)
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(lasts.good ? CheckInFormat.good : CheckInFormat.bad)
                    } else if labels[i] == "Estate at 95, after tax", !projection.years.isEmpty {
                        Text(Money.short(projection.afterTaxEstate))
                            .font(.system(size: 19, weight: .semibold))
                            .monospacedDigit()
                    } else if labels[i] == "Plan funded", let funded = projection.fundedPercent {
                        Text(Headline.percent(funded))
                            .font(.system(size: 19, weight: .semibold))
                            .monospacedDigit()
                    } else if labels[i] == "Success rate", !workspace.plan.spendingPhases.isEmpty
                                || !workspace.plan.spendingGoals.isEmpty {
                        SuccessRateHeadline(successRate: workspace.stressTest?.successRate,
                                            running: workspace.stressTest == nil)
                    } else if labels[i] == "Lifetime tax", projection.years.count > 1 {
                        Text(Money.short(projection.lifetimeTotals(for: nil).tax))
                            .font(.system(size: 19, weight: .semibold))
                            .monospacedDigit()
                    } else if labels[i] == "Check-in" {
                        Text("Not set up")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(Theme.ink3)
                    } else {
                        Text("—")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(Theme.line2)
                            .accessibilityValue("Not yet calculated")
                    }
                }
                .padding(EdgeInsets(top: 10, leading: 24, bottom: 12, trailing: 24))
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The Stress Test's Success Rate, or a spinner while it runs in the background.
private struct SuccessRateHeadline: View {
    let successRate: Double?
    let running: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let successRate {
                Text(Headline.percent(successRate))
                    .font(.system(size: 19, weight: .semibold))
            } else if running {
                ProgressView().controlSize(.small)
                    .frame(height: 25)
                    .accessibilityLabel("Running the Stress Test")
            } else {
                Text("—")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Theme.line2)
            }
            Text("stress test")
                .font(.system(size: 12))
                .foregroundStyle(Theme.ink3)
        }
        .monospacedDigit()
    }
}

/// "On track +$13k" in green or "Behind −$5k" in red, from the latest complete month.
private struct CheckInHeadline: View {
    let total: Comparison

    var body: some View {
        let onTrack = total.status == .onTrack
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(total.status.rawValue)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(onTrack ? CheckInFormat.good : CheckInFormat.bad)
            Text((total.difference >= 0 ? "+" : "") + Money.short(total.difference))
                .font(.system(size: 12))
                .foregroundStyle(Theme.ink3)
        }
        .monospacedDigit()
    }
}
