import Testing
@testable import MapleNestEngine

struct ChartHoverTests {
    let bars = [
        ChartBar(age: 60, bottom: -100, top: 500),
        ChartBar(age: 61, bottom: 0, top: 200),
    ]

    @Test func pointerOnABarFindsIt() {
        #expect(ChartBar.under(age: 60.2, amount: 400, in: bars, halfWidth: 0.36)?.age == 60)
        #expect(ChartBar.under(age: 59.7, amount: -50, in: bars, halfWidth: 0.36)?.age == 60)
    }

    @Test func emptySpaceAboveOrBelowABarFindsNothing() {
        #expect(ChartBar.under(age: 61, amount: 400, in: bars, halfWidth: 0.36) == nil)
        #expect(ChartBar.under(age: 61, amount: -50, in: bars, halfWidth: 0.36) == nil)
    }

    @Test func gapBetweenBarsFindsNothing() {
        #expect(ChartBar.under(age: 60.5, amount: 100, in: bars, halfWidth: 0.36) == nil)
    }

    let segments = [
        ChartSegment(age: 60, series: "TFSA", bottom: 0, top: 300),
        ChartSegment(age: 60, series: "RRSP", bottom: 300, top: 500),
        ChartSegment(age: 60, series: "Mortgage", bottom: -100, top: 0),
        ChartSegment(age: 61, series: "TFSA", bottom: 0, top: 200),
    ]

    @Test func pointerFindsTheSegmentAtThatHeight() {
        #expect(ChartSegment.under(age: 60, amount: 400, in: segments)?.series == "RRSP")
        #expect(ChartSegment.under(age: 60, amount: 100, in: segments)?.series == "TFSA")
        #expect(ChartSegment.under(age: 60, amount: -50, in: segments)?.series == "Mortgage")
        #expect(ChartSegment.under(age: 61, amount: 100, in: segments)?.age == 61)
    }

    @Test func noSegmentOutsideTheStack() {
        #expect(ChartSegment.under(age: 61, amount: 400, in: segments) == nil)
        #expect(ChartSegment.under(age: 62, amount: 100, in: segments) == nil)
    }

    @Test func boundaryBelongsToOneSegment() {
        #expect(ChartSegment.under(age: 60, amount: 300, in: segments)?.series == "TFSA")
    }

    @Test func segmentBelowZeroIsMarkedBelow() {
        #expect(segments[2].isBelow)
        #expect(!segments[0].isBelow)
    }
}
