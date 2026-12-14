import MapleNestEngine
import SwiftUI

/// Overview: changes the engine found that improve the plan on its Optimization Goal, largest first,
/// each with its dollar effect, a one-click apply (with undo) and a way to try it as a Scenario.
struct OpportunitiesCard: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let goal = workspace.plan.optimizationGoal
        Card {
            CardTitle(title: "Opportunities",
                      subtitle: "Changes that improve the plan for \u{201C}\(goal.title)\u{201D}, in the dollars chosen above")
            if let title = workspace.undoableOpportunity {
                HStack {
                    Text("Applied: \(title)").foregroundStyle(Theme.ink2)
                    Spacer()
                    Button("Undo") { workspace.undoOpportunity() }
                        .buttonStyle(OutlineButtonStyle())
                }
                .font(.system(size: 13))
                .padding(.bottom, 8)
            }
            if let list = workspace.opportunities {
                if list.isEmpty {
                    Text("No changes found that would improve the plan. The start ages and withdrawals are already the best the engine can find.")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.ink2)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(list.enumerated()), id: \.offset) { i, opportunity in
                            if i > 0 { Rectangle().fill(Theme.line).frame(height: 1) }
                            row(opportunity)
                        }
                    }
                }
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Trying start ages and withdrawals…").foregroundStyle(Theme.ink2)
                }
                .font(.system(size: 13))
            }
        }
    }

    private func row(_ opportunity: Opportunity) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(opportunity.title).fontWeight(.medium)
                Text(OpportunityFormat.effect(opportunity, in: workspace.dollars))
                    .foregroundStyle(CheckInFormat.good)
                    .monospacedDigit()
            }
            Spacer()
            Button("Make a Scenario") { workspace.newScenario(from: opportunity) }
                .buttonStyle(OutlineButtonStyle())
                .help("Copies the plan into a new Scenario with this change, leaving this plan as it is")
            Button("Apply") { workspace.apply(opportunity) }
                .buttonStyle(PrimaryButtonStyle())
                .help("Makes this change to the plan on screen; you can undo it")
        }
        .font(.system(size: 13))
        .padding(.vertical, 9)
        .accessibilityElement(children: .contain)
    }
}

enum OpportunityFormat {
    /// "+$42,300 estate", "−$18,900 lifetime tax", "+$2,100 a year of spending".
    static func effect(_ opportunity: Opportunity, in dollars: Dollars) -> String {
        let amount = Money.full(opportunity.effect(in: dollars))
        switch opportunity.measure {
        case .estate: return "+\(amount) left at the end"
        case .lifetimeTax: return "\(amount) less lifetime tax"
        case .yearlySpending: return "+\(amount) a year of spending"
        case .shortfall: return "\(amount) less shortfall"
        }
    }
}
