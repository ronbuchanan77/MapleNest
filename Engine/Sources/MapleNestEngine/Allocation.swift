import Foundation

/// How much one Spouse can still put into each Account Type this year, as CRA reports it in My
/// Account, plus what MapleNest needs to project room for later years without Work Income (ADR 0003).
public struct ContributionRoom: Sendable, Equatable, Codable {
    /// The `name` of the Spouse this room belongs to.
    public var spouse: String
    /// This year's RRSP deduction limit. Used by this Spouse's RRSP and by Spousal RRSPs they contribute to.
    @Defaulted<Zero> public var rrspDeductionLimit: Double
    /// This year's TFSA room.
    @Defaulted<Zero> public var tfsaRoom: Double
    /// The new RRSP room this Spouse expects each year while working, from the Notice of Assessment.
    @Defaulted<Zero> public var newRRSPRoomPerYear: Double
    /// This year's FHSA participation room, or nil if this Spouse has no FHSA room.
    public var fhsaRoom: Double?
    /// This Spouse's combined federal and provincial marginal rate while working, or nil if not set.
    /// When set, the tax refund on each RRSP or FHSA contribution is reinvested the next year.
    public var marginalRate: Double?

    public init(spouse: String, rrspDeductionLimit: Double = 0, tfsaRoom: Double = 0, newRRSPRoomPerYear: Double = 0,
                fhsaRoom: Double? = nil, marginalRate: Double? = nil) {
        self.spouse = spouse
        self.rrspDeductionLimit = rrspDeductionLimit
        self.tfsaRoom = tfsaRoom
        self.newRRSPRoomPerYear = newRRSPRoomPerYear
        self.fhsaRoom = fhsaRoom
        self.marginalRate = marginalRate
    }
}

/// The default Allocation order: FHSA first, because a contribution is deductible and comes out
/// tax-free for a first home; then RRSP, for the deduction; then Spousal RRSP, which shares the
/// contributor's RRSP room and evens out retirement income; then TFSA, which grows tax-free and
/// comes out tax-free; and Non-registered takes the rest, since it has no limit.
public enum DefaultAllocationOrder: DefaultValue {
    public static let defaultValue: [AccountType] = [.fhsa, .rrsp, .spousalRRSP, .tfsa, .nonRegistered]
}

extension AccountType {
    /// The Account Types Alex can put in order. RRIFs, LIRAs and LIFs take no new money, and Cash only
    /// takes what fits nowhere else.
    public static let allocatable: [AccountType] = DefaultAllocationOrder.defaultValue
}

extension Plan {
    /// A Spouse's Contribution Room, or none at all if Alex has not entered it.
    public func room(for spouse: String) -> ContributionRoom {
        contributionRoom.first { $0.spouse == spouse } ?? ContributionRoom(spouse: spouse)
    }

    /// The Allocation order with every allocatable Account Type exactly once, so a hand-edited
    /// plan file can never leave money with nowhere to go.
    var effectiveAllocationOrder: [AccountType] {
        var order: [AccountType] = []
        for type in allocationOrder + AccountType.allocatable where AccountType.allocatable.contains(type) && !order.contains(type) {
            order.append(type)
        }
        // Cash has no limit either, so it holds what is left when there is no Non-registered Account.
        return order + [.cash]
    }
}

/// Splits money across Accounts within Contribution Room, and carries room from year to year.
/// Internal to the engine: tests go through `project(plan, rules:, goal:)`.
struct Allocation {
    private let plan: Plan
    private let rules: Rules
    private(set) var year: Int
    private var limits: ContributionLimits
    private var ledgers: [String: Ledger]
    /// Tax refunds on RRSP and FHSA contributions this year, by Spouse, reinvested next year.
    private var refundsEarned: [String: Double] = [:]

    private struct Ledger {
        var rrsp: Double
        var tfsa: Double
        var fhsa: Double?
        /// FHSA contributions made during the plan, towards the lifetime limit.
        var fhsaContributed = 0.0
        /// TFSA withdrawals this year, re-added to TFSA room next January.
        var tfsaWithdrawn = 0.0
    }

    init(plan: Plan, rules: Rules) {
        self.plan = plan
        self.rules = rules
        year = plan.startYear
        limits = rules.indexed(to: plan.startYear, inflationRate: plan.inflationRate).contributionLimits
        ledgers = Dictionary(uniqueKeysWithValues: plan.spouses.map { spouse in
            let room = plan.room(for: spouse.name)
            return (spouse.name, Ledger(rrsp: max(0, room.rrspDeductionLimit), tfsa: max(0, room.tfsaRoom),
                                        fhsa: room.fhsaRoom.map { max(0, $0) }))
        })
    }

