import MapleNestEngine
import MapleNestStore
import SwiftUI

/// Decisions > Scenarios: every plan's headline numbers side by side, each as a change against the
/// baseline, and what each Scenario changes from it.
struct ScenariosScreen: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let rows = ScenarioRow.all(workspace)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom) {
                ScreenTitle(
                    title: "Scenarios",
                    lead: "Every scenario starts as a copy of a plan with a few changes. Each number is compared with the baseline, \(workspace.baselineName), which the Monthly check-in also tracks against."
                )
                Spacer()
                Button("New scenario") {
                    workspace.newScenario()
                }
                .buttonStyle(PrimaryButtonStyle())
                .help("Copies \(workspace.selectedPlanName) into a new Scenario")
            }
            if workspace.scenarios.list.isEmpty {
                Card {
                    CardTitle(title: "No scenarios yet",
                              subtitle: "New scenario copies the plan on screen. Change any input in the copy, then come back here to compare it with the Base plan.")
                }
            }
            let measures = HeadlineMeasure.allCases
            VStack(spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(Array(measures.prefix(3)), id: \.self) { MeasureCard(measure: $0, rows: rows) }
                }
                HStack(alignment: .top, spacing: 14) {
                    ForEach(Array(measures.dropFirst(3)), id: \.self) { MeasureCard(measure: $0, rows: rows) }
                }
            }
            ChangesCard(rows: rows)
        }
    }
}

/// One plan on the Scenarios screen: its headline numbers and their changes against the baseline.
private struct ScenarioRow: Identifiable {
    let id: Scenario.ID?
    let name: String
    let color: Color
    let isBaseline: Bool
    let changes: [HeadlineChange]
    let planChanges: [String]

    @MainActor static func all(_ workspace: Workspace) -> [ScenarioRow] {
        let baselineID = workspace.scenarios.baselineID
        let baselinePlan = workspace.baselinePlan
        let baseline = HeadlineNumbers(workspace.projection(of: baselinePlan),
                                       successRate: workspace.stressTest(of: baselinePlan)?.successRate)
        return workspace.allPlans.enumerated().map { i, entry in
            let numbers = HeadlineNumbers(workspace.projection(of: entry.plan),
                                          successRate: workspace.stressTest(of: entry.plan)?.successRate)
            return ScenarioRow(
                id: entry.id, name: entry.name, color: ScenarioColors.color(i),
                isBaseline: entry.id == baselineID,
                changes: numbers.compared(with: baseline),
                planChanges: entry.plan.changes(from: baselinePlan))
        }
    }
}

enum ScenarioColors {
    /// The Base plan in ink, then the data series colours.
    static func color(_ index: Int) -> Color {
        index == 0 ? Theme.ink : Theme.series[(index - 1) % Theme.series.count]
    }
}

/// Words for each headline number on the Scenarios screen.
enum ScenarioFormat {
    static func title(_ measure: HeadlineMeasure) -> String {
        switch measure {
        case .fundedPercent: "Plan funded"
        case .successRate: "Success rate"
        case .estate: "Left at the end"
        case .lifetimeTax: "Lifetime tax"
        case .yearsShort: "Years short"
        }
    }

    static func subtitle(_ measure: HeadlineMeasure) -> String {
        switch measure {
        case .fundedPercent: "The most spending each plan supports, as a share of the spending planned"
        case .successRate: "The share of Stress Test runs in which every year's spending and goals are funded"
        case .estate: "Net worth at the end of the plan after the final tax return, in the dollars chosen above"
        case .lifetimeTax: "Federal and Ontario tax over the whole plan, in the dollars chosen above"
        case .yearsShort: "Years with a Shortfall"
        }
    }

    static func value(_ measure: HeadlineMeasure, _ value: Double?) -> String {
        guard let value else { return "—" }
        switch measure {
        case .fundedPercent, .successRate: return Headline.percent(value)
        case .estate, .lifetimeTax: return Money.short(value)
        case .yearsShort: return Int(value) == 1 ? "1 yr" : "\(Int(value)) yrs"
        }
    }

    /// "+12 pts", "−$40k", "+2 yrs", "Same" or "Baseline".
    static func change(_ change: HeadlineChange, isBaseline: Bool) -> String {
        if isBaseline { return "Baseline" }
        switch change.verdict {
        case .notCompared: return "—"
        case .same: return "Same"
        case .favourable, .unfavourable: break
        }
        let delta = change.change ?? 0
        let sign = delta > 0 ? "+" : "−"
        switch change.measure {
        case .fundedPercent, .successRate: return "\(sign)\(Int((abs(delta) * 100).rounded())) pts"
        case .estate, .lifetimeTax: return sign + Money.short(abs(delta))
        case .yearsShort: return "\(sign)\(Int(abs(delta))) yrs"
        }
    }

    static func color(_ change: HeadlineChange, isBaseline: Bool) -> Color {
        if isBaseline { return Theme.ink3 }
        switch change.verdict {
        case .favourable: return CheckInFormat.good
        case .unfavourable: return CheckInFormat.bad
        case .same, .notCompared: return Theme.ink3
        }
    }

