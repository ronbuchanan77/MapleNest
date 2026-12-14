import Foundation

/// The Household's tax for one year, after choosing how much eligible pension income to split.
public struct HouseholdTax: Sendable, Equatable {
    /// Each Spouse's income after pension splitting, in the order given.
    public var incomes: [TaxableIncome]
    /// Each Spouse's tax on that income, including the OAS recovery tax.
    public var taxes: [TaxBreakdown]
    /// Eligible pension income each Spouse received from the other (positive) or allocated to them (negative).
    public var pensionSplit: [Double]

    /// Both Spouses' tax added together.
    public var total: Double { taxes.reduce(0) { $0 + $1.total } }
}

/// Both Spouses' tax for one year with pension income splitting (Form T1032): up to half of one
/// Spouse's eligible pension income can be taxed as the other's. A split is chosen only when it lowers
/// their combined tax; of splits that tie, the smallest. The part moved stays eligible pension income
/// for the Spouse who receives it; OAS never moves.
public func householdTax(on incomes: [TaxableIncome], in year: Int, rules: Rules, inflationRate: Double) -> HouseholdTax {
    householdTax(on: incomes, indexedRules: rules.indexed(to: year, inflationRate: inflationRate))
}

/// Household tax with rules already indexed to the year.
///
/// Tax is not smooth in the amount moved (credits phase out, the Health Premium steps, OAS is
/// recovered), so the search tries evenly spaced amounts and the amount that evens out both incomes,
/// then looks closer twice around the best: within about a thousandth of the most that can move.
func householdTax(on incomes: [TaxableIncome], indexedRules rules: Rules) -> HouseholdTax {
    let unsplit = HouseholdTax(incomes: incomes, taxes: incomes.map { incomeTax(on: $0, indexedRules: rules) },
                               pensionSplit: incomes.map { _ in 0 })
    guard incomes.count == 2 else { return unsplit }
    var best = unsplit
    for (from, to) in [(0, 1), (1, 0)] {
        let most = rules.couple.pensionSplitMaximumShare.value * max(0, incomes[from].eligiblePensionIncome)
        guard most > 0 else { continue }
        func moving(_ moved: Double) -> [TaxableIncome] {
            var split = incomes
            split[from].amount -= moved
            split[from].eligiblePensionIncome -= moved
            split[to].amount += moved
            split[to].eligiblePensionIncome += moved
            return split
        }
        func total(_ moved: Double) -> Double {
            let split = moving(moved)
            return incomeTax(on: split[0], indexedRules: rules).total + incomeTax(on: split[1], indexedRules: rules).total
        }

        // The lowest combined tax found, ties going to the smaller amount.
        var moved = 0.0
        var lowest = unsplit.total
        func look(_ amount: Double) {
            let t = total(amount)
            if t < lowest - 0.005 || (abs(t - lowest) <= 0.005 && amount < moved) {
                moved = amount
                lowest = t
            }
        }
        let steps = 32.0
        for k in stride(from: 1.0, through: steps, by: 1) { look(most * k / steps) }
        look(min(most, max(0, (incomes[from].amount - incomes[to].amount) / 2)))
        var step = most / steps
        for _ in 0..<2 {
            let low = max(0, moved - step), high = min(most, moved + step)
            step = (high - low) / 16
            for k in stride(from: 0.0, through: 16, by: 1) { look(low + step * k) }
        }

        if moved > 0 && lowest < best.total - 0.005 {
            let split = moving(moved)
            var pensionSplit = [0.0, 0.0]
            pensionSplit[from] = -moved
            pensionSplit[to] = moved
            best = HouseholdTax(incomes: split, taxes: split.map { incomeTax(on: $0, indexedRules: rules) },
                                pensionSplit: pensionSplit)
        }
    }
    return best
}

/// Spousal RRSP contributions made during the plan, kept so withdrawals can be attributed to the
/// contributor. Internal to the engine.
///
/// A withdrawal from a Spousal RRSP is taxed to the contributing Spouse up to what they put into
/// Spousal RRSPs for the annuitant in the year of the withdrawal and the two years before, less what
/// was already attributed for those contributions (Income Tax Act s. 146(8.3), Form T2205). Each
/// contribution is attributed once, oldest first. Contributions from before the Snapshot are unknown.
struct SpousalAttribution {
    private let years: Int
    /// Contributions not yet attributed, oldest first, by the annuitant's Spouse index.
    private var unattributed: [Int: [(year: Int, amount: Double)]] = [:]

    init(rules: Rules) {
        years = Int(rules.couple.spousalAttributionYears.value)
    }

    /// Records money placed into an Account; only Spousal RRSPs matter.
    mutating func record(_ amount: Double, into account: Account, in year: Int, plan: Plan) {
        guard account.type == .spousalRRSP, amount > 0,
              let annuitant = plan.spouses.firstIndex(where: { $0.name == account.owner }) else { return }
        unattributed[annuitant, default: []].append((year, amount))
    }

    /// How much of a withdrawal from the annuitant's Spousal RRSP in `year` is still the contributor's income.
    func attributable(to annuitant: Int, in year: Int) -> Double {
        unattributed[annuitant, default: []].filter { $0.year > year - years }.reduce(0) { $0 + $1.amount }
    }

    /// Marks `amount` of the annuitant's withdrawals in `year` as taxed to the contributor.
    mutating func attribute(_ amount: Double, to annuitant: Int, in year: Int) {
        var left = amount
        var list = unattributed[annuitant, default: []]
        for k in list.indices where list[k].year > year - years && left > 0 {
            let used = min(left, list[k].amount)
            list[k].amount -= used
            left -= used
        }
        unattributed[annuitant] = list.filter { $0.amount > 0 }
    }
}
