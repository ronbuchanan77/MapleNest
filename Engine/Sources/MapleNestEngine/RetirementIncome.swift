import Foundation

/// One Spouse's government benefits and Workplace Pension for one year, before tax.
public struct SpouseBenefits: Sendable, Equatable {
    public var spouseName: String
    public var cpp: Double
    public var oas: Double
    public var workplacePension: Double

    public var total: Double { cpp + oas + workplacePension }

    func scaled(by factor: Double) -> SpouseBenefits {
        SpouseBenefits(spouseName: spouseName, cpp: cpp * factor, oas: oas * factor,
                       workplacePension: workplacePension * factor)
    }
}

/// Money taken out of one Account in one year to fund spending.
public struct AccountWithdrawal: Sendable, Equatable {
    public var accountName: String
    /// The name of the Spouse who owns the Account.
    public var owner: String
    public var type: AccountType
    public var amount: Double
    /// For a Non-registered Account, the part of `amount` that is capital gain (above Cost Base).
    /// Only the inclusion rate's share of it is taxable income.
    public var capitalGain: Double = 0
    /// For a RRIF or LIF, the part of `amount` that was its required minimum.
    public var minimum: Double = 0
}

/// One year of retirement income: what came in, what was drawn, the tax on it and how it met the target.
struct IncomeYear {
    var benefits: [SpouseBenefits]
    var withdrawals: [AccountWithdrawal]
    /// The same withdrawals by Account index, for the Allocation to record (TFSA room comes back next January).
    var draws: [(account: Int, amount: Double)]
    var taxes: [SpouseTax]
    var spendingPhase: String?
    /// The part of `target` from Spending Goals.
    var spendingGoals: Double
    var target: Double
    /// Mortgage payments this year from the Reference Spouse's Retirement Date on, funded on top of the target.
    var mortgage: Double
    var afterTaxIncome: Double
    var shortfall: Double
    var surplus: Double
}

/// One retirement year under a Withdrawal Strategy (WithdrawalStrategy.swift). Internal to the
/// engine; the optimizer (Optimizer.swift) picks the strategy behind the `project` seam.
///
/// Each year after the Snapshot year:
/// 1. The target is the Spending Phase covering the Reference Spouse's age, grown from today's dollars
///    by the Inflation Rate. It starts with the Reference Spouse's Retirement Date: their retirement
///    year gets the months from that date on. Spending Goals landing at that age are added in full,
///    from the retirement year on. Mortgage payments from that date on are added to what has
///    to be funded; earlier ones come out of pay.
/// 2. CPP, OAS and Workplace Pensions come in and are taxed to the Spouse who receives them, with
///    pension income splitting and the OAS recovery tax (`householdTax`). From 65, RRIF and LIF
///    income and RRSP withdrawals (taken as if moved to a RRIF first) are eligible pension income.
/// 3. Every RRIF and LIF pays its minimum, a share of its 1 January balance (RRSPs and LIRAs convert
///    first, see `convert`). A minimum above what the target needs becomes surplus.
/// 4. A Withdrawal Override for the year's Spending Phase replaces the strategy: each kind of Account
///    funds its share of what is still needed, and the strategy's order funds whatever a share could
///    not. Otherwise a meltdown strategy draws each retired Spouse's RRSPs and RRIFs up to its bracket ceiling,
///    and a steady-income strategy up to its level.
///    If after-tax income is still short of the target, the strategy draws on the Accounts of Spouses
///    who have reached their Retirement Date in its order, Cash just before Non-registered (for `nonRegisteredFirst`: Non-registered,
///    then RRSP, Spousal RRSP, RRIF, LIF up to its maximum and FHSA, then TFSA last); Accounts of the
///    same kind in plan order, or for `equalizeSpouses` the lower-income Spouse's first. LIRAs are
///    locked. Withdrawals are grossed up so the money left after the Household's extra tax meets the
///    target: registered withdrawals are fully taxable, Non-registered ones only on the inclusion rate's
///    share of the gain above Cost Base. A Spousal RRSP withdrawal is taxed to the contributing Spouse
///    up to their contributions in the last three years (`SpousalAttribution`), the rest to the owner.
/// 5. Whatever is still missing is the year's Shortfall. The target is never lowered.
/// 6. After-tax income above the target is the year's surplus; `project` saves it through the
///    Allocation like any money coming in.
enum RetirementIncome {
    /// Below this many dollars a Shortfall is rounding, not a Shortfall.
    static let tolerance = 0.005

