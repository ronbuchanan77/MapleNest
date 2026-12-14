import MapleNestEngine
import XCTest

final class RetirementAgeTests: XCTestCase {
    private func spouse(born birthDate: CalendarDate, retiring retirementDate: CalendarDate) -> Spouse {
        Spouse(name: "Alex", birthDate: birthDate, retirementDate: retirementDate)
    }

    func testAgeAndMonthsDeriveTheRetirementDate() {
        var alex = spouse(born: CalendarDate(1970, 5, 10), retiring: CalendarDate(2039, 5, 10))
        alex.retirementAge = RetirementAge(years: 58, months: 2)
        XCTAssertEqual(alex.retirementDate, CalendarDate(2028, 7, 10))
        alex.retirementAge = RetirementAge(years: 58, months: 8)
        XCTAssertEqual(alex.retirementDate, CalendarDate(2029, 1, 10))
    }

    func testAStoredDateShowsTheCompletedYearsAndMonths() {
        let born = CalendarDate(1970, 5, 10)
        XCTAssertEqual(spouse(born: born, retiring: CalendarDate(2028, 7, 1)).retirementAge,
                       RetirementAge(years: 58, months: 1))
        XCTAssertEqual(spouse(born: born, retiring: CalendarDate(2028, 5, 9)).retirementAge,
                       RetirementAge(years: 57, months: 11))
        XCTAssertEqual(spouse(born: born, retiring: CalendarDate(2028, 5, 10)).retirementAge,
                       RetirementAge(years: 58, months: 0))
    }

    /// Reading the age, or writing the same age back, leaves a saved date alone.
    func testAnUnchangedAgeKeepsAStoredDate() {
        var alex = spouse(born: CalendarDate(1970, 5, 10), retiring: CalendarDate(2032, 7, 1))
        alex.retirementAge = alex.retirementAge
        alex.changeBirthDate(to: alex.birthDate)
        XCTAssertEqual(alex.retirementDate, CalendarDate(2032, 7, 1))
    }

    func testEndOfMonthBirthDatesFallOnTheLastDayOfShorterMonths() {
        var alex = spouse(born: CalendarDate(1975, 1, 31), retiring: CalendarDate(2040, 1, 31))
        for (months, date) in [(1, CalendarDate(2035, 2, 28)), (2, CalendarDate(2035, 3, 31)),
                               (3, CalendarDate(2035, 4, 30))] {
            alex.retirementAge = RetirementAge(years: 60, months: months)
            XCTAssertEqual(alex.retirementDate, date)
            XCTAssertEqual(alex.retirementAge, RetirementAge(years: 60, months: months))
        }
    }

    func testLeapDayBirthDates() {
        var alex = spouse(born: CalendarDate(1976, 2, 29), retiring: CalendarDate(2041, 2, 28))
        XCTAssertEqual(alex.retirementAge, RetirementAge(years: 65, months: 0))
        alex.retirementAge = RetirementAge(years: 64, months: 0)
        XCTAssertEqual(alex.retirementDate, CalendarDate(2040, 2, 29))
        alex.retirementAge = RetirementAge(years: 64, months: 12)
        XCTAssertEqual(alex.retirementDate, CalendarDate(2041, 2, 28))
    }

    func testEveryAgeAndMonthRoundTrips() {
        let births = [CalendarDate(1970, 1, 1), CalendarDate(1975, 8, 31), CalendarDate(1976, 2, 29),
                      CalendarDate(1977, 12, 30)]
        for born in births {
            var alex = spouse(born: born, retiring: born)
            for years in 50...70 {
                for months in 0...11 {
                    alex.retirementAge = RetirementAge(years: years, months: months)
                    XCTAssertEqual(alex.retirementAge, RetirementAge(years: years, months: months), "born \(born)")
                }
            }
        }
    }

    func testCalendarMonthInTheYearOfLifeThatStartsAtTheAgeBirthday() {
        let alex = spouse(born: CalendarDate(1970, 5, 10), retiring: CalendarDate(2028, 7, 1))
        XCTAssertEqual(alex.retirementDate(atAge: 58, inMonth: 7), CalendarDate(2028, 7, 10))
        XCTAssertEqual(alex.retirementDate(atAge: 58, inMonth: 5), CalendarDate(2028, 5, 10))
        XCTAssertEqual(alex.retirementDate(atAge: 58, inMonth: 4), CalendarDate(2029, 4, 10))
        XCTAssertEqual(alex.retirementDate(atAge: 58, inMonth: 1), CalendarDate(2029, 1, 10))
    }

    func testCalendarMonthKeepsTheBirthDayOrTheLastDayOfShorterMonths() {
        let alex = spouse(born: CalendarDate(1975, 1, 31), retiring: CalendarDate(2040, 1, 31))
        XCTAssertEqual(alex.retirementDate(atAge: 60, inMonth: 2), CalendarDate(2035, 2, 28))
        XCTAssertEqual(alex.retirementDate(atAge: 60, inMonth: 3), CalendarDate(2035, 3, 31))
    }

    func testCalendarMonthRoundTripsThroughTheRetirementAge() {
        let births = [CalendarDate(1970, 1, 1), CalendarDate(1975, 8, 31), CalendarDate(1976, 2, 29)]
        for born in births {
            let alex = spouse(born: born, retiring: born)
            for years in 50...70 {
                for month in 1...12 {
                    let date = alex.retirementDate(atAge: years, inMonth: month)
                    XCTAssertEqual(date.month, month, "born \(born), age \(years)")
                    XCTAssertEqual(spouse(born: born, retiring: date).retirementAge.years, years,
                                   "born \(born), age \(years), month \(month)")
                }
            }
        }
    }

    func testChangingTheBirthDateKeepsTheRetirementAge() {
        var alex = spouse(born: CalendarDate(1970, 1, 1), retiring: CalendarDate(2032, 7, 1))
        alex.changeBirthDate(to: CalendarDate(1970, 5, 10))
        XCTAssertEqual(alex.birthDate, CalendarDate(1970, 5, 10))
        XCTAssertEqual(alex.retirementDate, CalendarDate(2032, 11, 10))
        XCTAssertEqual(alex.retirementAge, RetirementAge(years: 62, months: 6))
    }
}
