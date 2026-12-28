import MapleNestEngine
import SwiftUI

/// Your plan > Spending and goals: the Spending Phases, the Spending Goals and the Legacy
/// Target, plus any outgoing One-time Events the plan already has. Where the money lands is a result,
/// so it lives on Cash flow (UX review B6).
struct SpendingScreen: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ScreenTitle(title: "Spending and goals")
            SpendingPhasesCard()
            SpendingGoalsCard()
            OneTimeSpendingCard()
            LegacyCard()
        }
    }
}

/// The Spending Phases: add, split and remove them, with gaps and overlaps flagged and each phase
/// shown as fully funded or with its Shortfall.
private struct SpendingPhasesCard: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let plan = workspace.plan
        let projection = workspace.projection
        let reference = plan.referenceSpouse.name
        Card {
            CardTitle(title: "Spending phases",
                      subtitle: "After tax, in today's dollars. Ages are \(reference)'s.")
            ForEach(plan.spendingPhaseIssues.indices, id: \.self) { i in
                issueRow(plan.spendingPhaseIssues[i], plan: plan)
            }
            if projection.spendingScale > 1 {
                Text("Your goal is \u{201C}\(OptimizationGoal.highestSpending.title)\u{201D}, so the plan spends \(Headline.percent(projection.spendingScale)) of these targets.")
                    .font(.system(size: 13, weight: .medium)).padding(.bottom, 10)
            }
            if plan.spendingPhases.isEmpty {
                Text("Add a spending phase to see if your money lasts.").foregroundStyle(Theme.ink3).padding(.bottom, 10)
            } else {
                WideRows {
                    Rectangle().fill(Theme.line2).frame(height: 1)
                    ForEach(plan.spendingPhases.indices, id: \.self) { i in
                        if let row = workspace.spendingPhase(at: i) {
                            PhaseRow(phase: row, status: PhaseStatus(phase: plan.spendingPhases[i], projection: projection),
                                     split: { split(at: i) }, remove: { workspace.plan.spendingPhases.remove(at: i) })
                                .padding(.vertical, 6)
                            Rectangle().fill(Theme.line).frame(height: 1)
                        }
                    }
                }
                .padding(.bottom, 12)
            }
            HStack(spacing: 10) {
                Button("Add spending phase") { workspace.addSpendingPhase() }
                    .buttonStyle(OutlineButtonStyle())
                if plan.spendingPhases.isEmpty {
                    Button("Start with go-go, slow-go and no-go") {
                        workspace.plan.spendingPhases = workspace.plan.defaultSpendingPhases()
                    }
                    .buttonStyle(OutlineButtonStyle())
                }
            }
            if let detail = Headline.detail(projection, plan: plan) {
                Text(detail).font(.system(size: 13)).foregroundStyle(Theme.ink2).padding(.top, 12)
            }
        }
    }

    /// Splits a phase in two at its middle age; the second half keeps the target.
    private func split(at index: Int) {
        let phase = workspace.plan.spendingPhases[index]
        guard phase.toAge > phase.fromAge else { return }
        let middle = (phase.fromAge + phase.toAge + 1) / 2
        var later = SpendingPhase(name: "\(phase.name) (later)", fromAge: middle, toAge: phase.toAge,
                                  yearlyTarget: phase.yearlyTarget)
        later.toRetirement = phase.toRetirement
        workspace.plan.spendingPhases[index].toRetirement = nil
        workspace.plan.spendingPhases[index].toAge = middle - 1
        workspace.plan.spendingPhases.insert(later, at: index + 1)
    }

    /// A coverage problem in red; a gap after the last phase says what to do and offers the fix.
    @ViewBuilder
    private func issueRow(_ issue: SpendingPhaseIssue, plan: Plan) -> some View {
        let last = plan.spendingPhases.indices.max { plan.spendingPhases[$0].toAge < plan.spendingPhases[$1].toAge }
        HStack(spacing: 10) {
            Label(message(for: issue), systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(CheckInFormat.bad)
                .font(.system(size: 13))
            if case let .gap(from, to) = issue, let last,
               plan.spendingPhases[last].toAge + 1 == from {
                Button("Extend \(plan.spendingPhases[last].name) to \(to)") { extend(last, to: to) }
                    .buttonStyle(OutlineButtonStyle())
            }
        }
        .padding(.bottom, 6)
    }

    private func message(for issue: SpendingPhaseIssue) -> String {
        switch issue {
        case let .gap(from, to):
            from == to ? "Age \(from) has no phase." : "Ages \(from) to \(to) have no phase."
        case .overlap:
            issue.description
        }
    }

    /// Ends a phase at `age`, no longer following a retirement.
    private func extend(_ index: Int, to age: Int) {
        workspace.plan.spendingPhases[index].toRetirement = nil
        workspace.plan.spendingPhases[index].toAge = age
    }
}

