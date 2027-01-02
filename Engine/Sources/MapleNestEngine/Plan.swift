import Foundation

/// The Household's plan inputs: Spouses, Accounts, the saving years (Recurring Contributions and
/// One-time Events), the Spending Phases, each Spouse's benefits and the plan-wide rates.
///
/// Every field added after the first plan file format is `@Defaulted`, so plan files written before
/// it existed still open (docs/plan-json-format.md).
public struct Plan: Sendable, Equatable, Codable {
    /// The calendar year of the Snapshot, which is the first year of the Projection.
    public var startYear: Int
    /// One or two Spouses (a single person is a Household of one). The first is the Reference Spouse.
    public var spouses: [Spouse] {
        didSet { applyRetirementLinks() }
    }
    public var accounts: [Account]
    /// InvestmentTracker account IDs Alex removed from the plan, so a later read does not offer them as new.
    @Defaulted<Empty<String>> public var removedTrackerIDs: [String] = []
    /// The province both Spouses live in, which sets their provincial tax and LIF rules (Province.swift).
    @Defaulted<DefaultProvince> public var province: Province = .ontario
    /// The single yearly rate that turns today's dollars into future dollars.
    public var inflationRate: Double
    /// The plan-wide Expected Return. Accounts that use the default follow it when it changes.
    @Defaulted<DefaultReturn> public var defaultReturn: Double {
        didSet {
            for i in accounts.indices where accounts[i].usesDefaultReturn {
                accounts[i].expectedReturn = defaultReturn
            }
        }
    }
    /// How far a year's return can swing around each Account's Expected Return in the Stress Test:
    /// the standard deviation of yearly returns, e.g. 0.10 for 10%. Plan-wide.
    @Defaulted<DefaultVolatility> public var volatility: Double = DefaultVolatility.defaultValue
    /// The share of investments in stocks, the rest in bonds, e.g. 0.60 for 60%. Plan-wide.
    /// Changing it moves a `volatility` that matched it to match again.
    @Defaulted<DefaultStockShare> public var stockShare: Double = DefaultStockShare.defaultValue {
        didSet {
            if abs(volatility - Self.volatility(ofStockShare: oldValue)) < 1e-9 { matchVolatilityToStocks() }
        }
    }
    @Defaulted<Empty<RecurringContribution>> public var recurringContributions: [RecurringContribution] {
        didSet { applyRetirementLinks() }
    }
    @Defaulted<Empty<OneTimeEvent>> public var oneTimeEvents: [OneTimeEvent] {
        didSet { applyRetirementLinks() }
    }
    /// The after-tax yearly spending targets, keyed to the Reference Spouse's age (SpendingPhase.swift).
    @Defaulted<Empty<SpendingPhase>> public var spendingPhases: [SpendingPhase] {
        didSet { applyRetirementLinks() }
    }
    /// Extra spending on top of the Spending Phases, one-off or repeating (SpendingGoal.swift).
    @Defaulted<Empty<SpendingGoal>> public var spendingGoals: [SpendingGoal] = [] {
        didSet { applyRetirementLinks() }
    }
    /// What the Withdrawal Strategy is chosen for (Optimizer.swift). Pass it to `project(plan, rules:, goal:)`.
    @Defaulted<DefaultOptimizationGoal> public var optimizationGoal: OptimizationGoal = .largestEstate
    /// Shares by kind of Account that replace the optimizer's withdrawals for a Spending Phase, at most
    /// one per phase (WithdrawalOverride.swift).
    @Defaulted<Empty<WithdrawalOverride>> public var withdrawalOverrides: [WithdrawalOverride] = []
    /// The after-tax estate the Household wants to leave at the end of the plan, in today's dollars,
    /// or nil for none.
    public var legacyTarget: Double?
    /// Each Spouse's Contribution Room this year, as entered from CRA My Account. A Spouse with no
    /// entry has none (see `room(for:)`).
    @Defaulted<Empty<ContributionRoom>> public var contributionRoom: [ContributionRoom] = []
    /// The Account Types an Allocation fills, first to last. Alex can reorder it.
    @Defaulted<DefaultAllocationOrder> public var allocationOrder: [AccountType] = DefaultAllocationOrder.defaultValue
    /// When Alex last updated Contribution Room, for the January reminder. Nil if never.
    public var contributionRoomUpdated: CalendarDate?
    /// The InvestmentTracker month ("YYYY-MM") the Snapshot balances come from, or nil before the first read.
    public var snapshotMonth: String?
    /// The InvestmentTracker month ("YYYY-MM") Plan-vs-Actual compares from: the baseline Projection
    /// starts from that month's balances. Set at the first Snapshot and kept as later Snapshots move on.
    public var trackingStartMonth: String?
    /// The Household's Home, or nil if it has none (or Alex has not entered it). Absent in older plan files.
    public var home: Home? {
        didSet { applyRetirementLinks() }
    }
    /// The Mortgage against the Home, or nil for none. Absent in older plan files.
    public var mortgage: Mortgage?

