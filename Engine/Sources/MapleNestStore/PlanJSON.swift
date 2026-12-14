import Foundation
import MapleNestEngine

/// The plan as JSON, in the format documented in docs/plan-json-format.md. Used for the JSON export
/// and as the plan document inside the plan file.
public enum PlanJSON {
    public static let format = "MapleNest plan"
    /// Bump when a change would stop an older MapleNest reading the file correctly; document it.
    public static let formatVersion = 1

    public static func encode(_ plan: Plan) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(Document(format: format, formatVersion: formatVersion, plan: plan))
    }

    public static func decode(_ data: Data) throws -> Plan {
        let header = try JSONDecoder().decode(Header.self, from: data)
        guard header.format == format else {
            throw PlanJSONError(description: "This is not a MapleNest plan (format \"\(header.format)\").")
        }
        guard header.formatVersion <= formatVersion else {
            throw PlanJSONError(description: "This plan was written by a newer MapleNest (format version \(header.formatVersion)).")
        }
        var plan = try JSONDecoder().decode(Document.self, from: data).plan
        // Linked values are saved too, but the Retirement Date may have been edited by hand since.
        plan.applyRetirementLinks()
        return plan
    }

    private struct Header: Decodable {
        var format: String
        var formatVersion: Int
    }

    private struct Document: Codable {
        var format: String
        var formatVersion: Int
        var plan: Plan
    }
}

public struct PlanJSONError: Error, CustomStringConvertible {
    public let description: String
}
