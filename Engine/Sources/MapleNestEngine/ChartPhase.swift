import Foundation

/// A run of years shaded on the yearly charts.
public struct ChartPhase: Sendable, Equatable {
    public enum Kind: String, Sendable, CaseIterable {
        /// Either Spouse is still working and saving (the Saving years).
        case saving
        /// Both have stopped working, and neither CPP nor OAS has started.
        case bridge
        /// CPP or OAS has started.
        case benefits
        /// Either Spouse is 72 or older, when RRIF minimum withdrawals apply.
        case rrif

        public var label: String {
            switch self {
            case .saving: "Saving"
            case .bridge: "Bridge to benefits"
            case .benefits: "Benefits start"
            case .rrif: "RRIF years"
            }
        }
    }

    public var kind: Kind
    public var years: ClosedRange<Int>

    public init(kind: Kind, years: ClosedRange<Int>) {
        self.kind = kind
        self.years = years
    }

    public var label: String { kind.label }
}

extension Projection {
    /// The phases to shade on the yearly charts, in order, each a run of consecutive years. A year is
    /// Saving while either Spouse works any month of it; otherwise RRIF years once either Spouse is 72;
    /// otherwise Benefits start once either receives CPP or OAS; otherwise the bridge to benefits.
    public func phases(for plan: Plan) -> [ChartPhase] {
        var phases: [ChartPhase] = []
        for year in years {
            let kind: ChartPhase.Kind
            if plan.spouses.contains(where: { SavingYears.monthsWorked(by: $0, in: year.year) > 0 }) {
                kind = .saving
            } else if year.ages.contains(where: { $0 >= 72 }) {
                kind = .rrif
            } else if year.benefits.contains(where: { $0.cpp + $0.oas > 0 }) {
                kind = .benefits
            } else {
                kind = .bridge
            }
            if let last = phases.last, last.kind == kind, last.years.upperBound == year.year - 1 {
                phases[phases.count - 1].years = last.years.lowerBound...year.year
            } else {
                phases.append(ChartPhase(kind: kind, years: year.year...year.year))
            }
        }
        return phases
    }
}

extension Projection {
    /// The year `step` years from `year`, kept within the Projection: how the Year Detail panel steps.
    public func year(_ year: Int, steppedBy step: Int) -> Int {
        guard let first = years.first?.year, let last = years.last?.year else { return year }
        return min(last, max(first, year + step))
    }
}