    public init(
        startYear: Int,
        spouses: [Spouse],
        accounts: [Account],
        inflationRate: Double,
        defaultReturn: Double = DefaultReturn.defaultValue,
        recurringContributions: [RecurringContribution] = [],
        oneTimeEvents: [OneTimeEvent] = [],
        spendingPhases: [SpendingPhase] = []
    ) {
        self.startYear = startYear
        self.spouses = spouses
        self.accounts = accounts
        self.inflationRate = inflationRate
        self.defaultReturn = defaultReturn
        self.recurringContributions = recurringContributions
        self.oneTimeEvents = oneTimeEvents
        self.spendingPhases = spendingPhases
        applyRetirementLinks()
    }

    public var referenceSpouse: Spouse { spouses[0] }

    /// The First Spending Year: the Reference Spouse's retirement year, when spending starts. Before
    /// it the Projection only saves, with no withdrawals, benefits or tax, even for a Spouse who retired
    /// earlier, because MapleNest never models work income (ADR 0003).
    public var firstSpendingYear: Int { spouses.isEmpty ? startYear : referenceSpouse.retirementDate.year }

    /// How far a portfolio's yearly returns swing with `share` in stocks and the rest in bonds: stocks swing 16%,
    /// bonds 7%, independently of each other. To a tenth of a percent, so 60% is the default 10%.
    public static func volatility(ofStockShare share: Double) -> Double {
        let (stocks, bonds) = (share * 0.16, (1 - share) * 0.07)
        return ((stocks * stocks + bonds * bonds).squareRoot() * 1000).rounded() / 1000
    }

    public var volatilityMatchesStocks: Bool { abs(volatility - Self.volatility(ofStockShare: stockShare)) < 1e-9 }

    public mutating func matchVolatilityToStocks() { volatility = Self.volatility(ofStockShare: stockShare) }

    public func spouse(named name: String) -> Spouse? { spouses.first { $0.name == name } }

    /// Renames a Spouse everywhere the plan refers to them by name. False, changing nothing, if there
    /// is no Spouse `name`, or the new name is blank or already the other Spouse's (ignoring case).
    @discardableResult
    public mutating func renameSpouse(_ name: String, to newName: String) -> Bool {
        let newName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let index = spouses.firstIndex(where: { $0.name == name }),
              isFree(newName, ignoring: index) else { return false }
        spouses[index].name = newName
        for i in accounts.indices where accounts[i].owner == name { accounts[i].owner = newName }
        for i in recurringContributions.indices where recurringContributions[i].spouse == name {
            recurringContributions[i].spouse = newName
        }
        for i in contributionRoom.indices where contributionRoom[i].spouse == name {
            contributionRoom[i].spouse = newName
        }
        moveRetirementLinks(from: name, to: newName)
        return true
    }

    /// Adds a second Spouse, starting with the Reference Spouse's dates and no benefits or room.
    /// False if there already is one, or the name is blank or taken.
    @discardableResult
    public mutating func addSpouse(named name: String) -> Bool {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard spouses.count == 1, isFree(name) else { return false }
        spouses.append(Spouse(name: name, birthDate: referenceSpouse.birthDate,
                              retirementDate: referenceSpouse.retirementDate, planEndAge: referenceSpouse.planEndAge))
        return true
    }

