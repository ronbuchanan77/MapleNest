import Foundation

/// The Household's residence: its value, growth and any planned downsizing. Counts in net worth and
/// estate, never as spendable until a downsizing releases some of it.
public struct Home: Sendable, Equatable, Codable {
    /// What the Home is worth in the Snapshot year.
    public var value: Double
    /// How much the Home's value grows each year, e.g. 0.03 for 3%.
    public var growthRate: Double
    /// A planned move to a cheaper home, or nil for none.
    public var downsizing: Downsizing?

    public init(value: Double, growthRate: Double, downsizing: Downsizing? = nil) {
        self.value = value
        self.growthRate = growthRate
        self.downsizing = downsizing
    }
}

/// Selling the Home for a cheaper one, releasing equity into the Household.
public struct Downsizing: Sendable, Equatable, Codable {
    /// The Reference Spouse's age in the year of the move. The money arrives on their birthday that year.
    public var age: Int
    /// Dollars released in the year of the move, like a One-time Event's amount. The Home's value drops
    /// by the same amount (never below zero).
    public var amountReleased: Double
    /// Set when the move is the year of a retirement: `age` then follows it.
    public var ageRetirement: RetirementLink?

    public init(age: Int, amountReleased: Double) {
        self.age = age
        self.amountReleased = amountReleased
    }
}

extension Plan {
    /// The Downsizing in `year`, if there is one, as the incoming One-time Event it becomes: dated the
    /// Reference Spouse's birthday, releasing at most `homeValue`.
    func downsizingEvent(in year: Int, homeValue: Double) -> OneTimeEvent? {
        guard let downsizing = home?.downsizing, !spouses.isEmpty,
              year == referenceSpouse.birthYear + downsizing.age else { return nil }
        let released = min(max(0, downsizing.amountReleased), max(0, homeValue))
        guard released > 0 else { return nil }
        return OneTimeEvent(name: "Downsizing", date: Spouse.birthday(downsizing.age, of: referenceSpouse.birthDate),
                            amount: released, direction: .moneyIn)
    }
}

/// The debt against the Home. Its payments are money out until it is paid off.
public struct Mortgage: Sendable, Equatable, Codable {
    /// What is owed in the Snapshot year.
    public var balance: Double
    /// The yearly interest rate, compounded twice a year as Canadian fixed-rate mortgages are.
    public var rate: Double
    /// The payment each month.
    public var monthlyPayment: Double

    public init(balance: Double, rate: Double, monthlyPayment: Double) {
        self.balance = balance
        self.rate = rate
        self.monthlyPayment = monthlyPayment
    }

    /// The interest rate for one month: twice-yearly compounding spread over six months.
    var monthlyRate: Double { pow(1 + rate / 2, 1.0 / 6) - 1 }

    /// Twelve months of payments on `balance`: each month's payment (the last one only what is left)
    /// and the balance at the end of the year.
    func year(from balance: Double) -> (payments: [Double], balance: Double) {
        var owed = balance
        var payments: [Double] = []
        for _ in 1...12 {
            guard owed > 0 else {
                payments.append(0)
                continue
            }
            owed *= 1 + monthlyRate
            let paid = min(max(0, monthlyPayment), owed)
            owed -= paid
            payments.append(paid)
        }
        return (payments, owed)
    }

    /// The calendar year the Mortgage is paid off, counting from the Snapshot year, or nil if the
    /// payment never covers the interest (or it runs past a century).
    public func payoffYear(from startYear: Int) -> Int? {
        var owed = balance
        guard owed > 0 else { return startYear }
        for year in (startYear + 1)...(startYear + 100) {
            owed = self.year(from: owed).balance
            if owed <= 0.005 { return year }
        }
        return nil
    }
}
