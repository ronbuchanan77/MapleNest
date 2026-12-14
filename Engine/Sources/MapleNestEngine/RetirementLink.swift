/// Ties a dated input (a start or an end) to a Spouse's Retirement Date instead of a typed-in date,
/// year or age. It sits next to the value it drives: the plan rewrites that value whenever the
/// Retirement Date changes (`applyRetirementLinks()`), so everything else just reads the value.
///
/// An end tied to a retirement means "until then": the year before the retirement year is the last.
public struct RetirementLink: Sendable, Hashable, Codable {
    /// The name of the Spouse whose Retirement Date it follows.
    public var spouse: String

    public init(spouse: String) { self.spouse = spouse }
}

extension Plan {
    /// The Retirement Date `link` follows, or nil for no link (or no Spouse of that name).
    public func retirementDate(of link: RetirementLink?) -> CalendarDate? {
        link.flatMap { spouse(named: $0.spouse)?.retirementDate }
    }

    /// The age `person` reaches in the year of the retirement `link` follows.
    public func age(of person: Spouse, at link: RetirementLink?) -> Int? {
        retirementDate(of: link).map { person.age(in: $0.year) }
    }

    /// Says when a linked age falls, to sit next to it. Ages are counted as the age reached during
    /// each year, so an age from a retirement can be one more than `person`'s age on the day; the
    /// caption then gives both. With `until`, the age is the year before the retirement's.
    public func linkedAgeCaption(of person: Spouse, at link: RetirementLink?, until: Bool = false) -> String? {
        guard let date = retirementDate(of: link) else { return nil }
        if until { return "in \(date.year - 1), the year before" }
        let onTheDay = person.age(on: date)
        guard onTheDay != person.age(in: date.year) else { return "in \(date.year)" }
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return "in \(date.year) · \(onTheDay) on \(months[date.month - 1]) \(date.day)"
    }

    /// Rewrites every linked value from the Retirement Dates. The plan calls this itself when the
    /// Spouses or a dated input change. Each list is only assigned when something differs, which
    /// stops the `didSet`s from calling back for ever.
    public mutating func applyRetirementLinks() {
        guard !spouses.isEmpty else { return }
        let reference = referenceSpouse

        var people = spouses
        let benefits = Rules.rules2026.benefits
        for i in people.indices {
            let person = people[i]
            if let age = age(of: person, at: person.cppRetirement) {
                people[i].cppStartAge = Benefits.clamp(age, benefits.cppEarliestStartAge, benefits.cppLatestStartAge)
            }
            if let age = age(of: person, at: person.oasRetirement) {
                people[i].oasStartAge = Benefits.clamp(age, benefits.oasEarliestStartAge, benefits.oasLatestStartAge)
            }
            if let age = age(of: person, at: person.workplacePension?.startRetirement) {
                people[i].workplacePension?.startAge = age
            }
        }
        if people != spouses { spouses = people }

        var phases = spendingPhases
        for i in phases.indices {
            if let age = age(of: reference, at: phases[i].fromRetirement) { phases[i].fromAge = age }
            if let age = age(of: reference, at: phases[i].toRetirement) { phases[i].toAge = age - 1 }
        }
        if phases != spendingPhases { spendingPhases = phases }

        var goals = spendingGoals
        for i in goals.indices {
            if let age = age(of: reference, at: goals[i].fromRetirement) { goals[i].fromAge = age }
            if goals[i].everyYears == nil {
                goals[i].toAge = goals[i].fromAge
            } else if let age = age(of: reference, at: goals[i].toRetirement) {
                goals[i].toAge = age - 1
            }
        }
        if goals != spendingGoals { spendingGoals = goals }

        var contributions = recurringContributions
        for i in contributions.indices {
            if let date = retirementDate(of: contributions[i].startRetirement) { contributions[i].start = date }
            if let date = retirementDate(of: contributions[i].endRetirement) { contributions[i].end = date }
        }
        if contributions != recurringContributions { recurringContributions = contributions }

        var events = oneTimeEvents
        for i in events.indices {
            if let date = retirementDate(of: events[i].dateRetirement) { events[i].date = date }
        }
        if events != oneTimeEvents { oneTimeEvents = events }

        if let age = age(of: reference, at: home?.downsizing?.ageRetirement), home?.downsizing?.age != age {
            home?.downsizing?.age = age
        }
    }
}

extension Plan {
    /// Points every input that follows `name`'s retirement at `newName`'s instead.
    mutating func moveRetirementLinks(from name: String, to newName: String) {
        func move(_ link: inout RetirementLink?) {
            if link?.spouse == name { link?.spouse = newName }
        }
        for i in spouses.indices {
            move(&spouses[i].cppRetirement)
            move(&spouses[i].oasRetirement)
            if spouses[i].workplacePension != nil { move(&spouses[i].workplacePension!.startRetirement) }
        }
        for i in spendingPhases.indices {
            move(&spendingPhases[i].fromRetirement)
            move(&spendingPhases[i].toRetirement)
        }
        for i in spendingGoals.indices {
            move(&spendingGoals[i].fromRetirement)
            move(&spendingGoals[i].toRetirement)
        }
        for i in recurringContributions.indices {
            move(&recurringContributions[i].startRetirement)
            move(&recurringContributions[i].endRetirement)
        }
        for i in oneTimeEvents.indices { move(&oneTimeEvents[i].dateRetirement) }
        if home?.downsizing != nil { move(&home!.downsizing!.ageRetirement) }
        applyRetirementLinks()
    }
}
