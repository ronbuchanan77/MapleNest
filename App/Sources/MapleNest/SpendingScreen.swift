import MapleNestEngine
import SwiftUI

/// Your plan > Spending and goals: the Spending Phases, the One-time Events, the Spending Goals and
/// the Legacy Target. Where the money lands is a result, so it lives on Cash flow (UX review B6).
struct SpendingScreen: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ScreenTitle(
                title: "Spending and goals",
                lead: "Spending phases are after tax, in today's dollars, keyed to the age \(workspace.plan.referenceSpouse.name) reaches each year. Goals and one-time events sit on top."
            )
            SpendingPhasesCard()
            OneTimeEventsCard()
            SpendingGoalsCard()
            LegacyCard()
        }
    }
}

private struct OneTimeEventsCard: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        @Bindable var workspace = workspace
        let events = workspace.plan.oneTimeEvents
        Card {
            CardTitle(title: "One-time Events",
                      subtitle: "Dated lump sums into or out of the Household. Pin one to an Account, or let MapleNest place it within Contribution Room. The chart below shows where each one lands.")
            if events.isEmpty {
                Text("Nothing yet.").foregroundStyle(Theme.ink3).padding(.bottom, 10)
            } else {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 0) {
                    GridRow {
                        header("Name")
                        header("Date")
                        header("In or out")
                        header("Amount")
                        header("Account")
                        Text("")
                    }
                    .padding(.vertical, 8)
                    Rectangle().fill(Theme.line2).frame(height: 1).gridCellUnsizedAxes(.horizontal)
                    ForEach(events.indices, id: \.self) { i in
                        if let row = workspace.oneTimeEvent(at: i) {
                            EventRow(event: row) { workspace.plan.oneTimeEvents.remove(at: i) }
                                .padding(.vertical, 6)
                            Rectangle().fill(Theme.line).frame(height: 1).gridCellUnsizedAxes(.horizontal)
                        }
                    }
                }
                .padding(.bottom, 12)
            }
            Button("Add one-time event") {
                workspace.plan.oneTimeEvents.append(OneTimeEvent(
                    name: "Inheritance", date: CalendarDate(workspace.plan.startYear + 5, 1, 1),
                    amount: 50_000, direction: .moneyIn))
            }
            .buttonStyle(OutlineButtonStyle())
        }
    }

    private func header(_ text: String) -> some View {
        Text(text).fontWeight(.medium).foregroundStyle(Theme.ink2).font(.system(size: 13.5))
    }
}

private struct EventRow: View {
    @Environment(Workspace.self) private var workspace
    @Binding var event: OneTimeEvent
    let remove: () -> Void

