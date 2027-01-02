import Foundation

/// One line of a Spouse's tax, as the Taxes view and Year Detail panel show it.
public struct TaxLine: Sendable, Equatable {
    /// The lines in the order they are shown. A new kind of tax gets a case here and a line in
    /// `TaxBreakdown.lines`.
    public enum Kind: String, Sendable, CaseIterable {
        case federal
        case provincial
        /// Federal and provincial tax caused by capital gains on Non-registered withdrawals, taken out of
        /// the federal and provincial lines in proportion.
        case capitalGains
        /// The OAS recovery tax (clawback).
        case oasRecovery

        /// The line's name for a Household in `province`.
        public func label(in province: Province) -> String {
            switch self {
            case .federal: "Federal tax"
            case .provincial: province.taxLabel
            case .capitalGains: "Tax on capital gains"
            case .oasRecovery: "OAS recovery"
            }
        }
    }

    public var kind: Kind
    public var amount: Double

    public init(kind: Kind, amount: Double) {
        self.kind = kind
        self.amount = amount
    }
}

extension TaxBreakdown {
    /// This tax split into the lines that add up to `total`. Provincial includes Ontario's surtax and Health
    /// Premium, less the provincial tax reduction. Tax on capital gains comes out of federal and provincial
    /// in proportion to each.
    public var lines: [TaxLine] {
        let income = federal + provincial
        let gainsShare = income > 0 ? min(1, max(0, capitalGains / income)) : 0
        return [TaxLine(kind: .federal, amount: federal * (1 - gainsShare)),
                TaxLine(kind: .provincial, amount: provincial * (1 - gainsShare)),
                TaxLine(kind: .capitalGains, amount: income * gainsShare),
                TaxLine(kind: .oasRecovery, amount: oasRecovery)]
    }
}

extension ProjectionYear {
    /// This year's tax by line, one per `TaxLine.Kind` in order (zero where none), for one Spouse or,
    /// with nil, both.
    public func taxLines(for owner: String?) -> [TaxLine] {
        let lines = taxes.filter { owner == nil || $0.spouseName == owner }.flatMap(\.tax.lines)
        return TaxLine.Kind.allCases.map { kind in
            TaxLine(kind: kind, amount: lines.filter { $0.kind == kind }.reduce(0) { $0 + $1.amount })
        }
    }

    /// Whether any shown Spouse repaid OAS through the recovery tax this year.
    public func hasOASClawback(for owner: String?) -> Bool {
        taxLines(for: owner).contains { $0.kind == .oasRecovery && $0.amount > 0 }
    }
}

/// Totals over the whole Projection, for comparing plans at a glance.
public struct LifetimeTotals: Sendable, Equatable {
    /// After-tax spending toward the Spending Phase targets and Spending Goals. Always the Household's.
    public var spending: Double
    public var tax: Double
    public var cpp: Double
    public var oas: Double
    /// The years in which OAS recovery tax was paid.
    public var yearsWithOASClawback: Int
}

extension Projection {
    /// Lifetime totals of spending, tax, CPP and OAS, and the years with OAS clawback, for one Spouse
    /// or, with nil, both. Amounts are in whichever dollars the Projection is valued in.
    public func lifetimeTotals(for owner: String?) -> LifetimeTotals {
        func shown(_ name: String) -> Bool { owner == nil || name == owner }
        var totals = LifetimeTotals(spending: 0, tax: 0, cpp: 0, oas: 0, yearsWithOASClawback: 0)
        for year in years {
            totals.spending += year.cashFlow.moneyOut.filter { $0.kind == .spending || $0.kind == .spendingGoal }.reduce(0) { $0 + $1.amount }
            totals.tax += year.taxes.filter { shown($0.spouseName) }.reduce(0) { $0 + $1.tax.total }
            totals.cpp += year.benefits.filter { shown($0.spouseName) }.reduce(0) { $0 + $1.cpp }
            totals.oas += year.benefits.filter { shown($0.spouseName) }.reduce(0) { $0 + $1.oas }
            if year.hasOASClawback(for: owner) { totals.yearsWithOASClawback += 1 }
        }
        return totals
    }
}
