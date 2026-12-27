import Charts
import MapleNestEngine
import SwiftUI

/// Pieces shared by the yearly charts: phase shading, the selected-year highlight, and hover and
/// click tracking. Every yearly chart is keyed to the Reference Spouse's age, with one bar per year.

/// Converts between Projection years and the Reference Spouse's ages on a chart's x axis.
struct YearAxis {
    /// Projection year minus the Reference Spouse's age.
    let offset: Int
    let ages: ClosedRange<Int>

    init(_ years: [ProjectionYear]) {
        let first = years.first
        offset = (first?.year ?? 0) - (first?.ages.first ?? 0)
        let firstAge = first?.ages.first ?? 0
        ages = firstAge...max(firstAge, years.last?.ages.first ?? firstAge)
    }

    func age(_ year: Int) -> Int { year - offset }
    func year(_ age: Int) -> Int { age + offset }

    var domain: ClosedRange<Double> { (Double(ages.lowerBound) - 0.5)...(Double(ages.upperBound) + 0.5) }
}

/// The shaded phases behind a yearly chart (saving, bridge, benefits, RRIF years), labelled at the
/// top. Phases outside the chart's ages are clipped.
struct PhaseShading: ChartContent {
    let phases: [ChartPhase]
    let axis: YearAxis

    var body: some ChartContent {
        ForEach(phases.indices, id: \.self) { i in
            let phase = phases[i]
            let start = max(axis.age(phase.years.lowerBound), axis.ages.lowerBound)
            let end = min(axis.age(phase.years.upperBound), axis.ages.upperBound)
            if start <= end {
                RectangleMark(xStart: .value("Age", Double(start) - 0.5), xEnd: .value("Age", Double(end) + 0.5))
                    .foregroundStyle(i % 2 == 0 ? Theme.background.opacity(0.7) : Theme.card.opacity(0))
            }
        }
    }
}

/// A phase's name in the lane above the plot: the full name if it fits its band, else the first word,
/// else nothing. The full name stays available to help and VoiceOver.
struct PhaseLabel: View {
    let full: String
    let width: CGFloat

    private var shown: String? {
        let short = full.split(separator: " ").first.map(String.init) ?? full
        for candidate in [full, short] where Self.estimatedWidth(candidate) <= width - 6 { return candidate }
        return nil
    }

    private static func estimatedWidth(_ text: String) -> CGFloat { CGFloat(text.count) * 6.4 }

    var body: some View {
        Text(shown ?? "")
            .font(.system(size: 11))
            .foregroundStyle(Theme.ink3)
            .lineLimit(1)
            .fixedSize()
            .frame(width: width)
            .help(full)
            .accessibilityLabel(full)
    }
}

/// The phase names, drawn in the empty headroom at the top of the plot (see ChartHeadroom), centred
/// over their bands. Use in a hit-transparent `chartOverlay`: the headroom keeps bars and lines clear of it.
struct PhaseLabels: View {
    let phases: [ChartPhase]
    let axis: YearAxis
    let proxy: ChartProxy

    var body: some View {
        GeometryReader { geometry in
            if let plot = proxy.plotFrame {
                let frame = geometry[plot]
                ForEach(phases.indices, id: \.self) { i in
                    let phase = phases[i]
                    let start = max(axis.age(phase.years.lowerBound), axis.ages.lowerBound)
                    let end = min(axis.age(phase.years.upperBound), axis.ages.upperBound)
                    if start <= end, let x0 = proxy.position(forX: Double(start) - 0.5),
                       let x1 = proxy.position(forX: Double(end) + 0.5) {
                        PhaseLabel(full: phase.label, width: x1 - x0)
                            .position(x: frame.minX + (x0 + x1) / 2, y: frame.minY + 9)
                    }
                }
            }
        }
    }
}

enum ChartHeadroom {
    /// A y domain that keeps the top 12% of the plot empty for the phase names, and a little room
    /// under the lowest negative bar so it clears the age labels.
    static func domain(low: Double, high: Double) -> ClosedRange<Double> {
        let lo = min(0, low), hi = max(0, high)
        let span = max(hi - lo, 1)
        return (lo < 0 ? lo - span * 0.05 : 0)...(hi + span * 0.12)
    }
}

/// The light band behind the year open in the Year Detail panel.
struct SelectedYearBand: ChartContent {
    let age: Int?

