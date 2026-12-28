import Foundation
import Testing
@testable import MapleNestEngine

// Bad Markets: one run of the Projection through each bad stretch of returns, starting when spending does.

/// Alex, born 1960, retires in 2028 with one TFSA (so no tax or minimums) and no benefits; 2% inflation.
private func plan(balance: Double = 1_000_000, target: Double = 30_000, type: AccountType = .tfsa) -> Plan {
    let alex = Spouse(name: "Alex", birthDate: CalendarDate(1960, 1, 1), retirementDate: CalendarDate(2028, 1, 1),
                      planEndAge: 95, oasResidenceYears: 0)
    return Plan(startYear: 2026, spouses: [alex],
                accounts: [Account(name: "Savings", owner: "Alex", type: type, balance: balance, expectedReturn: 0.05)],
                inflationRate: 0.02,
                spendingPhases: [SpendingPhase(name: "Go-go", fromAge: 68, toAge: 95, yearlyTarget: target)])
}

private func result(_ market: BadMarket, _ plan: Plan) -> BadMarketResult {
    badMarkets(plan, rules: .rules2026).first { $0.market == market }!
}

@Test func marketHistoryHasEveryYearInOrder() {
    #expect(MarketYear.history.map(\.year) == Array(1929...2025))
    // Known years: the 1931 and 2008 crashes, and 1974's inflation.
    #expect(MarketYear.history.first { $0.year == 1931 }?.stocks == -0.4384)
    #expect(MarketYear.history.first { $0.year == 2008 }?.stocks == -0.3655)
    #expect(abs(MarketYear.history.first { $0.year == 1974 }!.inflation - 0.123) < 0.001)
}

@Test func aReplayedYearKeepsItsReturnAfterInflation() throws {
    let market = try #require(MarketYear.history.first { $0.year == 1973 })
    let nominal = try #require(BadMarket.from1973.portfolioReturn(year: 0, stockShare: 0.6, inflationRate: 0.02))

    let blended = 0.6 * market.stocks + 0.4 * market.bonds
    #expect(abs((1 + nominal) / 1.02 - (1 + blended) / (1 + market.inflation)) < 1e-12)
}

@Test func replaysEndWhenHistoryDoes() {
    #expect(BadMarket.from2008.portfolioReturn(year: 17, stockShare: 0.6, inflationRate: 0.02) != nil)
    #expect(BadMarket.from2008.portfolioReturn(year: 18, stockShare: 0.6, inflationRate: 0.02) == nil)
}

@Test func theCrashComesInTheFirstSpendingYear() {
    var p = plan()
    p.stockShare = 0.5
    let years = result(.earlyCrash, p).years

    // 2027 still earns the Expected Return; 2028 loses 20% (half in stocks, down 40%), then funds the spending.
    #expect(abs(years[1].netWorth - 1_050_000) < 0.01)
    let after2028 = 1_050_000 * 0.8 - 30_000 * pow(1.02, 2)
    #expect(abs(years[2].netWorth - after2028) < 0.01)
    // Normal returns from then on.
    #expect(abs(years[3].netWorth - (after2028 * 1.05 - 30_000 * pow(1.02, 3))) < 0.01)
}

@Test func theLostDecadeHasNoGrowthForTenYears() {
    let years = result(.lostDecade, plan()).years
    let spent = (2028...2037).reduce(0.0) { $0 + 30_000 * pow(1.02, Double($1 - 2026)) }

    #expect(years[11].year == 2037)
    #expect(abs(years[11].netWorth - (1_050_000 - spent)) < 0.01)
    #expect(abs(years[12].netWorth - (years[11].netWorth * 1.05 - 30_000 * pow(1.02, 12))) < 0.01)
}

@Test func someoneAlreadyRetiredMeetsTheMarketNextYear() {
    var p = plan()
    p.spouses[0].retirementDate = CalendarDate(2020, 1, 1)
    p.spendingPhases[0].fromAge = 67
    let years = result(.earlyCrash, p).years

    #expect(years[0].netWorth == 1_000_000)
    #expect(abs(years[1].netWorth - (1_000_000 * (1 - 0.6 * 0.4) - 30_000 * 1.02)) < 0.01)
}

@Test func aPlanThatRunsShortSaysWhen() {
    let short = result(.from1966, plan(balance: 500_000, target: 40_000))
    #expect(!short.isFunded)
    #expect(short.firstShortAge == short.firstShortYear.map { $0 - 1960 })

    let funded = result(.from1966, plan(balance: 5_000_000))
    #expect(funded.isFunded)
    #expect(funded.firstShortAge == nil)
}