    /// Removes the second Spouse. Their Accounts and Recurring Contributions become the Reference
    /// Spouse's, their Contribution Room goes, and Spousal RRSPs become RRSPs.
    public mutating func removeSpouse() {
        guard spouses.count > 1 else { return }
        let gone = spouses.remove(at: 1).name
        let kept = referenceSpouse.name
        for i in accounts.indices {
            if accounts[i].owner == gone { accounts[i].owner = kept }
            if accounts[i].type == .spousalRRSP { accounts[i].type = .rrsp }
        }
        for i in recurringContributions.indices where recurringContributions[i].spouse == gone {
            recurringContributions[i].spouse = kept
        }
        contributionRoom.removeAll { $0.spouse == gone }
        moveRetirementLinks(from: gone, to: kept)
    }

    /// Splits a range in two on 1 January halfway through its saving years; the later half keeps the
    /// amount and the end. Does nothing to a range within a single year.
    public mutating func splitContribution(at index: Int) {
        let contribution = recurringContributions[index]
        guard let years = savingYears(of: contribution), years.lowerBound < years.upperBound else { return }
        let middle = CalendarDate((years.lowerBound + years.upperBound + 1) / 2, 1, 1)
        var later = contribution
        later.start = middle
        later.startRetirement = nil
        recurringContributions[index].end = middle
        recurringContributions[index].endRetirement = nil
        recurringContributions.insert(later, at: index + 1)
    }

    /// The calendar years a Recurring Contribution saves in, or nil if it never does.
    public func savingYears(of contribution: RecurringContribution) -> ClosedRange<Int>? {
        guard let spouse = spouse(named: contribution.spouse) else { return nil }
        let end = contribution.end ?? spouse.retirementDate
        let first = max(startYear + 1, contribution.start?.year ?? startYear)
        let last = end.month == 1 ? end.year - 1 : end.year
        return first <= last ? first...last : nil
    }

    private func isFree(_ name: String, ignoring index: Int? = nil) -> Bool {
        !name.isEmpty && !spouses.indices.contains {
            $0 != index && spouses[$0].name.caseInsensitiveCompare(name) == .orderedSame
        }
    }

    /// Makes an Account follow the plan-wide Expected Return, or keep its own rate.
    public mutating func setUsesDefaultReturn(_ uses: Bool, forAccountAt index: Int) {
        accounts[index].usesDefaultReturn = uses
        if uses { accounts[index].expectedReturn = defaultReturn }
    }
}

/// A day in the calendar, written in plan files as "YYYY-MM-DD".
public struct CalendarDate: Sendable, Hashable, Comparable, Codable, CustomStringConvertible {
    public var year: Int
    public var month: Int
    public var day: Int

    public init(_ year: Int, _ month: Int, _ day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// The same day `months` later, or the last day of that month if it is shorter: one month
    /// after 31 January is the end of February.
    func adding(months: Int) -> CalendarDate {
        let total = year * 12 + month - 1 + months
        let (newYear, newMonth) = (total / 12, total % 12 + 1)
        let leap = newYear % 4 == 0 && (newYear % 100 != 0 || newYear % 400 == 0)
        let length = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][newMonth - 1]
        return CalendarDate(newYear, newMonth, min(day, length))
    }

    public static func < (a: CalendarDate, b: CalendarDate) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    public var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    public init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                                                    debugDescription: "Expected a date as YYYY-MM-DD, got \"\(text)\""))
        }
        self.init(parts[0], parts[1], parts[2])
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

/// An age in completed years and months, such as 58 years and 2 months.
public struct RetirementAge: Sendable, Equatable {
    public var years: Int
    public var months: Int

    public init(years: Int, months: Int) {
        self.years = years
        self.months = months
    }
}