/// Whether every year of a phase is funded, or how short it falls.
private struct PhaseStatus {
    let yearsShort: Int
    let largestShortfall: Double

    init(phase: SpendingPhase, projection: Projection) {
        let years = projection.years.filter { $0.spendingPhase == phase.name && $0.target > 0 }
        yearsShort = years.filter { !$0.isFunded }.count
        largestShortfall = years.map(\.shortfall).max() ?? 0
    }
}

private struct PhaseRow: View {
    @Environment(Workspace.self) private var workspace
    @Binding var phase: SpendingPhase
    let status: PhaseStatus
    let split: () -> Void
    let remove: () -> Void

    /// Name, ages, yearly target, status and a row menu on one line.
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            TextField("Name", text: $phase.name).fieldBox(width: 120)
            HStack(alignment: .top, spacing: 6) {
                LinkedAgeField(label: "\(phase.name) from age", age: $phase.fromAge, link: $phase.fromRetirement,
                               range: 40...110,
                               caption: workspace.plan.linkedAgeCaption(of: workspace.plan.referenceSpouse,
                                                                        at: phase.fromRetirement))
                Text(phase.toRetirement == nil ? "to" : "until").foregroundStyle(Theme.ink3).rowText()
                    .frame(width: RowWidth.ageRangeWord)
                LinkedAgeField(label: "\(phase.name) to age", age: $phase.toAge, link: $phase.toRetirement,
                               range: phase.fromAge...max(phase.fromAge, 110),
                               caption: workspace.plan.linkedAgeCaption(of: workspace.plan.referenceSpouse,
                                                                        at: phase.toRetirement, until: true))
            }
            .frame(width: RowWidth.ageRange, alignment: .leading)
            HStack(spacing: 4) {
                MoneyField(label: "\(phase.name) after-tax target a year", value: $phase.yearlyTarget, width: 100)
                Text("a year").font(.system(size: 12.5)).foregroundStyle(Theme.ink3).fixedSize()
            }
            if status.yearsShort == 0 {
                Label("Fully funded", systemImage: "checkmark").foregroundStyle(CheckInFormat.good)
                    .font(.system(size: 13)).rowText()
            } else {
                Text("Short in \(status.yearsShort) yr, up to \(Money.full(status.largestShortfall))")
                    .foregroundStyle(CheckInFormat.bad).font(.system(size: 13)).monospacedDigit().rowText()
            }
            Spacer(minLength: 0)
            Menu {
                Button("Split in two", action: split).disabled(phase.toAge <= phase.fromAge)
                Button("Remove", role: .destructive, action: remove)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.ink3)
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .rowText()
            .accessibilityLabel("\(phase.name) actions")
        }
    }
}

/// The Spending Goals: one-off or repeating spending on top of the Spending Phases.
private struct SpendingGoalsCard: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let plan = workspace.plan
        let firstSpendingAge = plan.spendingAges?.lowerBound
        Card {
            CardTitle(title: "Goals",
                      subtitle: "On top of the phases. After tax, in today's dollars.")
            if !plan.spendingGoals.isEmpty {
                WideRows {
                    Rectangle().fill(Theme.line2).frame(height: 1)
                    ForEach(plan.spendingGoals.indices, id: \.self) { i in
                        if let row = workspace.spendingGoal(at: i) {
                            GoalRow(goal: row, firstSpendingAge: firstSpendingAge) { workspace.plan.spendingGoals.remove(at: i) }
                                .padding(.vertical, 6)
                            Rectangle().fill(Theme.line).frame(height: 1)
                        }
                    }
                }
                .padding(.bottom, 12)
            }
            Button("Add goal") {
                let age = firstSpendingAge ?? 65
                workspace.plan.spendingGoals.append(
                    SpendingGoal(name: "Travel", amount: 10_000, fromAge: age, toAge: age + 9, everyYears: 1))
            }
            .buttonStyle(OutlineButtonStyle())
        }
    }
}

private struct GoalRow: View {
    @Environment(Workspace.self) private var workspace
    @Binding var goal: SpendingGoal
    /// The Reference Spouse's age in the first spending year; goals before it are left out.
    let firstSpendingAge: Int?
    let remove: () -> Void

