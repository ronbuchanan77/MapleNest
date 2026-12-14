import Foundation
import MapleNestEngine
import MapleNestStore

// maplenest-crosscheck <plan.json> <output folder> [scenario name]
//
// Reads a plan exported from MapleNest (File > Export Plan as JSON…) and writes config.json,
// transactions.csv and balances.csv into the output folder, projected with the plan's own
// Optimization Goal and the 2026 rules, as the app does (docs/cross-check.md).

let arguments = CommandLine.arguments.dropFirst()
guard (2...3).contains(arguments.count) else {
    FileHandle.standardError.write(Data("usage: maplenest-crosscheck <plan.json> <output folder> [scenario name]\n".utf8))
    exit(2)
}
let input = URL(fileURLWithPath: arguments[arguments.startIndex])
let output = URL(fileURLWithPath: arguments[arguments.startIndex + 1])
let scenario = arguments.count == 3 ? arguments[arguments.startIndex + 2] : input.deletingPathExtension().lastPathComponent
do {
    let plan = try PlanJSON.decode(Data(contentsOf: input))
    try crossCheckFiles(plan, rules: .rules2026, goal: plan.optimizationGoal, scenario: scenario).write(to: output)
    print("Wrote \(CrossCheckFiles.configName), \(CrossCheckFiles.transactionsName) and \(CrossCheckFiles.balancesName) to \(output.path)")
} catch {
    FileHandle.standardError.write(Data("maplenest-crosscheck: \(error)\n".utf8))
    exit(1)
}
