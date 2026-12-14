/// Extra after-tax spending on top of the Spending Phases, one-off or repeating every N years between
/// two of the Reference Spouse's ages, such as travel or replacing the car. In today's dollars.
public struct SpendingGoal: Sendable, Equatable, Codable {
    public var name: String
    /// After-tax dollars each time the goal lands, in today's dollars.
    public var amount: Double
    /// The Reference Spouse's age the first time it lands.
    public var fromAge: Int
    /// The Reference Spouse's latest age it can land at (included). Ignored for a one-off goal.
    public var toAge: Int
    /// How many years apart it repeats (1 is every year), or nil for a one-off at `fromAge`.
    public var everyYears: Int?
    /// Set when the goal starts or ends at a retirement: `fromAge` or `toAge` then follows it.
    public var fromRetirement: RetirementLink?
    public var toRetirement: RetirementLink?

    /// A one-off goal at `fromAge`.
    public init(name: String, amount: Double, fromAge: Int) {
        self.init(name: name, amount: amount, fromAge: fromAge, toAge: fromAge, everyYears: nil)
    }

    public init(name: String, amount: Double, fromAge: Int, toAge: Int, everyYears: Int?) {
        self.name = name
        self.amount = amount
        self.fromAge = fromAge
        self.toAge = toAge
        self.everyYears = everyYears
    }

    /// Whether the goal lands in the year the Reference Spouse reaches `age`.
    public func lands(atAge age: Int) -> Bool {
        guard let every = everyYears else { return age == fromAge }
        return age >= fromAge && age <= toAge && (age - fromAge) % max(1, every) == 0
    }

    /// The Reference Spouse's ages the goal lands at, youngest first.
    public var ages: [Int] {
        guard let every = everyYears else { return [fromAge] }
        guard toAge >= fromAge else { return [] }
        return Array(stride(from: fromAge, through: toAge, by: max(1, every)))
    }
}

extension Plan {
    /// The Spending Goals landing at the Reference Spouse's `age`, in today's dollars, added up.
    public func spendingGoals(atAge age: Int) -> Double {
        spendingGoals.filter { $0.lands(atAge: age) }.reduce(0) { $0 + $1.amount }
    }
}