public struct Spouse: Sendable, Equatable, Codable {
    public var name: String
    public var birthDate: CalendarDate
    /// The date this Spouse stops contributing. Recurring Contributions tied to them stop here.
    public var retirementDate: CalendarDate
    /// The age at which the Projection stops for this Spouse.
    public var planEndAge: Int
    /// Yearly CPP retirement pension at 65 in today's dollars, from My Service Canada Account. Zero until entered.
    public var cppEstimate: Double = 0
    /// The age CPP starts, 60 to 70.
    public var cppStartAge: Int = 65
    /// The age OAS starts, 65 to 70.
    public var oasStartAge: Int = 65
    /// Set when CPP or OAS starts at a retirement: the start age then follows it, within its limits.
    public var cppRetirement: RetirementLink?
    public var oasRetirement: RetirementLink?
    /// Years lived in Canada after 18, which set the share of a full OAS pension (40 or more is full).
    public var oasResidenceYears: Int = 40
    /// A pension InvestmentTracker cannot see, or nil for none.
    public var workplacePension: WorkplacePension?

    public init(name: String, birthDate: CalendarDate, retirementDate: CalendarDate, planEndAge: Int = 95,
                cppEstimate: Double = 0, cppStartAge: Int = 65, oasStartAge: Int = 65, oasResidenceYears: Int = 40,
                workplacePension: WorkplacePension? = nil) {
        self.name = name
        self.birthDate = birthDate
        self.retirementDate = retirementDate
        self.planEndAge = planEndAge
        self.cppEstimate = cppEstimate
        self.cppStartAge = cppStartAge
        self.oasStartAge = oasStartAge
        self.oasResidenceYears = oasResidenceYears
        self.workplacePension = workplacePension
    }

    /// A Spouse known only by birth year: born 1 January, retiring on their 65th birthday.
    public init(name: String, birthYear: Int, planEndAge: Int = 95) {
        let birthDate = CalendarDate(birthYear, 1, 1)
        self.init(name: name, birthDate: birthDate, retirementDate: Spouse.birthday(65, of: birthDate),
                  planEndAge: planEndAge)
    }

    public var birthYear: Int { birthDate.year }

    /// The age this Spouse reaches during `year`.
    public func age(in year: Int) -> Int { year - birthYear }

    /// This Spouse's age on `date`: one less than `age(in:)` before that year's birthday.
    public func age(on date: CalendarDate) -> Int {
        let years = date.year - birthDate.year
        return (date.month, date.day) < (birthDate.month, birthDate.day) ? years - 1 : years
    }

    /// The year this Spouse reaches their Plan End Age.
    public var planEndYear: Int { birthYear + planEndAge }

    static func birthday(_ age: Int, of birthDate: CalendarDate) -> CalendarDate {
        birthDate.adding(months: age * 12)
    }

    /// The Retirement Date as an age. The plan stores only the date, so reading this leaves it as it
    /// is, even when it is not a whole number of months after the birth date; setting a different
    /// age derives a new date.
    public var retirementAge: RetirementAge {
        get {
            var months = (retirementDate.year - birthDate.year) * 12 + retirementDate.month - birthDate.month
            if birthDate.adding(months: months) > retirementDate { months -= 1 }
            return RetirementAge(years: months / 12, months: months % 12)
        }
        set {
            guard newValue != retirementAge else { return }
            retirementDate = birthDate.adding(months: newValue.years * 12 + newValue.months)
        }
    }

    /// The Retirement Date in calendar `month` during the year of life that starts on the birthday
    /// at `years`. A month before the birthday's month falls in the following calendar year.
    public func retirementDate(atAge years: Int, inMonth month: Int) -> CalendarDate {
        let start = birthDate.adding(months: years * 12)
        let year = month >= start.month ? start.year : start.year + 1
        return birthDate.adding(months: (year - birthDate.year) * 12 + month - birthDate.month)
    }

    /// Corrects the birth date, moving the Retirement Date so that the retirement age stays the same.
    public mutating func changeBirthDate(to date: CalendarDate) {
        guard date != birthDate else { return }
        let age = retirementAge
        birthDate = date
        retirementDate = date.adding(months: age.years * 12 + age.months)
    }

