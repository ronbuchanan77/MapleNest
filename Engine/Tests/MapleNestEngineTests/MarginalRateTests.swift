import Testing
import MapleNestEngine

/// The combined federal and Ontario marginal rates Alex can pick from for each Spouse's Contribution Room.
@Test func theMarginalRatesRunFromTheLowestBracketToTheTopRate() {
    let rates = marginalRates(in: 2026, rules: .rules2026, inflationRate: 0.02)

    // Every federal and Ontario bracket threshold starts a range, so ranges are in income order.
    #expect(rates.first?.from == 0)
    #expect(rates.map(\.from) == rates.map(\.from).sorted())
    #expect(rates.contains { $0.from == 58_523 })  // federal 20.5% bracket
    #expect(rates.contains { $0.from == 53_891 })  // Ontario 9.15% bracket
    // Top rate: 33% federal + 13.16% Ontario × 1.56 with both surtaxes = 53.53%.
    #expect(abs((rates.last?.rate ?? 0) - 0.5353) < 0.00005)
    #expect(rates.last?.to == nil)
}
