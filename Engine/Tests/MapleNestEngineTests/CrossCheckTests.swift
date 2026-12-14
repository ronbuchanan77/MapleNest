import Foundation
import Testing
import MapleNestEngine

/// The test households Ron's outside tool checks against, one folder each with `plan.json` (MapleNest's
/// plan JSON) and the three cross-check files the engine made from it (docs/cross-check.md).
private let householdsFolder = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("crosscheck/households")

private let households: [String] = (try? FileManager.default.contentsOfDirectory(atPath: householdsFolder.path))?
    .filter { FileManager.default.fileExists(atPath: householdsFolder.appendingPathComponent("\($0)/plan.json").path) }
    .sorted() ?? []

private struct PlanDocument: Decodable {
    var plan: Plan
}

private func plan(of household: String) throws -> Plan {
    let data = try Data(contentsOf: householdsFolder.appendingPathComponent("\(household)/plan.json"))
    var plan = try JSONDecoder().decode(PlanDocument.self, from: data).plan
    plan.applyRetirementLinks()
    return plan
}

/// Splits CSV text into rows of fields, honouring quoted fields.
private func rows(_ csv: String) -> [[String]] {
    csv.split(separator: "\n").map { line in
        var fields: [String] = [], field = "", quoted = false
        var chars = Array(line)[...]
        while let c = chars.popFirst() {
            if quoted {
                if c == "\"" {
                    if chars.first == "\"" { field.append("\""); chars = chars.dropFirst() } else { quoted = false }
                } else { field.append(c) }
            } else if c == "\"" { quoted = true }
            else if c == "," { fields.append(field); field = "" }
            else { field.append(c) }
        }
        fields.append(field)
        return fields
    }
}

/// Rows as dictionaries keyed by the header.
private func records(_ csv: String) -> [[String: String]] {
    let all = rows(csv)
    return all.dropFirst().map { Dictionary(uniqueKeysWithValues: zip(all[0], $0)) }
}

/// What the outside tool does: rebuild every balance from config.json and transactions.csv alone,
/// following the conventions config.json states. Keyed by "year|account".
private func rebuiltBalances(_ files: CrossCheckFiles) throws -> [String: Double] {
    let config = try JSONSerialization.jsonObject(with: Data(files.config.utf8)) as! [String: Any]
    let startYear = config["startYear"] as! Int, endYear = config["endYear"] as! Int
    let accounts = config["accounts"] as! [[String: Any]]
    var flows: [String: Double] = [:]
    for row in records(files.transactions) where row["affects_balance"] == "yes" {
        flows["\(row["year"]!)|\(row["account"]!)", default: 0] += Double(row["amount"]!)!
    }
    var result: [String: Double] = [:]
    for account in accounts {
        let name = account["name"] as! String, rate = account["expectedReturn"] as! Double
        var balance = account["startingBalance"] as! Double
        for year in startYear...endYear {
            if year > startYear { balance *= 1 + rate }
            balance += flows["\(year)|\(name)"] ?? 0
            result["\(year)|\(name)"] = balance
        }
    }
    return result
}

@Test func thereAreFiveToEightTestHouseholds() {
    #expect((5...8).contains(households.count), "\(households)")
}

/// Each household's files are enough to rebuild every balance to the cent, and the checked-in
/// files are what the engine makes today. After an engine change that moves the numbers,
/// regenerate them with scripts/crosscheck-fixtures.sh and review the diff.
@Test(arguments: households) func householdFilesRebuildTheBalancesAndMatchTheEngine(_ household: String) throws {
    let plan = try plan(of: household)
    let files = crossCheckFiles(plan, rules: .rules2026, goal: plan.optimizationGoal, scenario: household)

    let rebuilt = try rebuiltBalances(files)
    let balanceRows = records(files.balances).filter { $0["account"] != "TOTAL" }
    #expect(balanceRows.count == rebuilt.count)
    for row in balanceRows {
        let key = "\(row["year"]!)|\(row["account"]!)"
        let expected = Double(row["balance"]!)!
        // Each flow is rounded to the cent, which compounds to some cents over a long plan; well under
        // the $1 the comparison flags.
        #expect(abs((rebuilt[key] ?? .nan) - expected) < 0.5, "\(household) \(key): rebuilt \(rebuilt[key] ?? .nan), engine \(expected)")
    }

    let folder = householdsFolder.appendingPathComponent(household)
    for (name, text) in [(CrossCheckFiles.configName, files.config), (CrossCheckFiles.transactionsName, files.transactions),
                         (CrossCheckFiles.balancesName, files.balances)] {
        let checkedIn = try? String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)
        #expect(checkedIn == text, "\(household)/\(name) is out of date: run scripts/crosscheck-fixtures.sh")
    }
}

/// A small plan whose files can be read by eye.
private func smallPlan() -> Plan {
    var plan = Plan(
        startYear: 2026,
        spouses: [Spouse(name: "Jordan", birthDate: CalendarDate(1966, 4, 1), retirementDate: CalendarDate(2027, 1, 1),
                         planEndAge: 63, cppEstimate: 10_000, cppStartAge: 60)],
        accounts: [
            Account(name: "Jordan RRSP", owner: "Jordan", type: .rrsp, balance: 200_000, expectedReturn: 0.05),
            Account(name: "Jordan TFSA", owner: "Jordan", type: .tfsa, balance: 50_000, expectedReturn: 0.04),
        ],
        inflationRate: 0.02,
        oneTimeEvents: [OneTimeEvent(name: "Gift, from Mom", date: CalendarDate(2026, 9, 1), amount: 5_000, direction: .moneyIn,
                                     account: "Jordan TFSA")],
        spendingPhases: [SpendingPhase(name: "Go-go", fromAge: 60, toAge: 63, yearlyTarget: 40_000)]
    )
    plan.legacyTarget = 100_000
    plan.contributionRoom = [ContributionRoom(spouse: "Jordan", tfsaRoom: 7_000)]
    return plan
}

