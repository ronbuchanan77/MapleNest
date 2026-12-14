import Foundation
import MapleNestEngine

extension Plan {
    /// What this plan changes from `baseline`, one plain line per change, such as
    /// "Alex's Retirement Date: 2032-07-01 → 2030-07-01" or "Added One-time Event \"Inheritance\"".
    ///
    /// Works on the plan's JSON document (docs/plan-json-format.md), so fields added later are listed
    /// without changes here. Things that come from InvestmentTracker rather than from a what-if (the
    /// Snapshot month and year, the tracking start, tracker mappings) are left out.
    public func changes(from baseline: Plan) -> [String] {
        guard let new = Self.tree(self), let old = Self.tree(baseline) else { return [] }
        return PlanDiff().object(old, new, context: .plan)
    }

    private static func tree(_ plan: Plan) -> [String: Any]? {
        guard let data = try? PlanJSON.encode(plan),
              let document = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return document["plan"] as? [String: Any]
    }
}

/// Walks two plan documents and words the differences.
private struct PlanDiff {
    enum Context {
        case plan
        /// Inside one Spouse, Account or other item: lines start with `prefix`.
        case item(prefix: String)
    }

    /// Plan-level keys in the order Alex sees them; any others follow alphabetically.
    static let planOrder = [
        "spouses", "accounts", "recurringContributions", "oneTimeEvents", "spendingPhases", "home", "mortgage", "contributionRoom",
        "allocationOrder", "inflationRate", "defaultReturn",
    ]
    static let ignoredPlanKeys: Set = ["startYear", "snapshotMonth", "trackingStartMonth", "contributionRoomUpdated", "removedTrackerIDs"]
    static let ignoredItemKeys: Set = ["birthYear", "tracker", "byHand"]

    /// What one item in a plan-level list is called, and the field that names it.
    static let collections: [String: (singular: String, key: String)] = [
        "accounts": ("Account", "name"),
        "recurringContributions": ("Recurring Contribution", "name"),
        "oneTimeEvents": ("One-time Event", "name"),
        "spendingPhases": ("Spending Phase", "name"),
        "contributionRoom": ("Contribution Room", "spouse"),
        "withdrawalOverrides": ("Withdrawal Override", "phase"),
    ]

    static let labels: [String: String] = [
        "inflationRate": "Inflation Rate", "defaultReturn": "Default return", "allocationOrder": "Allocation Order",
        "volatility": "Stress Test volatility", "optimizationGoal": "Optimization Goal",
        "retirementDate": "Retirement Date", "planEndAge": "Plan End Age", "cppEstimate": "CPP Estimate",
        "cppStartAge": "CPP start age", "oasStartAge": "OAS Start Age",
        "oasResidenceYears": "years of Canadian residence", "workplacePension": "Workplace Pension",
        "expectedReturn": "Expected Return", "usesDefaultReturn": "follows the default return", "costBase": "Cost Base",
        "rrspDeductionLimit": "RRSP deduction limit", "tfsaRoom": "TFSA room", "fhsaRoom": "FHSA room",
        "newRRSPRoomPerYear": "new RRSP room a year", "marginalRate": "Marginal Rate",
        "fromAge": "from age", "toAge": "to age", "yearlyAmount": "amount",
        "home": "Home", "mortgage": "Mortgage", "shares": "shares",
        "fromRetirement": "starts at", "toRetirement": "ends at", "dateRetirement": "date set by", "endRetirement": "end set by",
        "ageRetirement": "move set by", "startRetirement": "start set by", "cppRetirement": "CPP start set by",
        "oasRetirement": "OAS start set by",
    ]

    /// Inputs that are either there or not, worded "Added …" or "Removed …" when one side has none.
    static let optionalObjects: Set = ["home", "mortgage", "downsizing"]

    func object(_ old: [String: Any], _ new: [String: Any], context: Context) -> [String] {
        let keys = Set(old.keys).union(new.keys)
        let ordered: [String]
        switch context {
        case .plan:
            let rest = keys.subtracting(Self.planOrder).subtracting(Self.ignoredPlanKeys).sorted()
            ordered = Self.planOrder.filter(keys.contains) + rest
        case .item:
            ordered = keys.subtracting(Self.ignoredItemKeys).sorted()
        }
        return ordered.flatMap { key in
            field(key, old[key], new[key], in: (old, new), context: context)
        }
    }