    static func year(
        _ year: Int, plan: Plan, rules: Rules, balances: inout [AccountBalance], opening: [Double],
        newLIFs: Set<Int> = [], lastReturns: [Double], attribution: inout SpousalAttribution, spendingScale: Double,
        mortgagePayments: [Double] = [], strategy: WithdrawalStrategy = .nonRegisteredFirst
    ) -> IncomeYear {
        let spouses = plan.spouses
        let benefits = spouses.map { spouse in
            SpouseBenefits(
                spouseName: spouse.name,
                cpp: Benefits.cpp(for: spouse, in: year, plan: plan, rules: rules.benefits),
                oas: Benefits.oas(for: spouse, in: year, rules: rules.benefits),
                workplacePension: Benefits.workplacePension(for: spouse, in: year, plan: plan)
            )
        }
        var taxable = benefits.map(\.total)
        var eligible = benefits.map(\.workplacePension)
        var attributed = spouses.map { _ in 0.0 }
        let ages = spouses.map { $0.age(in: year) }
        func household(_ taxable: [Double], _ eligible: [Double]) -> HouseholdTax {
            householdTax(on: spouses.indices.map {
                TaxableIncome(amount: taxable[$0], eligiblePensionIncome: eligible[$0], oas: benefits[$0].oas, age: ages[$0])
            }, indexedRules: rules)
        }

        let referenceAge = spouses.isEmpty ? nil : plan.referenceSpouse.age(in: year)
        let phase = referenceAge.flatMap { plan.spendingPhase(atAge: $0) }
        let share = spendingShare(of: year, plan: plan)
        let inflation = pow(1 + plan.inflationRate, Double(year - plan.startYear))
        // Spending Goals land in full in any spending year, even the part year of retirement.
        let goals = share > 0 ? (referenceAge.map { plan.spendingGoals(atAge: $0) } ?? 0) * spendingScale * inflation : 0
        let target = (phase?.yearlyTarget ?? 0) * spendingScale * share * inflation + goals

        var current = household(taxable, eligible)
        var afterTax = taxable.reduce(0, +) - current.total
        var drawn = [Double](repeating: 0, count: balances.count)
        var gains = [Double](repeating: 0, count: balances.count)
        var minimums = [Double](repeating: 0, count: balances.count)
        var taxableGains = spouses.map { _ in 0.0 }
        var drawOrder: [Int] = []
        let limits = rules.withdrawals
        let inclusion = limits.capitalGainsInclusionRate.value
        let mortgage = fundedMortgage(mortgagePayments, in: year, plan: plan)

        /// The part of a withdrawal from Account `i` that is taxable income, and the part that is
        /// eligible pension income, per dollar drawn.
        func taxShares(_ i: Int, owner o: Int) -> (taxable: Double, eligible: Double) {
            switch balances[i].type {
            // From 65 an RRSP withdrawal is taken as if first moved to a RRIF, which anyone can do at any
            // age, so it is eligible pension income that can be split with the other Spouse.
            case .rrsp, .spousalRRSP, .rrif, .lif: return (1, ages[o] >= 65 ? 1 : 0)
            case .fhsa, .lira: return (1, 0)
            case .nonRegistered: return (balances[i].gainShare * inclusion, 0)
            case .tfsa, .cash: return (0, 0)
            }
        }
        /// The contributing Spouse of a Spousal RRSP, and how much of a withdrawal is still theirs to be taxed on.
        func attributionOf(_ i: Int, owner o: Int) -> (contributor: Int, amount: Double)? {
            guard balances[i].type == .spousalRRSP, spouses.count == 2 else { return nil }
            return (1 - o, attribution.attributable(to: o, in: year))
        }
        /// Each Spouse's taxable and eligible pension income after drawing `x` from Account `i`.
        func incomes(drawing x: Double, from i: Int, owner o: Int) -> (taxable: [Double], eligible: [Double]) {
            let shares = taxShares(i, owner: o)
            var t = taxable, e = eligible
            let toContributor = attributionOf(i, owner: o).map { min(x, $0.amount) } ?? 0
            if let contributor = attributionOf(i, owner: o)?.contributor { t[contributor] += toContributor }
            t[o] += x * shares.taxable - toContributor
            e[o] += (x - toContributor) * shares.eligible
            return (t, e)
        }
        /// After-tax money from drawing `x` from Account `i`, on top of what is already drawn.
        func net(_ x: Double, from i: Int, owner o: Int) -> Double {
            let after = incomes(drawing: x, from: i, owner: o)
            return x - (household(after.taxable, after.eligible).total - current.total)
        }
        /// Draws `amount` from Account `i`, owned by Spouse `o`, and returns what is left after tax.
        func take(_ amount: Double, from i: Int, owner o: Int) -> Double {
            guard amount > 0 else { return 0 }
            let received = net(amount, from: i, owner: o)
            if balances[i].type == .nonRegistered { taxableGains[o] += amount * taxShares(i, owner: o).taxable }
            (taxable, eligible) = incomes(drawing: amount, from: i, owner: o)
            current = household(taxable, eligible)
            if let (contributor, attributable) = attributionOf(i, owner: o), attributable > 0 {
                let toContributor = min(amount, attributable)
                attributed[contributor] += toContributor
                attribution.attribute(toContributor, to: o, in: year)
            }
            gains[i] += balances[i].take(amount)
            if drawn[i] == 0 { drawOrder.append(i) }
            drawn[i] += amount
            afterTax += received
            return received
        }

        // Forced withdrawals: every RRIF and LIF pays at least its minimum, whatever the target.
        for i in balances.indices where [.rrif, .lif].contains(balances[i].type) && !newLIFs.contains(i) {
            let o = ownerIndex(of: balances[i], plan: plan)
            let minimum = limits.rrifMinimumFactor(age: ages[o] - 1) * opening[i]
            minimums[i] = min(minimum, balances[i].amount)
            _ = take(minimums[i], from: i, owner: o)
        }

        /// What Account `i` can still pay this year: its balance, and for a LIF no more than its maximum.
        func available(_ i: Int, owner o: Int) -> Double {
            guard balances[i].type == .lif else { return balances[i].amount }
            return min(balances[i].amount, lifMaximum(i, owner: o, ages: ages, rules: rules, opening: opening,
                                                      lastReturn: lastReturns[i]) - drawn[i])
        }
        /// Draws from Account `i` up to `cap` dollars, only as much as `need` takes after tax.
        func draw(upTo cap: Double, from i: Int, owner o: Int, toward need: Double) -> Double {
            guard cap > 0 else { return 0 }
            let amount = taxShares(i, owner: o).taxable == 0 ? min(cap, need)
                : net(cap, from: i, owner: o) <= need ? cap
                : grossUp(need, upTo: cap) { net($0, from: i, owner: o) }
            return take(amount, from: i, owner: o)
        }

        // A Withdrawal Override for this phase replaces the strategy's own draws (but not the fallback below).
        let override = phase.flatMap { plan.withdrawalOverride(forPhase: $0.name) }
        if override == nil, case .meltdown(let bracket) = strategy, let ceiling = strategy.meltdownCeiling(bracket, rules: rules) {
            // Each retired Spouse's RRSPs and RRIFs fill their taxable income up to the ceiling.
            let melted: Set<AccountType> = [.rrsp, .spousalRRSP, .rrif]
            for i in balances.indices where melted.contains(balances[i].type) {
                guard let o = drawableOwner(of: balances[i], in: year, plan: plan) else { continue }
                _ = take(min(balances[i].amount, max(0, ceiling - taxable[o])), from: i, owner: o)
            }
        }

        var need = target + mortgage - afterTax
        if override == nil, case .steadyIncome(let level) = strategy {
            // Once both Spouses can split RRIF income, what counts is the Household's taxable income:
            // the tax evens it out between them whoever's Account it comes from.
            let splits = ages.count > 1 && ages.allSatisfy { $0 >= 65 }
            let ceiling = level * inflation
            for i in balances.indices where [.rrsp, .spousalRRSP, .rrif].contains(balances[i].type) {
                guard let o = drawableOwner(of: balances[i], in: year, plan: plan) else { continue }
                let room = splits ? ceiling * Double(ages.count) - taxable.reduce(0, +) : ceiling - taxable[o]
                let amount = min(balances[i].amount, max(0, room))
                // Money beyond the target is saved, so without an Account to hold it only the target is drawn.
                need -= plan.holdsSurplus ? take(amount, from: i, owner: o)
                    : draw(upTo: need > tolerance ? amount : 0, from: i, owner: o, toward: need)
            }
        }
        if let override {
            // Each source funds its share of what is needed; a source that runs dry leaves the rest
            // to the strategy's order below.
            let start = need
            for source in WithdrawalSource.allCases {
                var part = start * override.share(of: source)
                for i in balances.indices where source.types.contains(balances[i].type) && part > tolerance {
                    guard let owner = drawableOwner(of: balances[i], in: year, plan: plan) else { continue }
                    let got = draw(upTo: available(i, owner: owner), from: i, owner: owner, toward: min(part, need))
                    part -= got
                    need -= got
                }
            }
        } else if strategy == .equalizeSpouses {
            // Registered money from the Spouse with less taxable income, a step at a time, so their
            // incomes come together; a step is at least `equalizingStep` so the loop ends quickly.
            while need > tolerance {
                let open = balances.indices.compactMap { i -> (i: Int, owner: Int)? in
                    guard WithdrawalStrategy.registered.contains(balances[i].type),
                          let o = drawableOwner(of: balances[i], in: year, plan: plan),
                          available(i, owner: o) > 0 else { return nil }
                    return (i, o)
                }
                guard let lowest = open.min(by: { taxable[$0.owner] < taxable[$1.owner] }) else { break }
                let gap = (taxable.indices.filter { $0 != lowest.owner }.map { taxable[$0] }.min() ?? 0)
                    - taxable[lowest.owner]
                let cap = min(available(lowest.i, owner: lowest.owner), max(gap, Self.equalizingStep))
                need -= draw(upTo: cap, from: lowest.i, owner: lowest.owner, toward: need)
            }
        }
        for kind in strategy.drawOrder where need > tolerance {
            for i in balances.indices where kind.contains(balances[i].type) && need > tolerance {
                guard let owner = drawableOwner(of: balances[i], in: year, plan: plan) else { continue }
                need -= draw(upTo: available(i, owner: owner), from: i, owner: owner, toward: need)
            }
        }

        let shortfall = need > tolerance ? need : 0
        let surplus = max(0, afterTax - target - mortgage)
        // The tax on capital gains: what federal and provincial tax would fall by without the taxable gains.
        let withoutGains = taxableGains.contains { $0 > 0 }
            ? household(spouses.indices.map { taxable[$0] - taxableGains[$0] }, eligible) : current
        let taxes = spouses.indices.map { i in
            var tax = current.taxes[i]
            let incomeTax = tax.federal + tax.provincial
            let without = withoutGains.taxes[i].federal + withoutGains.taxes[i].provincial
            tax.capitalGains = min(max(0, incomeTax), max(0, incomeTax - without))
            return SpouseTax(spouseName: spouses[i].name, taxableIncome: current.incomes[i].amount, tax: tax,
                             pensionSplit: current.pensionSplit[i], attributedIncome: attributed[i])
        }
        let withdrawals = drawOrder.map { i in
            AccountWithdrawal(accountName: balances[i].accountName, owner: balances[i].owner, type: balances[i].type,
                              amount: drawn[i], capitalGain: gains[i], minimum: minimums[i])
        }
        return IncomeYear(benefits: benefits, withdrawals: withdrawals, draws: drawOrder.map { ($0, drawn[$0]) },
                          taxes: taxes, spendingPhase: phase?.name, spendingGoals: goals, target: target, mortgage: mortgage, afterTaxIncome: afterTax,
                          shortfall: shortfall, surplus: surplus)
    }

