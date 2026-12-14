import MapleNestEngine
import SwiftUI

/// Words for the headline answer: does the money last, the run-out age, the surplus or Shortfall and
/// the most income the plan supports.
enum Headline {
    static func percent(_ fraction: Double) -> String { "\(Int((fraction * 100).rounded()))%" }

    /// "Your money lasts past 95 with $1.2M left" or "Money runs out at 76", or nil without Spending Phases.
    static func title(_ projection: Projection, plan: Plan) -> String? {
        guard !plan.spendingPhases.isEmpty else { return nil }
        if let age = projection.runOutAge { return "Money runs out at \(age)" }
        let endAge = projection.years.last?.ages.first ?? plan.referenceSpouse.planEndAge
        return "Your money lasts past \(endAge) with \(Money.short(projection.endingBalance)) left"
    }

    /// "Up to $96,000 a year is affordable in the go-go years." for the first Spending Phase.
    static func detail(_ projection: Projection, plan: Plan) -> String? {
        guard let first = plan.spendingPhases.first, let most = projection.mostIncomeSupported(in: first) else { return nil }
        return "Up to \(Money.full(most)) a year in today's dollars is affordable in the \(first.name.lowercased()) years, with the other phases scaled the same way."
    }
}

/// The Overview's "Will our money last?" card.
struct AnswerCard: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let projection = workspace.projection
        let plan = workspace.plan
        Card {
            CardTitle(title: "Will our money last?",
                      subtitle: plan.spendingPhases.isEmpty
                        ? "Add Spending Phases on Spending and goals to get the answer."
                        : "Spending Phases funded after tax by benefits and withdrawals, in the dollars chosen above")
            if !plan.spendingPhases.isEmpty {
                HStack(alignment: .top, spacing: 28) {
                    figure("Money lasts", projection.runOutAge.map { "To \($0)" } ?? "Past \(projection.years.last?.ages.first ?? 95)",
                           color: projection.moneyLasts ? CheckInFormat.good : CheckInFormat.bad)
                    figure("Plan funded", projection.fundedPercent.map(Headline.percent) ?? "—")
                    if projection.moneyLasts {
                        figure("Left at the end", Money.short(projection.endingBalance))
                    } else {
                        figure("Total shortfall", Money.short(projection.totalShortfall), color: CheckInFormat.bad)
                        figure("Years short", "\(projection.yearsShort)")
                    }
                    if let first = plan.spendingPhases.first, let most = projection.mostIncomeSupported(in: first) {
                        figure("Most \(first.name.lowercased()) income", Money.short(most) + " a year")
                    }
                    if let met = projection.legacyTargetMet {
                        figure("Legacy target", met ? "Met" : "Missed", color: met ? CheckInFormat.good : CheckInFormat.bad)
                    }
                }
                .monospacedDigit()
            }
        }
    }

    private func figure(_ label: String, _ value: String, color: Color = Theme.ink) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 12)).foregroundStyle(Theme.ink2)
            Text(value).font(.system(size: 20, weight: .semibold)).foregroundStyle(color)
        }
        .accessibilityElement(children: .combine)
    }
}