    private enum CodingKeys: String, CodingKey {
        case name, birthYear, birthDate, retirementDate, planEndAge
        case cppEstimate, cppStartAge, oasStartAge, oasResidenceYears, workplacePension
        case cppRetirement, oasRetirement
    }

    /// Plan files from before ticket #9 hold only `birthYear`: those Spouses are read as born on
    /// 1 January and retiring on their 65th birthday, with a Plan End Age of 95 if none is given.
    /// Files from before ticket #11 have no benefits: no CPP Estimate, CPP and OAS from 65, full
    /// OAS residence and no Workplace Pension.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        if let date = try c.decodeIfPresent(CalendarDate.self, forKey: .birthDate) {
            birthDate = date
        } else {
            birthDate = CalendarDate(try c.decode(Int.self, forKey: .birthYear), 1, 1)
        }
        retirementDate = try c.decodeIfPresent(CalendarDate.self, forKey: .retirementDate)
            ?? Spouse.birthday(65, of: birthDate)
        planEndAge = try c.decodeIfPresent(Int.self, forKey: .planEndAge) ?? 95
        cppEstimate = try c.decodeIfPresent(Double.self, forKey: .cppEstimate) ?? 0
        cppStartAge = try c.decodeIfPresent(Int.self, forKey: .cppStartAge) ?? 65
        oasStartAge = try c.decodeIfPresent(Int.self, forKey: .oasStartAge) ?? 65
        oasResidenceYears = try c.decodeIfPresent(Int.self, forKey: .oasResidenceYears) ?? 40
        workplacePension = try c.decodeIfPresent(WorkplacePension.self, forKey: .workplacePension)
        cppRetirement = try c.decodeIfPresent(RetirementLink.self, forKey: .cppRetirement)
        oasRetirement = try c.decodeIfPresent(RetirementLink.self, forKey: .oasRetirement)
    }

    /// Writes `birthYear` next to `birthDate` so older versions of MapleNest can still read the file.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(birthYear, forKey: .birthYear)
        try c.encode(birthDate, forKey: .birthDate)
        try c.encode(retirementDate, forKey: .retirementDate)
        try c.encode(planEndAge, forKey: .planEndAge)
        try c.encode(cppEstimate, forKey: .cppEstimate)
        try c.encode(cppStartAge, forKey: .cppStartAge)
        try c.encode(oasStartAge, forKey: .oasStartAge)
        try c.encode(oasResidenceYears, forKey: .oasResidenceYears)
        try c.encodeIfPresent(workplacePension, forKey: .workplacePension)
        try c.encodeIfPresent(cppRetirement, forKey: .cppRetirement)
        try c.encodeIfPresent(oasRetirement, forKey: .oasRetirement)
    }
}

public enum AccountType: String, Sendable, CaseIterable, Codable {
    case rrsp = "RRSP"
    case spousalRRSP = "Spousal RRSP"
    case tfsa = "TFSA"
    case fhsa = "FHSA"
    case rrif = "RRIF"
    case nonRegistered = "Non-registered"
    /// A locked-in retirement account: RRSP-like, takes no new money and cannot be drawn on until it
    /// becomes a LIF.
    case lira = "LIRA"
    /// A life income fund: a converted LIRA, with the RRIF minimum and a yearly maximum.
    case lif = "LIF"
    /// Money in a bank account: no limit, no Cost Base, and never taxed going in, growing or coming out.
    case cash = "Cash"

    /// Whether a new Account of this type follows the plan's default return. Cash isn't invested, so it
    /// starts at 0% of its own.
    var startsAtDefaultReturn: Bool { self != .cash }
}

public struct Account: Sendable, Equatable, Codable {
    public var name: String
    /// The name of the Spouse who owns the Account.
    public var owner: String
    public var type: AccountType
    /// Snapshot balance at the start of the plan.
    public var balance: Double
    /// Yearly nominal growth rate, e.g. 0.05 for 5%. Always the rate the Projection uses.
    public var expectedReturn: Double
    /// Whether `expectedReturn` follows the plan's default return when that changes.
    @Defaulted<False> public var usesDefaultReturn: Bool
    /// The InvestmentTracker account this Account is mapped to, or nil for one not from the tracker.
    public var tracker: TrackerAccountRef?
    /// For a Non-registered Account, the Cost Base of the Snapshot balance: the part not taxable when
    /// withdrawn. Nil means it equals the balance (no gain yet). Ignored for other Account Types.
    public var costBase: Double?
    /// Added or edited by hand: a Snapshot keeps the Account and its balance as typed.
    @Defaulted<False> public var byHand: Bool = false