    /// Converts Accounts at the start of `year`, before anything else happens in it. An RRSP or Spousal
    /// RRSP is a RRIF from the year after its owner reaches the conversion age (71). A LIRA becomes a
    /// LIF in the first year its owner has reached their Retirement Date and the province's earliest LIF age,
    /// and at the latest in the year after the conversion age. Returns the LIRAs that became LIFs this year:
    /// a LIF has no minimum in the year it opens.
    static func convert(_ balances: inout [AccountBalance], in year: Int, plan: Plan, rules: Rules) -> Set<Int> {
        let limits = rules.withdrawals
        var opened: Set<Int> = []
        for i in balances.indices {
            let owner = plan.spouses[ownerIndex(of: balances[i], plan: plan)]
            let age = owner.age(in: year)
            let pastConversion = Double(age) > limits.rrifConversionAge.value
            switch balances[i].type {
            case .rrsp where pastConversion, .spousalRRSP where pastConversion:
                balances[i].type = .rrif
            case .lira where pastConversion
                || (year >= owner.retirementDate.year && Double(age) >= limits.lifEarliestAge.value):
                balances[i].type = .lif
                opened.insert(i)
            default:
                break
            }
        }
        return opened
    }

    /// The most a LIF can pay this year: the greater of the province's table share of the 1 January balance
    /// and last year's investment returns, taken as last year's return rate on that balance.
    private static func lifMaximum(_ i: Int, owner o: Int, ages: [Int], rules: Rules, opening: [Double],
                                   lastReturn: Double) -> Double {
        let share = max(rules.withdrawals.lifMaximumFactor(age: ages[o] - 1), lastReturn)
        return share * opening[i]
    }