@Test func cashIsUntouchedByABadMarket() {
    let results = badMarkets(plan(type: .cash), rules: .rules2026)
    #expect(results.map(\.market) == BadMarket.allCases)
    #expect(results.allSatisfy { $0.years == results[0].years })
}

@Test func badMarketNetWorthCanBeReadInTodaysDollars() {
    let future = result(.from2000, plan())
    let today = future.valued(in: .today)
    #expect(abs(today.years[10].netWorth - future.years[10].netWorth / pow(1.02, 10)) < 0.01)
    #expect(future.valued(in: .future) == future)
}

@Test func replaysStartInTheirOwnYear() throws {
    let years: [BadMarket: Int] = [.from1929: 1929, .from1966: 1966, .from1973: 1973, .from2000: 2000, .from2008: 2008]
    for (market, firstYear) in years {
        let first = try #require(MarketYear.history.first { $0.year == firstYear })
        let real = (1 + 0.6 * first.stocks + 0.4 * first.bonds) / (1 + first.inflation)
        let replay = result(market, plan()).years
        // 2028, the First Spending Year, earns the first year replayed.
        #expect(abs(replay[2].netWorth - (1_050_000 * real * 1.02 - 30_000 * pow(1.02, 2))) < 0.01, "\(market)")
    }
}

@Test func badMarketsUseTheProjectionsStrategyAndSpending() {
    var p = plan(target: 40_000, type: .nonRegistered)
    p.accounts.append(Account(name: "RRSP", owner: "Alex", type: .rrsp, balance: 500_000, expectedReturn: 0.05))
    let usual = badMarkets(p, rules: .rules2026)
    let registeredFirst = badMarkets(p, rules: .rules2026, strategy: .registeredFirst)
    #expect(usual[0].years.last != registeredFirst[0].years.last)

    let raised = badMarkets(plan(), rules: .rules2026, spendingScale: 1.5).first { $0.market == .lostDecade }!
    #expect(abs(raised.years[2].netWorth - (1_050_000 - 45_000 * pow(1.02, 2))) < 0.01)
}

@Test func theShortYearIsTheFirstOne() {
    // No growth from 2028: 210,000 pays 100,000 in 2028 and 2029, and falls short in 2030, when Alex is 70.
    var p = plan(balance: 200_000, target: 100_000)
    p.inflationRate = 0
    let lost = result(.lostDecade, p)
    #expect(lost.firstShortYear == 2030)
    #expect(lost.firstShortAge == 70)
}

@Test func aPlanThatRunsOutCanStillHaveItsHome() {
    var p = plan(balance: 200_000, target: 100_000)
    #expect(!result(.lostDecade, p).endsWithOnlyHome)
    p.home = Home(value: 800_000, growthRate: 0.02)
    let lost = result(.lostDecade, p)
    #expect(lost.endsWithOnlyHome)
    #expect(abs(lost.valued(in: .today).years.last!.netWorth - 800_000) < 1)

    p.accounts[0].balance = 5_000_000
    #expect(!result(.lostDecade, p).endsWithOnlyHome)
}

@Test func theWorstMarketRunsOutFirstOrEndsWithTheLeast() throws {
    let short = badMarkets(plan(balance: 500_000, target: 40_000), rules: .rules2026)
    #expect(short.worst?.firstShortYear == short.compactMap(\.firstShortYear).min())

    let funded = badMarkets(plan(balance: 5_000_000), rules: .rules2026)
    #expect(funded.allSatisfy { $0.isFunded })
    #expect(funded.worst?.years.last?.netWorth == funded.compactMap { $0.years.last?.netWorth }.min())
}

@Test func volatilityFollowsTheStockShareUntilItIsSetByHand() {
    #expect(Plan.volatility(ofStockShare: DefaultStockShare.defaultValue) == DefaultVolatility.defaultValue)
    #expect(Plan.volatility(ofStockShare: 1) == 0.16)
    #expect(Plan.volatility(ofStockShare: 0) == 0.07)

    var p = plan()
    p.stockShare = 1
    #expect(p.volatility == 0.16)
    p.volatility = 0.12
    p.stockShare = 0.5
    #expect(p.volatility == 0.12)
    #expect(!p.volatilityMatchesStocks)
    p.matchVolatilityToStocks()
    #expect(p.volatilityMatchesStocks)
}