    var body: some ChartContent {
        if let age {
            RectangleMark(xStart: .value("Age", Double(age) - 0.5), xEnd: .value("Age", Double(age) + 0.5))
                .foregroundStyle(Theme.ink.opacity(0.07))
        }
    }
}

/// Tracks the hovered age and reports a click on a year, for a chart's `chartOverlay`.
struct YearTracker: View {
    /// Half a bar's width in years, shared by the bars and hover tracking.
    static let barHalfWidth = 0.36

    let proxy: ChartProxy
    let axis: YearAxis
    @Binding var hoveredAge: Int?
    /// Called with the Projection year clicked.
    let onSelect: ((Int) -> Void)?
    /// The bars drawn, so hovering only counts over one of them. Nil counts anywhere in a year's column.
    var bars: [ChartBar]?
    /// The segments drawn and where to report the one under the pointer, for stacked charts.
    var segments: [ChartSegment] = []
    var hoveredSegment: Binding<ChartSegment?>?

    var body: some View {
        GeometryReader { geometry in
            Rectangle().fill(.clear).contentShape(Rectangle())
                .onContinuousHover { phase in
                    guard case .active(let location) = phase else {
                        hoveredAge = nil
                        hoveredSegment?.wrappedValue = nil
                        return
                    }
                    hoveredAge = hovered(at: location, in: geometry)
                    hoveredSegment?.wrappedValue = segment(at: location, in: geometry)
                }
                // A pointing hand over a bar says it can be clicked.
                .pointerStyle(onSelect != nil && hoveredAge != nil ? .link : nil)
                .onTapGesture { location in
                    if let age = age(at: location, in: geometry) { onSelect?(axis.year(age)) }
                }
        }
    }

    private func hovered(at location: CGPoint, in geometry: GeometryProxy) -> Int? {
        guard let bars else { return age(at: location, in: geometry) }
        guard let plot = proxy.plotFrame else { return nil }
        let origin = geometry[plot].origin
        guard let age = proxy.value(atX: location.x - origin.x, as: Double.self),
              let amount = proxy.value(atY: location.y - origin.y, as: Double.self) else { return nil }
        return ChartBar.under(age: age, amount: amount, in: bars, halfWidth: Self.barHalfWidth)?.age
    }

    private func segment(at location: CGPoint, in geometry: GeometryProxy) -> ChartSegment? {
        guard let hoveredAge = hovered(at: location, in: geometry), let plot = proxy.plotFrame,
              let amount = proxy.value(atY: location.y - geometry[plot].origin.y, as: Double.self) else { return nil }
        return ChartSegment.under(age: hoveredAge, amount: amount, in: segments)
    }

    private func age(at location: CGPoint, in geometry: GeometryProxy) -> Int? {
        guard let plot = proxy.plotFrame else { return nil }
        let x = location.x - geometry[plot].origin.x
        guard let age = proxy.value(atX: x, as: Double.self), axis.domain.contains(age) else { return nil }
        return Int(age.rounded())
    }
}

/// The tooltip beside a hovered bar. Put it last in the chart so it draws over the bars and lines. It
/// opens toward the middle of the chart, leaving the hovered bar in view.
struct BarTooltipMark<Content: View>: ChartContent {
    let bar: ChartBar
    let axis: YearAxis
    @ViewBuilder let content: () -> Content

    var body: some ChartContent {
        let leftHalf = bar.age * 2 < axis.ages.lowerBound + axis.ages.upperBound
        PointMark(x: .value("Age", Double(bar.age) + (leftHalf ? 0.5 : -0.5)),
                  y: .value("Amount", (bar.bottom + bar.top) / 2))
            .opacity(0)
            .annotation(position: leftHalf ? .trailing : .leading, alignment: .center, spacing: 4,
                        overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart)), content: content)
    }
}

/// A series row in a stacked chart's tooltip, bold and larger when its segment is hovered. The row always
/// takes the room of its highlighted form: the chart keeps the tooltip's first size, so a row that grew
/// on hover would wrap and push the last rows out of the card.
struct TooltipSeriesRow: View {
    let name: String
    let color: Color
    let amount: Double
    var nameColor = Theme.ink
    let highlighted: Bool