    /// The smallest withdrawal `equalizeSpouses` makes at a time once the Spouses' incomes are even.
    private static let equalizingStep = 5_000.0

    /// The index of the Spouse taxed on an Account's withdrawals. An Account whose owner is not a Spouse
    /// counts as the Reference Spouse's.
    private static func ownerIndex(of account: AccountBalance, plan: Plan) -> Int {
        plan.spouses.firstIndex { $0.name == account.owner } ?? 0
    }

    /// The index of the Spouse taxed on an Account's withdrawals, if they have reached their Retirement
    /// Date by `year`; nil if the Account cannot be drawn on yet. An Account whose owner is not a Spouse
    /// counts as the Reference Spouse's.
    private static func drawableOwner(of account: AccountBalance, in year: Int, plan: Plan) -> Int? {
        let index = ownerIndex(of: account, plan: plan)
        return year >= plan.spouses[index].retirementDate.year ? index : nil
    }

    /// The share of `year` that needs spending: none before the Reference Spouse's Retirement Date,
    /// the months from it on in that year, and all of every later year.
    private static func spendingShare(of year: Int, plan: Plan) -> Double {
        guard !plan.spouses.isEmpty else { return 0 }
        let retirement = plan.referenceSpouse.retirementDate
        if year < retirement.year { return 0 }
        if year > retirement.year { return 1 }
        return Double(13 - retirement.month) / 12
    }

