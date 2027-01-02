/// A value to use when a plan file has no entry for a field, because it was written before the field existed.
public protocol DefaultValue {
    associatedtype Value: Codable & Sendable & Equatable
    static var defaultValue: Value { get }
}

/// Marks a plan field added after the first plan file format. Reading a file without the field gives
/// the default value, so older plan files still open, and the type keeps its synthesized Codable.
@propertyWrapper
public struct Defaulted<D: DefaultValue>: Codable, Sendable, Equatable {
    public var wrappedValue: D.Value

    public init(wrappedValue: D.Value) { self.wrappedValue = wrappedValue }

    public init(from decoder: Decoder) throws {
        wrappedValue = try decoder.singleValueContainer().decode(D.Value.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(wrappedValue)
    }
}

extension KeyedDecodingContainer {
    public func decode<D>(_ type: Defaulted<D>.Type, forKey key: Key) throws -> Defaulted<D> {
        try decodeIfPresent(type, forKey: key) ?? Defaulted(wrappedValue: D.defaultValue)
    }
}

public enum False: DefaultValue { public static let defaultValue = false }
public enum Zero: DefaultValue { public static let defaultValue = 0.0 }
public enum Empty<Element: Codable & Sendable & Equatable>: DefaultValue {
    public static var defaultValue: [Element] { [] }
}
/// The plan-wide Expected Return for plans saved before it existed: 5% a year.
public enum DefaultReturn: DefaultValue { public static let defaultValue = 0.05 }
/// The Stress Test's plan-wide volatility for plans saved before it existed: 10% a year, roughly a
/// balanced portfolio of stocks and bonds.
public enum DefaultVolatility: DefaultValue { public static let defaultValue = 0.10 }
/// The Stock Share for plans saved before it existed: 60%, a balanced portfolio.
public enum DefaultStockShare: DefaultValue { public static let defaultValue = 0.60 }
/// The province for plans saved before it could be chosen: Ontario, the only one there was.
public enum DefaultProvince: DefaultValue { public static let defaultValue = Province.ontario }
/// The Optimization Goal for plans saved before it could be chosen: the largest after-tax estate.
public enum DefaultOptimizationGoal: DefaultValue { public static let defaultValue = OptimizationGoal.largestEstate }