    var body: some View {
        GridRow {
            TextField("Name", text: $event.name).fieldBox(width: 220)
            HStack(spacing: 6) {
                RetirementPicker(label: "\(event.name) date set by", fixed: "On a date…", link: $event.dateRetirement)
                if event.dateRetirement == nil {
                    DateField(label: "\(event.name) date", date: $event.date)
                } else {
                    Text(CalendarDates.toDate(event.date).formatted(date: .abbreviated, time: .omitted))
                }
            }
            QuietMenu(label: "\(event.name) money in or out",
                      options: [(OneTimeEvent.Direction.moneyIn, "Money in"), (.moneyOut, "Money out")],
                      selection: $event.direction)
            MoneyField(label: "\(event.name) amount", value: $event.amount, width: 130)
            QuietMenu(label: "\(event.name) account",
                      options: [(String?.none, "Placed by MapleNest")]
                          + workspace.plan.accounts.map {
                              (Optional($0.name), "\($0.name) (\($0.owner), \($0.type.rawValue))")
                          },
                      selection: $event.account, width: 260)
            RemoveButton(label: "Remove \(event.name)", action: remove)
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
                      subtitle: "After tax, in today's dollars, keyed to the age \(reference) reaches each year (both ages included). Add as many as you like.")
            ForEach(plan.spendingPhaseIssues.indices, id: \.self) { i in
                Label(plan.spendingPhaseIssues[i].description, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(CheckInFormat.bad)
                    .font(.system(size: 13))
                    .padding(.bottom, 6)
            }
            if plan.spendingPhases.isEmpty {
                Text("No spending phases yet, so the plan has nothing to fund.").foregroundStyle(Theme.ink3).padding(.bottom, 10)
            } else {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 0) {
                    GridRow {
                        header("Phase")
                        header("\(reference)'s age")
                        header("After tax a year")
                        header("Funded")
                        Text("")
                    }
                    .padding(.vertical, 8)
                    Rectangle().fill(Theme.line2).frame(height: 1).gridCellUnsizedAxes(.horizontal)
                    ForEach(plan.spendingPhases.indices, id: \.self) { i in
                        if let row = workspace.spendingPhase(at: i) {
                            PhaseRow(phase: row, status: PhaseStatus(phase: plan.spendingPhases[i], projection: projection),
                                     split: { split(at: i) }, remove: { workspace.plan.spendingPhases.remove(at: i) })
                                .padding(.vertical, 6)
                            Rectangle().fill(Theme.line).frame(height: 1).gridCellUnsizedAxes(.horizontal)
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

    private func header(_ text: String) -> some View {
        Text(text).fontWeight(.medium).foregroundStyle(Theme.ink2).font(.system(size: 13.5))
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

    var body: some View {
        GridRow {
            TextField("Name", text: $phase.name).fieldBox(width: 160)
            HStack(spacing: 8) {
                LinkedAgeField(label: "\(phase.name) from age", age: $phase.fromAge, link: $phase.fromRetirement,
                               range: 40...110,
                               caption: workspace.plan.linkedAgeCaption(of: workspace.plan.referenceSpouse,
                                                                        at: phase.fromRetirement))
                HStack(spacing: 6) {
                    Text(phase.toRetirement == nil ? "to" : "until").foregroundStyle(Theme.ink3).fixedSize()
                    LinkedAgeField(label: "\(phase.name) to age", age: $phase.toAge, link: $phase.toRetirement,
                                   range: phase.fromAge...max(phase.fromAge, 110),
                                   caption: workspace.plan.linkedAgeCaption(of: workspace.plan.referenceSpouse,
                                                                            at: phase.toRetirement, until: true))
                }
            }
            MoneyField(label: "\(phase.name) after-tax target a year", value: $phase.yearlyTarget, width: 130)
            if status.yearsShort == 0 {
                Label("Fully funded", systemImage: "checkmark").foregroundStyle(CheckInFormat.good).font(.system(size: 13))
            } else {
                Text("Short in \(status.yearsShort) yr, up to \(Money.full(status.largestShortfall))")
                    .foregroundStyle(CheckInFormat.bad).font(.system(size: 13)).monospacedDigit()
            }
            HStack(spacing: 2) {
                Button("Split", action: split).buttonStyle(.plain).foregroundStyle(Theme.ink2)
                    .disabled(phase.toAge <= phase.fromAge)
                RemoveButton(label: "Remove \(phase.name)", action: remove)
            }
        }
    }
}

/// The Spending Goals: one-off or repeating spending on top of the Spending Phases.
private struct SpendingGoalsCard: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let plan = workspace.plan
        let reference = plan.referenceSpouse.name
        let firstSpendingAge = plan.spendingAges?.lowerBound
        Card {
            CardTitle(title: "Goals",
                      subtitle: "Recurring or one-off spending on top of the phases, after tax, in today's dollars, keyed to the age \(reference) reaches each year.")
            if plan.spendingGoals.isEmpty {
                Text("Nothing yet.").foregroundStyle(Theme.ink3).padding(.bottom, 10)
            } else {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 0) {
                    GridRow {
                        header("Goal")
                        header("\(reference)'s age")
                        header("How often")
                        header("After tax")
                        Text("")
                    }
                    .padding(.vertical, 8)
                    Rectangle().fill(Theme.line2).frame(height: 1).gridCellUnsizedAxes(.horizontal)
                    ForEach(plan.spendingGoals.indices, id: \.self) { i in
                        if let row = workspace.spendingGoal(at: i) {
                            GoalRow(goal: row, firstSpendingAge: firstSpendingAge) { workspace.plan.spendingGoals.remove(at: i) }
                                .padding(.vertical, 6)
                            Rectangle().fill(Theme.line).frame(height: 1).gridCellUnsizedAxes(.horizontal)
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

    private func header(_ text: String) -> some View {
        Text(text).fontWeight(.medium).foregroundStyle(Theme.ink2).font(.system(size: 13.5))
    }
}

private struct GoalRow: View {
    @Environment(Workspace.self) private var workspace
    @Binding var goal: SpendingGoal
    /// The Reference Spouse's age in the first spending year; goals before it are left out.
    let firstSpendingAge: Int?
    let remove: () -> Void

    private var repeats: Binding<Bool> {
        Binding(get: { goal.everyYears != nil }, set: { on in
            if on {
                goal.everyYears = goal.everyYears ?? 1
                goal.toAge = max(goal.toAge, goal.fromAge + 9)
            } else {
                goal.everyYears = nil
                goal.toRetirement = nil
                goal.toAge = goal.fromAge
            }
        })
    }

    private var every: Binding<Int> {
        Binding(get: { goal.everyYears ?? 1 }, set: { goal.everyYears = $0 })
    }

    var body: some View {
        GridRow {
            VStack(alignment: .leading, spacing: 3) {
                TextField("Name", text: $goal.name).fieldBox(width: 140)
                Text(summary).font(.system(size: 12)).foregroundStyle(Theme.ink3)
                if let first = firstSpendingAge, goal.ages.contains(where: { $0 < first }) {
                    Text("Before retirement at \(first) it is left out; add a one-time event instead.")
                        .font(.system(size: 12)).foregroundStyle(CheckInFormat.bad)
                }
            }
            HStack(spacing: 8) {
                LinkedAgeField(label: "\(goal.name) from age", age: $goal.fromAge, link: $goal.fromRetirement,
                               range: 40...110,
                               caption: workspace.plan.linkedAgeCaption(of: workspace.plan.referenceSpouse,
                                                                        at: goal.fromRetirement))
                if goal.everyYears != nil {
                    HStack(spacing: 6) {
                        Text(goal.toRetirement == nil ? "to" : "until").foregroundStyle(Theme.ink3).fixedSize()
                        LinkedAgeField(label: "\(goal.name) to age", age: $goal.toAge, link: $goal.toRetirement,
                                       range: goal.fromAge...max(goal.fromAge, 110),
                                       caption: workspace.plan.linkedAgeCaption(of: workspace.plan.referenceSpouse,
                                                                                at: goal.toRetirement, until: true))
                    }
                }
            }
            HStack(spacing: 6) {
                QuietMenu(label: "\(goal.name) how often",
                          options: [(false, "Once"), (true, "Repeats")], selection: repeats)
                if goal.everyYears != nil {
                    Text("every").foregroundStyle(Theme.ink3).fixedSize()
                    NumberStepper(label: "\(goal.name) every how many years", value: every, range: 1...30)
                    Text(goal.everyYears == 1 ? "year" : "years").foregroundStyle(Theme.ink3).fixedSize()
                }
            }
            MoneyField(label: "\(goal.name) after-tax amount", value: $goal.amount, width: 100)
            RemoveButton(label: "Remove \(goal.name)", action: remove)
        }
    }

    /// "Every 8 years from 62", "Ages 60 to 75" or "At 66", as in the prototype.
    private var summary: String {
        guard let every = goal.everyYears else { return "At \(goal.fromAge)" }
        let ages = goal.ages
        let landing = ages.count == 1 ? "once, at \(goal.fromAge)" : "\(ages.count) times"
        if every == 1 { return "Ages \(goal.fromAge) to \(goal.toAge), \(landing)" }
        return "Every \(every) years from \(goal.fromAge), \(landing)"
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
                      subtitle: "The after-tax estate to leave at the end of the plan, in today's dollars. Registered money left is taxed on the final return; leave it at $0 for no target.")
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
            .padding(.bottom, 4)
            Text("In the dollars chosen above. Before Cost Base is entered, non-registered money passes on untaxed; probate is not taken off.")
                .font(.system(size: 12)).foregroundStyle(Theme.ink3).padding(.top, 6)
        }
    }
}