    /// The month-by-month Mortgage payments of `year` that fall on or after the Reference Spouse's
    /// Retirement Date month.
    private static func fundedMortgage(_ payments: [Double], in year: Int, plan: Plan) -> Double {
        guard !plan.spouses.isEmpty else { return 0 }
        let retirement = plan.referenceSpouse.retirementDate
        if year < retirement.year { return 0 }
        let first = year > retirement.year ? 1 : retirement.month
        return payments.enumerated().filter { $0.offset + 1 >= first }.reduce(0) { $0 + $1.element }
    }

    /// The withdrawal whose after-tax amount is `need`, to a hundredth of a cent and never short of it.
    /// `net` rises with the amount drawn because no marginal rate reaches 100%, and it is made of straight
    /// stretches, so a straight line between two known points usually lands on the answer. Each round also
    /// halves the range, so it ends as surely as a bisection would.
    private static func grossUp(_ need: Double, upTo available: Double, net: (Double) -> Double) -> Double {
        let precision = 0.0001
        var low = need, high = available
        guard high - low > precision else { return high }
        var netLow = net(low), netHigh = net(high)
        func narrow(to x: Double) {
            guard x > low, x < high else { return }
            let got = net(x)
            if got < need { (low, netLow) = (x, got) } else { (high, netHigh) = (x, got) }
        }
        for _ in 0..<60 where high - low > precision {
            if netHigh > netLow {
                let guess = low + (need - netLow) * (high - low) / (netHigh - netLow)
                narrow(to: guess + precision * 0.4)
                narrow(to: guess - precision * 0.4)
            }
            if high - low > precision { narrow(to: (low + high) / 2) }
        }
        return high
    }
}
