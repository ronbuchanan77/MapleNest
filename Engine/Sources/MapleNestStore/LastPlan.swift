import Foundation
import MapleNestEngine

/// Which plan file the app opens on launch: the last one it used, or the default file in
/// Application Support. The first launch starts the default file from a starter plan.
public struct LastPlan {
    public static let defaultsKey = "lastPlanFile"

    public let defaults: UserDefaults
    public let defaultURL: URL

    public init(defaults: UserDefaults = .standard, defaultURL: URL = LastPlan.applicationSupportFile) {
        self.defaults = defaults
        self.defaultURL = defaultURL
    }

    /// ~/Library/Application Support/MapleNest/Plan.maplenest
    public static var applicationSupportFile: URL {
        URL.applicationSupportDirectory.appendingPathComponent("MapleNest").appendingPathComponent("Plan.maplenest")
    }

    /// Opens the last plan file, or the default one if the last is gone. A file with no plan in it
    /// gets the starter plan, saved straight away.
    public func open(orStartWith starterPlan: () -> Plan) throws -> (file: PlanFile, plan: Plan) {
        var url = defaultURL
        if let last = defaults.url(forKey: Self.defaultsKey), FileManager.default.fileExists(atPath: last.path) {
            url = last
        }
        let file = try PlanFile(url: url)
        remember(url)
        if let plan = try file.load() {
            return (file, plan)
        }
        let plan = starterPlan()
        try file.save(plan)
        return (file, plan)
    }

    public func remember(_ url: URL) {
        defaults.set(url, forKey: Self.defaultsKey)
    }
}