    var body: some View {
        HStack(spacing: 14) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 8, height: 8)
                text(name, weight: .regular, alignment: .leading)
                    .foregroundStyle(highlighted ? Theme.ink : nameColor)
            }
            Spacer(minLength: 0)
            text(Money.full(amount), weight: .semibold, alignment: .trailing)
        }
    }

    private func text(_ string: String, weight: Font.Weight, alignment: Alignment) -> some View {
        Text(string)
            .font(.system(size: 14, weight: .bold))
            .hidden()
            .overlay(alignment: alignment) {
                Text(string)
                    .font(.system(size: highlighted ? 14 : 12, weight: highlighted ? .bold : weight))
                    .fixedSize()
            }
            .lineLimit(1)
            .fixedSize()
    }
}

extension View {
    /// The light card every chart tooltip sits on.
    func tooltipCard() -> some View {
        font(.system(size: 12))
            .monospacedDigit()
            .foregroundStyle(Theme.ink)
            .padding(EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10))
            .frame(minWidth: 170)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line2))
            .shadow(color: Theme.ink.opacity(0.12), radius: 8, y: 3)
            .fixedSize()
    }
}

enum YearChartAxes {
    /// The x axis every yearly chart uses: the Reference Spouse's age every five years.
    static var ages: some AxisContent {
        AxisMarks(values: .stride(by: 5)) { value in
            AxisValueLabel(collisionResolution: .disabled) {
                if let age = value.as(Double.self) { Text(String(Int(age))) }
            }
            .font(.system(size: 11))
            .foregroundStyle(Theme.ink3)
        }
    }

    /// The y axis every yearly chart uses: compact dollars with a darker zero line.
    static var money: some AxisContent {
        AxisMarks(position: .leading, values: .automatic(desiredCount: 6)) { value in
            let amount = value.as(Double.self) ?? 0
            AxisGridLine(stroke: StrokeStyle(lineWidth: 1))
                .foregroundStyle(amount == 0 ? Theme.line2 : Theme.gridLine)
            AxisValueLabel { Text(Money.short(amount)) }
                .font(.system(size: 11))
                .foregroundStyle(Theme.ink3)
        }
    }
}

/// One coloured layer of a stacked yearly chart.
struct ChartSeries: Hashable {
    let name: String
    let color: Color
}

/// One year's bar: amounts stacked up from zero and down from zero, and an optional line value.
struct YearStack {
    let year: ProjectionYear
    var up: [(series: ChartSeries, amount: Double)] = []
    var down: [(series: ChartSeries, amount: Double)] = []
    var line: Double?
}

/// A stacked bar per year with amounts above and below zero, an optional line, shaded phases, hover
/// values and click to open the Year Detail panel.
struct StackedYearChart: View {
    let stacks: [YearStack]
    /// Every series in legend order; only those with amounts are shown.
    let series: [ChartSeries]
    let phases: [ChartPhase]
    let spouseNames: [String]
    /// The line's name in the legend and tooltip, if the chart has a line.
    var lineLabel: String?
    let selectedYear: Int?
    let onSelect: (Int) -> Void
    let accessibilityLabel: String
    @State private var hoveredAge: Int?
    @State private var hoveredSegment: ChartSegment?

    private struct Segment: Identifiable {
        let age: Int
        let series: ChartSeries
        let start: Double
        let end: Double
        var id: String { "\(age)-\(series.name)-\(start)" }
    }

    private var axis: YearAxis { YearAxis(stacks.map(\.year)) }

    private var segments: [Segment] {
        stacks.flatMap { stack -> [Segment] in
            let age = stack.year.ages.first ?? 0
            var result: [Segment] = []
            var top = 0.0
            for part in stack.up where part.amount > 0 {
                result.append(Segment(age: age, series: part.series, start: top, end: top + part.amount))
                top += part.amount
            }
            var bottom = 0.0
            for part in stack.down where part.amount > 0 {
                result.append(Segment(age: age, series: part.series, start: bottom - part.amount, end: bottom))
                bottom -= part.amount
            }
            return result
        }
    }