@Test func configHoldsEveryAssumptionTheProjectionUsed() throws {
    let files = crossCheckFiles(smallPlan(), rules: .rules2026, goal: .leastLifetimeTax, scenario: "Small")
    let config = try JSONSerialization.jsonObject(with: Data(files.config.utf8)) as! [String: Any]

    #expect(config["format"] as? String == "MapleNest cross-check")
    #expect(config["scenario"] as? String == "Small")
    #expect(config["startYear"] as? Int == 2026)
    #expect(config["endYear"] as? Int == 2029)
    #expect(config["inflationRate"] as? Double == 0.02)
    #expect(config["taxRulesYear"] as? Int == 2026)
    #expect(config["optimizationGoal"] as? String == "leastLifetimeTax")
    #expect(!(config["withdrawalStrategy"] as? String ?? "").isEmpty)
    #expect((config["conventions"] as? [String])?.isEmpty == false)
    let accounts = config["accounts"] as! [[String: Any]]
    #expect(accounts.map { $0["name"] as? String } == ["Jordan RRSP", "Jordan TFSA"])
    #expect(accounts[0]["expectedReturn"] as? Double == 0.05)
    #expect(accounts[0]["startingBalance"] as? Double == 200_000)
    #expect(accounts[1]["type"] as? String == "TFSA")
    let plan = config["plan"] as! [String: Any]
    let spouse = (plan["spouses"] as! [[String: Any]])[0]
    #expect(spouse["retirementDate"] as? String == "2027-01-01")
    #expect(spouse["planEndAge"] as? Int == 63)
    #expect(spouse["cppEstimate"] as? Double == 10_000)
    #expect((plan["spendingPhases"] as! [[String: Any]])[0]["yearlyTarget"] as? Double == 40_000)
    #expect(plan["legacyTarget"] as? Double == 100_000)
    #expect((config["rules"] as? [String: Any])?["taxYear"] as? Int == 2026)
}

@Test func transactionsListAccountMoneyAndHouseholdMoneyApart() {
    let files = crossCheckFiles(smallPlan(), rules: .rules2026, goal: .largestEstate, scenario: "Small")
    let all = rows(files.transactions)
    #expect(all[0] == ["year", "date", "account", "owner", "account_type", "type", "amount", "affects_balance", "label"])
    let list = records(files.transactions)

    // The gift lands in the Snapshot year, pinned to the TFSA, and its comma survives.
    #expect(list.contains { $0["year"] == "2026" && $0["date"] == "2026-09-01" && $0["account"] == "Jordan TFSA"
        && $0["type"] == "one_time_event_in" && $0["amount"] == "5000.00" && $0["affects_balance"] == "yes"
        && $0["label"] == "Gift, from Mom" })
    // Retired from 2027 at 61: CPP comes in, withdrawals go out, tax and spending are household rows.
    let year2027 = list.filter { $0["year"] == "2027" }
    #expect(year2027.contains { $0["type"] == "cpp" && $0["owner"] == "Jordan" && $0["affects_balance"] == "no"
        && Double($0["amount"]!)! > 0 })
    #expect(year2027.contains { $0["type"] == "withdrawal" && $0["affects_balance"] == "yes" && Double($0["amount"]!)! < 0 })
    #expect(year2027.contains { $0["type"] == "spending" && $0["affects_balance"] == "no" && Double($0["amount"]!)! < 0 })
    #expect(year2027.contains { $0["type"] == "federal_tax" && Double($0["amount"]!)! < 0 })
    // Nothing worth less than a cent is listed.
    #expect(!list.contains { $0["amount"] == "0.00" || $0["amount"] == "-0.00" })
}

@Test func balancesGiveEachAccountAndTheTotalInBothDollars() {
    let plan = smallPlan()
    let projection = project(plan, rules: .rules2026, goal: .largestEstate)
    let files = crossCheckFiles(plan, rules: .rules2026, goal: .largestEstate, scenario: "Small")
    let all = rows(files.balances)
    #expect(all[0] == ["year", "account", "owner", "account_type", "balance", "balance_today_dollars"])
    #expect(all.count == 1 + projection.years.count * 3)
    #expect(all[1] == ["2026", "Jordan RRSP", "Jordan", "RRSP", "200000.00", "200000.00"])
    #expect(all[2] == ["2026", "Jordan TFSA", "Jordan", "TFSA", "55000.00", "55000.00"])
    #expect(all[3] == ["2026", "TOTAL", "", "", "255000.00", "255000.00"])
    let total2027 = all.first { $0[0] == "2027" && $0[1] == "TOTAL" }!
    let nominal = projection.years[1].accountsTotal
    #expect(abs(Double(total2027[4])! - nominal) < 0.006)
    #expect(abs(Double(total2027[5])! - nominal / 1.02) < 0.006)
}