    public init(name: String, owner: String, type: AccountType, balance: Double, expectedReturn: Double,
                usesDefaultReturn: Bool = false, tracker: TrackerAccountRef? = nil, costBase: Double? = nil) {
        self.name = name
        self.owner = owner
        self.type = type
        self.balance = balance
        self.expectedReturn = expectedReturn
        self.usesDefaultReturn = usesDefaultReturn
        self.tracker = tracker
        self.costBase = costBase
    }
}

/// Which InvestmentTracker account an Account's Snapshot balance is read from.
public struct TrackerAccountRef: Sendable, Equatable, Codable {
    /// The tracker's own account ID. Stable across renames.
    public var id: String
    /// The name InvestmentTracker showed at the last read.
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// A household amount saved every month or year over a range: from `start` (or the beginning of the
/// plan) until `end` (or the Spouse's Retirement Date). Several ranges save different amounts.
public struct RecurringContribution: Sendable, Equatable, Codable {
    public enum Frequency: String, Sendable, CaseIterable, Codable {
        case monthly
        case yearly
    }

    public var name: String
    /// Dollars saved each month or each year, in the Snapshot year.
    public var amount: Double
    public var frequency: Frequency
    /// How much the amount grows each year, e.g. 0.02 for 2%. Zero keeps it flat.
    @Defaulted<Zero> public var yearlyIncrease: Double
    /// The name of the Spouse saving it, whose Retirement Date ends it if it has no `end`.
    public var spouse: String
    /// Saving starts in this date's month, or at the beginning of the plan if nil.
    public var start: CalendarDate?
    /// Saving stops before this date's month, or at the Spouse's Retirement Date if nil.
    public var end: CalendarDate?
    /// Set when the range starts or ends at a retirement: `start` or `end` then follows it.
    public var startRetirement: RetirementLink?
    public var endRetirement: RetirementLink?

    public init(name: String, amount: Double, frequency: Frequency, yearlyIncrease: Double = 0, spouse: String) {
        self.name = name
        self.amount = amount
        self.frequency = frequency
        self.yearlyIncrease = yearlyIncrease
        self.spouse = spouse
    }
}

/// A dated lump sum into or out of the Household, such as an inheritance or a house sale.
public struct OneTimeEvent: Sendable, Equatable, Codable {
    public enum Direction: String, Sendable, CaseIterable, Codable {
        case moneyIn = "in"
        case moneyOut = "out"
    }

    public var name: String
    public var date: CalendarDate
    /// Dollars, always positive; `direction` says which way the money goes.
    public var amount: Double
    public var direction: Direction
    /// The name of the Account the money goes into or comes out of, or nil to let MapleNest place it.
    public var account: String?
    /// Set when the money moves on a Retirement Date: `date` then follows it.
    public var dateRetirement: RetirementLink?

    public init(name: String, date: CalendarDate, amount: Double, direction: Direction, account: String? = nil) {
        self.name = name
        self.date = date
        self.amount = amount
        self.direction = direction
        self.account = account
    }

    /// The amount with its sign: positive in, negative out.
    public var signedAmount: Double { direction == .moneyIn ? amount : -amount }
}

/// What the Withdrawal Strategy maximizes once every Spending Phase is funded.
public enum OptimizationGoal: String, Sendable, CaseIterable, Codable {
    case largestEstate
    case leastLifetimeTax
    case highestSpending

    /// The goal's name in the app.
    public var title: String {
        switch self {
        case .largestEstate: "Leave the most"
        case .leastLifetimeTax: "Pay the least tax"
        case .highestSpending: "Spend the most"
        }
    }
}
