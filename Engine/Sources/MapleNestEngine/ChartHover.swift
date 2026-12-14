/// One year's bar on a yearly chart: from the lowest amount hanging below zero to the top of the stack.
public struct ChartBar: Sendable, Equatable {
    public let age: Int
    public let bottom: Double
    public let top: Double

    public init(age: Int, bottom: Double, top: Double) {
        self.age = age
        self.bottom = bottom
        self.top = top
    }

    /// The bar drawn under a point in chart values, or nil over empty space. `halfWidth` is half a
    /// bar's width in years.
    public static func under(age: Double, amount: Double, in bars: [ChartBar], halfWidth: Double) -> ChartBar? {
        bars.first { abs(age - Double($0.age)) <= halfWidth && ($0.bottom...$0.top).contains(amount) }
    }
}

/// One coloured layer of a year's stacked bar.
public struct ChartSegment: Sendable, Equatable {
    public let age: Int
    public let series: String
    public let bottom: Double
    public let top: Double

    public init(age: Int, series: String, bottom: Double, top: Double) {
        self.age = age
        self.series = series
        self.bottom = bottom
        self.top = top
    }

    /// Whether the segment hangs below zero.
    public var isBelow: Bool { top <= 0 }

    /// The segment of the `age` bar at a height in chart values, or nil outside the stack. A height on
    /// the edge between two segments counts for the first listed.
    public static func under(age: Int, amount: Double, in segments: [ChartSegment]) -> ChartSegment? {
        segments.first { $0.age == age && ($0.bottom...$0.top).contains(amount) }
    }
}