    /// Moves to the next calendar year: adds each Spouse's new RRSP room for the part of last year
    /// they worked, the indexed TFSA limit plus last year's TFSA withdrawals, and new FHSA room.
    /// Returns the tax refunds on last year's RRSP and FHSA contributions, by Spouse, to reinvest this year.
    mutating func startNextYear() -> [(spouse: String, amount: Double)] {
        year += 1
        limits = rules.indexed(to: year, inflationRate: plan.inflationRate).contributionLimits
        for spouse in plan.spouses {
            guard var ledger = ledgers[spouse.name] else { continue }
            let room = plan.room(for: spouse.name)
            let worked = Double(SavingYears.monthsWorked(by: spouse, in: year - 1)) / 12
            ledger.rrsp += min(max(0, room.newRRSPRoomPerYear), limits.rrspDollarLimit.value) * worked
            ledger.tfsa += limits.tfsaLimit + ledger.tfsaWithdrawn
            ledger.tfsaWithdrawn = 0
            if let fhsa = ledger.fhsa {
                let lifetimeLeft = max(0, limits.fhsaLifetimeLimit.value - ledger.fhsaContributed)
                let carried = min(fhsa, limits.fhsaCarryForwardMaximum.value)
                ledger.fhsa = min(carried + limits.fhsaAnnualLimit.value, lifetimeLeft)
            }
            ledgers[spouse.name] = ledger
        }
        let refunds = plan.spouses.compactMap { spouse in
            refundsEarned[spouse.name].map { (spouse: spouse.name, amount: $0) }
        }
        refundsEarned = [:]
        return refunds
    }

    /// Places money coming into the Household on `date`. Each Account Type in the Allocation order
    /// is filled up to its room before the next; within a type, `spouse`'s Accounts come first.
    /// A pinned Account takes what fits in its room first. Returns how much each Account received;
    /// anything left over when there is no Non-registered or Cash Account is not placed.
    mutating func place(_ amount: Double, on date: CalendarDate, tiedTo spouse: String?, pinnedTo pinned: Int? = nil)
        -> [(account: Int, amount: Double)] {
        var left = amount
        var placed: [(account: Int, amount: Double)] = []
        func fill(_ i: Int) {
            let put = min(left, room(in: i, on: date))
            guard put > 0 else { return }
            consume(put, in: i, on: date)
            placed.append((i, put))
            left -= put
        }
        if let pinned { fill(pinned) }
        for type in plan.effectiveAllocationOrder where left > 0 {
            for i in accounts(of: type, tiedTo: spouse) where left > 0 { fill(i) }
        }
        return placed
    }

    /// Records money leaving an Account. TFSA withdrawals come back as room next January.
    mutating func withdraw(_ amount: Double, from i: Int) {
        let account = plan.accounts[i]
        guard account.type == .tfsa, amount > 0 else { return }
        ledgers[account.owner]?.tfsaWithdrawn += amount
    }

    /// Accounts of one type, those that `spouse` owns (or contributes to, for Spousal RRSPs) first.
    private func accounts(of type: AccountType, tiedTo spouse: String?) -> [Int] {
        let all = plan.accounts.indices.filter { plan.accounts[$0].type == type }
        guard let spouse else { return all }
        let first = all.filter { contributor(to: plan.accounts[$0]) == spouse }
        return first + all.filter { !first.contains($0) }
    }

    /// Whose room a contribution to the Account uses: the owner, or for a Spousal RRSP the other Spouse.
    private func contributor(to account: Account) -> String {
        guard account.type == .spousalRRSP else { return account.owner }
        return plan.spouses.first { $0.name != account.owner }?.name ?? account.owner
    }

    private func room(in i: Int, on date: CalendarDate) -> Double {
        let account = plan.accounts[i]
        let ledger = ledgers[contributor(to: account)]
        switch account.type {
        case .nonRegistered, .cash:
            return .infinity
        case .rrif, .lira, .lif:
            return 0
        case .rrsp, .spousalRRSP:
            // With no spouse there is nobody to contribute to a Spousal RRSP.
            if account.type == .spousalRRSP && plan.spouses.count < 2 { return 0 }
            guard rrspOpen(for: account, on: date) else { return 0 }
            return ledger?.rrsp ?? 0
        case .tfsa:
            return ledger?.tfsa ?? 0
        case .fhsa:
            guard let owner = plan.spouse(named: account.owner),
                  date.year <= owner.birthYear + Int(limits.fhsaLastContributionAge.value) else { return 0 }
            return ledger?.fhsa ?? 0
        }
    }

    /// RRSP contributions stop at the contributor's Retirement Date, or at the end of the year the
    /// annuitant (the owner) turns 71, whichever comes first.
    private func rrspOpen(for account: Account, on date: CalendarDate) -> Bool {
        guard let contributor = plan.spouse(named: contributor(to: account)),
              let annuitant = plan.spouse(named: account.owner) else { return false }
        return date < contributor.retirementDate
            && date.year <= annuitant.birthYear + Int(limits.rrspLastContributionAge.value)
    }

    private mutating func consume(_ amount: Double, in i: Int, on date: CalendarDate) {
        let account = plan.accounts[i]
        let name = contributor(to: account)
        switch account.type {
        case .rrsp, .spousalRRSP:
            ledgers[name]?.rrsp -= amount
            if let rate = plan.room(for: name).marginalRate, rate > 0 {
                refundsEarned[name, default: 0] += amount * rate
            }
        case .tfsa:
            ledgers[name]?.tfsa -= amount
        case .fhsa:
            ledgers[name]?.fhsa? -= amount
            ledgers[name]?.fhsaContributed += amount
            if let rate = plan.room(for: name).marginalRate, rate > 0 {
                refundsEarned[name, default: 0] += amount * rate
            }
        case .nonRegistered, .cash, .rrif, .lira, .lif:
            break
        }
    }
}
