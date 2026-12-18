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