    private func field(_ key: String, _ old: Any?, _ new: Any?, in parents: ([String: Any], [String: Any]),
                       context: Context) -> [String] {
        if isEqual(old, new) { return [] }
        // An Account following the default return moves with it; the default return change says it once.
        if key == "expectedReturn", parents.0["usesDefaultReturn"] as? Bool == true,
           parents.1["usesDefaultReturn"] as? Bool == true { return [] }

        if case .plan = context, key == "spouses",
           let oldList = old as? [[String: Any]], let newList = new as? [[String: Any]] {
            func name(_ item: [String: Any], _ i: Int) -> String { item["name"] as? String ?? "Spouse \(i + 1)" }
            let removed = oldList.indices.dropFirst(newList.count).map { "Removed Spouse \"\(name(oldList[$0], $0))\"" }
            return removed + newList.indices.flatMap { i -> [String] in
                let name = name(newList[i], i)
                guard oldList.indices.contains(i) else { return ["Added Spouse \"\(name)\""] }
                return object(oldList[i], newList[i], context: .item(prefix: "\(name)'s "))
            }
        }
        if case .plan = context, let oldList = (old ?? []) as? [[String: Any]], let newList = (new ?? []) as? [[String: Any]] {
            let (singular, nameKey) = Self.collections[key] ?? (Self.humanize(key, singular: true).capitalizedFirst, "name")
            return list(oldList, newList, singular: singular, nameKey: nameKey)
        }

        let label = Self.labels[key] ?? Self.humanize(key, singular: false)
        let prefix: String
        switch context {
        case .plan: prefix = ""
        case .item(let p): prefix = p
        }
        if Self.optionalObjects.contains(key), (old == nil) != (new == nil) {
            return ["\(old == nil ? "Added" : "Removed") \(prefix)\(label)"]
        }
        if let oldObject = old as? [String: Any], let newObject = new as? [String: Any] {
            return object(oldObject, newObject, context: .item(prefix: "\(prefix)\(label) "))
        }
        return ["\(prefix)\(label): \(Self.describe(key, old)) → \(Self.describe(key, new))"]
    }

    private func list(_ old: [[String: Any]], _ new: [[String: Any]], singular: String, nameKey: String) -> [String] {
        func name(_ item: [String: Any], _ index: Int) -> String { item[nameKey] as? String ?? "\(index + 1)" }
        let oldNames = old.enumerated().map { name($1, $0) }
        let newNames = new.enumerated().map { name($1, $0) }
        var lines = oldNames.filter { !newNames.contains($0) }.map { "Removed \(singular) \"\($0)\"" }
        for (i, item) in new.enumerated() {
            let itemName = newNames[i]
            if let j = oldNames.firstIndex(of: itemName) {
                lines += object(old[j], item, context: .item(prefix: "\(singular) \"\(itemName)\" "))
            } else {
                lines.append("Added \(singular) \"\(itemName)\"")
            }
        }
        return lines
    }

    // MARK: Words

    private func isEqual(_ a: Any?, _ b: Any?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case (let a as NSObject, let b as NSObject): a.isEqual(b)
        default: false
        }
    }

    /// "yearlyIncrease" → "yearly increase"; with `singular`, a trailing "s" is dropped.
    static func humanize(_ key: String, singular: Bool) -> String {
        var words = ""
        for character in key {
            if character.isUppercase { words += " " }
            words += character.lowercased()
        }
        if singular, words.hasSuffix("s") { words.removeLast() }
        return words
    }

    static func describe(_ key: String, _ value: Any?) -> String {
        guard let value, !(value is NSNull) else { return "none" }
        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return number.boolValue ? "yes" : "no" }
            let lower = key.lowercased()
            if ["rate", "return", "increase", "volatility"].contains(where: lower.hasSuffix) { return percent(number.doubleValue) }
            if ["amount", "balance", "target", "room", "limit", "estimate", "value", "payment", "peryear"]
                .contains(where: lower.hasSuffix) { return money(number.doubleValue) }
            return number.stringValue
        }
        if key == "optimizationGoal", let text = value as? String, let goal = OptimizationGoal(rawValue: text) {
            return goal.title
        }
        if let text = value as? String { return text }
        if let list = value as? [Any] { return list.map { describe(key, $0) }.joined(separator: ", ") }
        if key.hasSuffix("Retirement"), let spouse = (value as? [String: Any])?["spouse"] as? String {
            return "\(spouse) retires"
        }
        if key == "workplacePension", let pension = value as? [String: Any] {
            let amount = money((pension["yearlyAmount"] as? NSNumber)?.doubleValue ?? 0)
            let age = (pension["startAge"] as? NSNumber)?.stringValue ?? "?"
            let indexed = pension["indexed"] as? Bool == true ? "indexed" : "not indexed"
            return "\(amount) a year from \(age), \(indexed)"
        }
        return "set"
    }

    static func percent(_ fraction: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_CA")
        formatter.maximumFractionDigits = 2
        return (formatter.string(from: NSNumber(value: fraction * 100)) ?? "\(fraction * 100)") + "%"
    }

    static func money(_ amount: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_CA")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = amount.rounded() == amount ? 0 : 2
        formatter.maximumFractionDigits = formatter.minimumFractionDigits
        return (amount < 0 ? "−$" : "$") + (formatter.string(from: NSNumber(value: abs(amount))) ?? "\(abs(amount))")
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