    static func accessibility(_ change: HeadlineChange, isBaseline: Bool) -> String {
        if isBaseline { return "baseline" }
        switch change.verdict {
        case .favourable: return "\(self.change(change, isBaseline: false)), favourable"
        case .unfavourable: return "\(self.change(change, isBaseline: false)), unfavourable"
        case .same: return "same as the baseline"
        case .notCompared: return "not compared"
        }
    }
}

/// One headline number for every plan: a bar, the value and the change against the baseline.
private struct MeasureCard: View {
    let measure: HeadlineMeasure
    let rows: [ScenarioRow]

    var body: some View {
        let values = rows.map { $0.changes.first { $0.measure == measure } }
        let largest = max(values.compactMap { $0?.value.map(abs) }.max() ?? 0, 1e-9)
        Card {
            CardTitle(title: ScenarioFormat.title(measure), subtitle: ScenarioFormat.subtitle(measure))
            VStack(spacing: 8) {
                ForEach(rows.indices, id: \.self) { i in
                    if let change = values[i] {
                        let row = rows[i]
                        HStack(spacing: 10) {
                            Text(row.name).lineLimit(1).frame(minWidth: 60, maxWidth: 150, alignment: .leading)
                            GeometryReader { geometry in
                                ZStack(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 4).fill(Theme.background)
                                    RoundedRectangle(cornerRadius: 4).fill(row.color)
                                        .frame(width: geometry.size.width * abs(change.value ?? 0) / largest)
                                }
                            }
                            .frame(height: 8)
                            Text(ScenarioFormat.value(measure, change.value))
                                .fontWeight(.semibold)
                                .frame(width: 80, alignment: .trailing)
                            let favoured = change.verdict == .favourable || change.verdict == .unfavourable
                            Text(ScenarioFormat.change(change, isBaseline: row.isBaseline))
                                .font(.system(size: 12, weight: favoured && !row.isBaseline ? .semibold : .regular))
                                .foregroundStyle(ScenarioFormat.color(change, isBaseline: row.isBaseline))
                                .frame(width: 76, alignment: .trailing)
                        }
                        .font(.system(size: 13))
                        .monospacedDigit()
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(row.name)
                        .accessibilityValue("\(ScenarioFormat.value(measure, change.value)), \(ScenarioFormat.accessibility(change, isBaseline: row.isBaseline))")
                    }
                }
            }
        }
    }
}

/// What each plan changes from the baseline, with open, rename, baseline and delete.
private struct ChangesCard: View {
    @Environment(Workspace.self) private var workspace
    let rows: [ScenarioRow]

    var body: some View {
        Card {
            CardTitle(title: "What each scenario changes",
                      subtitle: "Compared with the baseline, \(workspace.baselineName). The baseline is the plan the Monthly check-in tracks against.")
            VStack(spacing: 0) {
                ForEach(rows) { row in
                    Rectangle().fill(Theme.line).frame(height: 1)
                    ChangeRow(row: row).padding(.vertical, 10)
                }
            }
        }
    }
}

private struct ChangeRow: View {
    @Environment(Workspace.self) private var workspace
    let row: ScenarioRow

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 2).fill(row.color).frame(width: 9, height: 9)
                if let id = row.id {
                    ScenarioNameField(id: id, name: row.name)
                } else {
                    Text(row.name).fontWeight(.medium)
                }
            }
            .frame(width: 240, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                if row.isBaseline {
                    Text("The baseline").foregroundStyle(Theme.ink3)
                } else if row.planChanges.isEmpty {
                    Text("No changes from the baseline").foregroundStyle(Theme.ink3)
                } else {
                    ForEach(row.planChanges, id: \.self) { Text($0) }
                }
            }
            .font(.system(size: 13))
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
            HStack(spacing: 8) {
                if row.isBaseline {
                    Text("Baseline")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CheckInFormat.good)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 22)
                        .background(CheckInFormat.goodBackground, in: Capsule())
                        .help("The Monthly check-in tracks against this plan")
                } else {
                    Button("Make baseline") { workspace.setBaseline(row.id) }
                        .buttonStyle(OutlineButtonStyle())
                        .help("Track the Monthly check-in against \(row.name)")
                }
                Button("Open") {
                    workspace.selectedScenarioID = row.id
                    workspace.screen = .overview
                }
                .buttonStyle(OutlineButtonStyle())
                if let id = row.id {
                    RemoveButton(label: "Delete \(row.name)") { workspace.deleteScenario(id) }
                } else {
                    Color.clear.frame(width: 26, height: 26)
                }
            }
        }
    }
}

/// A Scenario's name, renamed when Alex presses Return or leaves the field. A blank name keeps the old one.
private struct ScenarioNameField: View {
    @Environment(Workspace.self) private var workspace
    let id: Scenario.ID
    let name: String
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("Scenario name", text: $draft)
            .fieldBox(width: 210)
            .focused($focused)
            .onAppear { draft = name }
            .onChange(of: name) { draft = name }
            .onSubmit(commit)
            .onChange(of: focused) { if !focused { commit() } }
            .accessibilityLabel("Scenario name")
    }

    private func commit() {
        workspace.renameScenario(id, to: draft)
        draft = workspace.scenarios[id]?.name ?? name
    }
}

/// The prototype's dark primary button.
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(minHeight: 34)
            .background(configuration.isPressed ? Color(hex: 0x26324A) : Theme.ink, in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
    }
}