    /// 0 is once, 1 is every year, 2 is every few years.
    private var frequency: Binding<Int> {
        Binding(get: {
            switch goal.everyYears {
            case nil: 0
            case 1?: 1
            default: 2
            }
        }, set: { choice in
            switch choice {
            case 0:
                goal.everyYears = nil
                goal.toRetirement = nil
                goal.toAge = goal.fromAge
            default:
                if goal.everyYears == nil { goal.toAge = max(goal.toAge, goal.fromAge + 9) }
                goal.everyYears = choice == 1 ? 1 : max(2, goal.everyYears ?? 2)
            }
        })
    }

    private var every: Binding<Int> {
        Binding(get: { goal.everyYears ?? 2 }, set: { goal.everyYears = $0 })
    }

    /// Name with its caption, ages as "60 to 75", how often, amount and remove on one line.
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                TextField("Name", text: $goal.name).fieldBox(width: 120)
                if let times { Text(times).font(.system(size: 12)).foregroundStyle(Theme.ink3) }
                if let first = firstSpendingAge, goal.ages.contains(where: { $0 < first }) {
                    Text("Years before retirement at \(first) aren't counted.")
                        .font(.system(size: 12)).foregroundStyle(CheckInFormat.bad)
                }
            }
            .frame(width: 120, alignment: .leading)
            HStack(alignment: .top, spacing: 6) {
                LinkedAgeField(label: "\(goal.name) from age", age: $goal.fromAge, link: $goal.fromRetirement,
                               range: 40...110,
                               caption: workspace.plan.linkedAgeCaption(of: workspace.plan.referenceSpouse,
                                                                        at: goal.fromRetirement))
                if goal.everyYears != nil {
                    Text(goal.toRetirement == nil ? "to" : "until").foregroundStyle(Theme.ink3).rowText()
                        .frame(width: RowWidth.ageRangeWord)
                    LinkedAgeField(label: "\(goal.name) to age", age: $goal.toAge, link: $goal.toRetirement,
                                   range: goal.fromAge...max(goal.fromAge, 110),
                                   caption: workspace.plan.linkedAgeCaption(of: workspace.plan.referenceSpouse,
                                                                            at: goal.toRetirement, until: true))
                }
            }
            // The end age keeps its place for a goal that lands once.
            .frame(width: RowWidth.ageRange, alignment: .leading)
            HStack(spacing: 6) {
                QuietMenu(label: "\(goal.name) how often",
                          options: [(0, "Once"), (1, "Every year"), (2, "Every N years…")], selection: frequency)
                if let n = goal.everyYears, n > 1 {
                    NumberStepper(label: "\(goal.name) every how many years", value: every, range: 2...30)
                    Text("years").foregroundStyle(Theme.ink3).fixedSize()
                }
            }
            .frame(width: RowWidth.frequency, alignment: .leading)
            MoneyField(label: "\(goal.name) after-tax amount", value: $goal.amount, width: 100)
            Spacer(minLength: 0)
            RemoveButton(label: "Remove \(goal.name)", action: remove).rowText()
        }
    }

    /// How often an "Every N years" goal lands, such as "3 times". Nil for the others: their row says it all.
    private var times: String? {
        guard let every = goal.everyYears, every > 1 else { return nil }
        let count = goal.ages.count
        return count == 1 ? "Once" : "\(count) times"
    }
}

/// The Legacy Target and whether the after-tax estate meets it.
private struct LegacyCard: View {
    @Environment(Workspace.self) private var workspace

    private var target: Binding<Double> {
        Binding(get: { workspace.plan.legacyTarget ?? 0 },
                set: { workspace.plan.legacyTarget = $0 > 0 ? $0 : nil })
    }

    var body: some View {
        let projection = workspace.projection
        let endAge = projection.years.last?.ages.first ?? workspace.plan.spouses.first?.planEndAge ?? 95
        Card {
            CardTitle(title: "Legacy",
                      subtitle: "The target is in today's dollars. Probate fees are not taken off.")
            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 10) {
                GridRow {
                    Text("After-tax estate target")
                    MoneyField(label: "Legacy Target", value: target, width: 140)
                }
                GridRow {
                    Text("Projected at \(endAge), after tax")
                    HStack(spacing: 10) {
                        Text(Money.full(projection.afterTaxEstate)).monospacedDigit()
                        if let met = projection.legacyTargetMet {
                            Label(met ? "Met" : "Missed", systemImage: met ? "checkmark" : "xmark")
                                .foregroundStyle(met ? CheckInFormat.good : CheckInFormat.bad)
                                .font(.system(size: 13, weight: .medium))
                        }
                    }
                }
                if projection.estateTax > 0 {
                    GridRow {
                        Text("Tax on the final return").foregroundStyle(Theme.ink2)
                        Text(Money.full(projection.estateTax)).monospacedDigit().foregroundStyle(Theme.ink2)
                    }
                }
            }
            .font(.system(size: 13.5))
        }
    }
}