    private var presentSeries: [ChartSeries] {
        let present = Set(segments.map(\.series.name))
        return series.filter { present.contains($0.name) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                Legend(items: presentSeries.map { ($0.name, $0.color) })
                if let lineLabel {
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 1).fill(Theme.ink).frame(width: 14, height: 2)
                        Text(lineLabel)
                    }
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.ink2)
                }
            }
            chart
            Text("Click a bar to see that year")
                .font(.system(size: 12))
                .foregroundStyle(Theme.ink3)
                .frame(maxWidth: .infinity)
        }
    }

    private var chart: some View {
        let axis = self.axis
        return Chart {
            PhaseShading(phases: phases, axis: axis)
            SelectedYearBand(age: selectedYear.map(axis.age))
            hoverBand
            ForEach(segments) { segment in
                RectangleMark(
                    xStart: .value("Age", Double(segment.age) - YearTracker.barHalfWidth),
                    xEnd: .value("Age", Double(segment.age) + YearTracker.barHalfWidth),
                    yStart: .value("Amount", segment.start),
                    yEnd: .value("Amount", segment.end)
                )
                .foregroundStyle(segment.series.color)
            }
            if lineLabel != nil {
                ForEach(stacks.indices, id: \.self) { i in
                    if let value = stacks[i].line {
                        LineMark(x: .value("Age", Double(stacks[i].year.ages.first ?? 0)), y: .value("Amount", value))
                            .foregroundStyle(Theme.ink)
                            .lineStyle(StrokeStyle(lineWidth: 2, lineJoin: .round))
                    }
                }
            }
            hoverTooltip
        }
        .chartXScale(domain: axis.domain)
        .chartXAxis { YearChartAxes.ages }
        .chartYAxis { YearChartAxes.money }
        .chartYScale(domain: ChartHeadroom.domain(
            low: segments.map(\.start).min() ?? 0,
            high: max(segments.map(\.end).max() ?? 0, stacks.compactMap(\.line).max() ?? 0)))
        .chartOverlay { proxy in PhaseLabels(phases: phases, axis: axis, proxy: proxy).allowsHitTesting(false) }
        .chartOverlay { proxy in
            YearTracker(proxy: proxy, axis: axis, hoveredAge: $hoveredAge, onSelect: onSelect, bars: bars,
                        segments: segments.map {
                            ChartSegment(age: $0.age, series: $0.series.name, bottom: $0.start, top: $0.end)
                        },
                        hoveredSegment: $hoveredSegment)
        }
        .accessibilityLabel(accessibilityLabel)
    }

    private var bars: [ChartBar] {
        Dictionary(grouping: segments, by: \.age).map { age, parts in
            ChartBar(age: age, bottom: min(0, parts.map(\.start).min() ?? 0), top: max(0, parts.map(\.end).max() ?? 0))
        }
    }

    @ChartContentBuilder private var hoverBand: some ChartContent {
        if let hoveredAge {
            RectangleMark(xStart: .value("Age", Double(hoveredAge) - 0.5), xEnd: .value("Age", Double(hoveredAge) + 0.5))
                .foregroundStyle(Theme.ink.opacity(0.04))
        }
    }

    @ChartContentBuilder private var hoverTooltip: some ChartContent {
        if let hoveredAge, let stack = stacks.first(where: { $0.year.ages.first == hoveredAge }),
           let bar = bars.first(where: { $0.age == hoveredAge }) {
            BarTooltipMark(bar: bar, axis: axis) {
                StackTooltip(stack: stack, spouseNames: spouseNames, lineLabel: lineLabel,
                             hovered: hoveredSegment)
            }
        }
    }
}

private struct StackTooltip: View {
    let stack: YearStack
    let spouseNames: [String]
    let lineLabel: String?
    let hovered: ChartSegment?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(YearText.title(stack.year, spouseNames: spouseNames)).fontWeight(.semibold)
            rows(stack.up, below: false)
            rows(stack.down, below: true)
            if let lineLabel, let value = stack.line {
                Divider()
                HStack {
                    Text(lineLabel)
                    Spacer()
                    Text(Money.full(value)).fontWeight(.semibold)
                }
            }
        }
        .tooltipCard()
    }

    private func rows(_ parts: [(series: ChartSeries, amount: Double)], below: Bool) -> some View {
        ForEach(Array(parts.filter { $0.amount >= 0.5 }.enumerated()), id: \.offset) { _, part in
            TooltipSeriesRow(name: part.series.name, color: part.series.color, amount: part.amount,
                             highlighted: hovered?.series == part.series.name && hovered?.isBelow == below)
        }
    }
}

enum YearText {
    /// "2031, Alex 65, Spouse 63".
    static func title(_ year: ProjectionYear, spouseNames: [String]) -> String {
        "\(String(year.year)), " + ages(year, spouseNames: spouseNames)
    }

    /// "Alex 65, Spouse 63".
    static func ages(_ year: ProjectionYear, spouseNames: [String]) -> String {
        zip(spouseNames, year.ages).map { "\($0) \($1)" }.joined(separator: ", ")
    }
}
