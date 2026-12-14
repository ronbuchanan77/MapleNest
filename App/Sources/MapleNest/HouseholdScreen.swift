import MapleNestEngine
import SwiftUI

/// Your plan > Household and accounts: the Spouses, the plan-wide rates, the Accounts read from
/// InvestmentTracker with their Expected Returns and room, Contribution Room, the Recurring
/// Contributions, the Allocation Order and the Home and Mortgage. Every change is
/// saved to the plan file straight away.
struct HouseholdScreen: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom, spacing: 16) {
                ScreenTitle(
                    title: "Household and accounts",
                    lead: "Accounts come from InvestmentTracker. Map each one to an owner and account type once; new accounts get flagged."
                )
                Spacer()
                Button("Refresh from InvestmentTracker") { workspace.refreshTracker() }
                    .buttonStyle(OutlineButtonStyle())
            }
            HStack(alignment: .top, spacing: 14) {
                ForEach(workspace.plan.spouses.indices, id: \.self) { SpouseCard(index: $0) }
                if workspace.plan.spouses.count == 1 {
                    Button("Add spouse") { workspace.addSpouse() }
                        .buttonStyle(OutlineButtonStyle())
                }
                AssumptionsCard()
            }
            RoomReminder()
            InvestmentAccountsCard()
            PropertyCard()
            ContributionRoomCard()
            UnplacedSavingsNotice()
            HStack(alignment: .top, spacing: 14) {
                ContributionsCard()
                AllocationOrderCard().frame(maxWidth: 420)
            }
        }
    }
}

private let monthNames = ["January", "February", "March", "April", "May", "June",
                          "July", "August", "September", "October", "November", "December"]

private struct SpouseCard: View {
    @Environment(Workspace.self) private var workspace
    let index: Int
    @State private var confirmingRemoval = false

    var body: some View {
        // The card can outlive its Spouse for a moment after "Remove spouse".
        if workspace.plan.spouses.indices.contains(index) { card }
    }

    private var card: some View {
        let spouse = workspace.plan.spouses[index]
        let binding = Binding<Spouse>(
            get: { workspace.plan.spouses.indices.contains(index) ? workspace.plan.spouses[index] : spouse },
            set: { if workspace.plan.spouses.indices.contains(index) { workspace.plan.spouses[index] = $0 } })
        return Card {
            CardTitle(title: spouse.name, subtitle: "Age \(spouse.age(on: .now)) today")
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                GridRow {
                    Text("Name")
                    NameField(name: spouse.name) { workspace.renameSpouse(spouse.name, to: $0) }
                        .gridColumnAlignment(.trailing)
                }
                GridRow {
                    Text("Born")
                    DateField(label: "\(spouse.name)'s birth date", date: Binding(
                        get: { spouse.birthDate },
                        set: { binding.wrappedValue.changeBirthDate(to: $0) }))
                }
                GridRow {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Retires at")
                        Text("on \(CalendarDates.toDate(spouse.retirementDate).formatted(date: .abbreviated, time: .omitted))")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.ink3)
                    }
                    VStack(alignment: .trailing, spacing: 6) {
                        NumberStepper(label: "\(spouse.name)'s retirement age, years", value: Binding(
                            get: { spouse.retirementAge.years },
                            set: { years in
                                let person = binding.wrappedValue
                                binding.wrappedValue.retirementDate =
                                    person.retirementDate(atAge: years, inMonth: person.retirementDate.month)
                            }), range: 30...90, unit: "yr")
                        Picker("\(spouse.name)'s retirement month", selection: Binding(
                            get: { spouse.retirementDate.month },
                            set: { month in
                                let person = binding.wrappedValue
                                binding.wrappedValue.retirementDate =
                                    person.retirementDate(atAge: person.retirementAge.years, inMonth: month)
                            })) {
                            ForEach(1...12, id: \.self) { Text(monthNames[$0 - 1]).tag($0) }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }
                }
                GridRow {
                    Text("Plan ends at")
                    NumberStepper(label: "\(spouse.name)'s Plan End Age",
                                  value: binding.planEndAge, range: 80...110)
                }
            }
            if index > 0 {
                Button("Remove spouse") { confirmingRemoval = true }
                    .buttonStyle(OutlineButtonStyle())
                    .padding(.top, 10)
                    .confirmationDialog("Remove \(spouse.name) from the plan?", isPresented: $confirmingRemoval) {
                        Button("Remove \(spouse.name)", role: .destructive) { workspace.removeSpouse() }
                    } message: {
                        Text("Their Accounts and savings move to \(workspace.plan.referenceSpouse.name), Spousal RRSPs become RRSPs, and their dates, benefits and Contribution Room are deleted. This applies to every Scenario.")
                    }
            }
        }
    }
}

/// A Spouse's name, applied on Return or when the field loses focus. A name that is refused (blank,
/// or the other Spouse's) goes back to what it was.
private struct NameField: View {
    let name: String
    /// Returns whether the name was accepted.
    let rename: (String) -> Bool
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("Name", text: $draft)
            .fieldBox(width: 140)
            .focused($focused)
            .onSubmit(commit)
            .onChange(of: focused) { if !focused { commit() } }
            .onChange(of: name, initial: true) { draft = name }
            .onDisappear(perform: commit)
    }

    private func commit() {
        guard draft != name else { return }
        if !rename(draft) { draft = name }
    }
}

private struct AssumptionsCard: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        @Bindable var workspace = workspace
        Card {
            CardTitle(title: "Assumptions", subtitle: "Change these any time")
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                GridRow {
                    Text("Inflation")
                    PercentField(label: "Inflation Rate", value: $workspace.plan.inflationRate)
                        .gridColumnAlignment(.trailing)
                }
                GridRow {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Default return")
                        Text("for Accounts set to default")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.ink3)
                    }
                    PercentField(label: "Default return", value: $workspace.plan.defaultReturn)
                }
                GridRow {
                    Text("Province")
                    Text("Ontario").foregroundStyle(Theme.ink2)
                }
            }
        }
    }
}

/// One Account's Expected Return: its own rate, or the plan-wide default.
struct ExpectedReturnField: View {
    @Environment(Workspace.self) private var workspace
    let accountIndex: Int

    var body: some View {
        @Bindable var workspace = workspace
        if workspace.plan.accounts.indices.contains(accountIndex) {
            let account = workspace.plan.accounts[accountIndex]
            HStack(spacing: 8) {
                if account.usesDefaultReturn {
                    Text(account.expectedReturn.formatted(.percent.precision(.fractionLength(0...2))))
                        .foregroundStyle(Theme.ink2)
                } else {
                    PercentField(label: "\(account.name) Expected Return",
                                 value: $workspace.plan.accounts[accountIndex].expectedReturn)
                }
                Toggle("Default", isOn: Binding(
                    get: { account.usesDefaultReturn },
                    set: { workspace.plan.setUsesDefaultReturn($0, forAccountAt: accountIndex) }
                ))
                .toggleStyle(.checkbox)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.ink2)
                .help("Follow the plan-wide default return")
            }
        }
    }
}

/// What you keep saving: the Recurring Contributions.
private struct ContributionsCard: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        @Bindable var workspace = workspace
        let contributions = workspace.plan.recurringContributions
        Card {
            CardTitle(title: "What you keep saving",
                      subtitle: "Household savings, each over its own dates. Add or split entries to save different amounts at different times. MapleNest places them within Contribution Room, in the order on the right.")
            if contributions.isEmpty {
                Text("Nothing yet.").foregroundStyle(Theme.ink3).padding(.bottom, 10)
            } else {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 0) {
                    GridRow {
                        header("Name")
                        header("Amount")
                        header("Every")
                        header("Yearly increase")
                        header("When")
                        Text("")
                    }
                    .padding(.vertical, 8)
                    Rectangle().fill(Theme.line2).frame(height: 1).gridCellUnsizedAxes(.horizontal)
                    ForEach(contributions.indices, id: \.self) { i in
                        if let row = workspace.contribution(at: i) {
                            ContributionRow(contribution: row, split: { workspace.plan.splitContribution(at: i) },
                                            remove: { workspace.plan.recurringContributions.remove(at: i) })
                                .padding(.vertical, 6)
                            Rectangle().fill(Theme.line).frame(height: 1).gridCellUnsizedAxes(.horizontal)
                        }
                    }
                }
                .padding(.bottom, 12)
            }
            Button("Add contribution") {
                workspace.plan.recurringContributions.append(RecurringContribution(
                    name: "Savings", amount: 500, frequency: .monthly,
                    spouse: workspace.plan.referenceSpouse.name))
            }
            .buttonStyle(OutlineButtonStyle())
        }
    }

    private func header(_ text: String) -> some View {
        Text(text).fontWeight(.medium).foregroundStyle(Theme.ink2).font(.system(size: 13.5))
    }
}

private struct ContributionRow: View {
    @Environment(Workspace.self) private var workspace
    @Binding var contribution: RecurringContribution
    let split: () -> Void
    let remove: () -> Void

    var body: some View {
        GridRow {
            TextField("Name", text: $contribution.name).fieldBox(width: 160)
            MoneyField(label: "\(contribution.name) amount", value: $contribution.amount)
            Segmented(options: [(RecurringContribution.Frequency.monthly, "Month"), (.yearly, "Year")],
                      selection: $contribution.frequency, label: "How often")
            PercentField(label: "\(contribution.name) yearly increase", value: $contribution.yearlyIncrease)
            VStack(alignment: .leading, spacing: 6) {
                startField
                endField
            }
            HStack(spacing: 2) {
                Button("Split", action: split).buttonStyle(.plain).foregroundStyle(Theme.ink2)
                    .disabled((workspace.plan.savingYears(of: contribution)?.count ?? 0) < 2)
                RemoveButton(label: "Remove \(contribution.name)", action: remove)
            }
        }
    }

    private enum Start: Hashable {
        case now, date
        case retires(String)
    }

    private var startField: some View {
        HStack(spacing: 6) {
            Text("from").foregroundStyle(Theme.ink3)
            Picker("\(contribution.name) start set by", selection: startChoice) {
                Text("Now").tag(Start.now)
                Text("On").tag(Start.date)
                ForEach(workspace.plan.spouses.map(\.name), id: \.self) {
                    Text("\($0) retires").tag(Start.retires($0))
                }
            }
            .labelsHidden()
            .fixedSize()
            .accessibilityLabel("\(contribution.name) start set by")
            if let start = contribution.start {
                dateValue("\(contribution.name) start date",
                          Binding(get: { start }, set: { contribution.start = $0 }),
                          linked: contribution.startRetirement != nil)
            }
        }
    }

    /// "X retires" also makes X the Spouse saving it; with no end of its own, that is when it stops.
    private var endField: some View {
        HStack(spacing: 6) {
            Text("until").foregroundStyle(Theme.ink3)
            RetirementPicker(label: "\(contribution.name) end set by", fixed: "Date", link: endChoice)
            if let end = contribution.end {
                dateValue("\(contribution.name) end date",
                          Binding(get: { end }, set: { contribution.end = $0 }),
                          linked: contribution.endRetirement != nil)
            }
        }
    }

    @ViewBuilder
    private func dateValue(_ label: String, _ date: Binding<CalendarDate>, linked: Bool) -> some View {
        if linked {
            Text(CalendarDates.toDate(date.wrappedValue).formatted(date: .abbreviated, time: .omitted))
        } else {
            DateField(label: label, date: date)
        }
    }

    private var startChoice: Binding<Start> {
        Binding {
            if let link = contribution.startRetirement { return .retires(link.spouse) }
            return contribution.start == nil ? .now : .date
        } set: { choice in
            var changed = contribution
            switch choice {
            case .now:
                changed.start = nil
                changed.startRetirement = nil
            case .date:
                changed.start = changed.start ?? CalendarDate(workspace.plan.startYear + 1, 1, 1)
                changed.startRetirement = nil
            case let .retires(name):
                changed.startRetirement = RetirementLink(spouse: name)
            }
            contribution = changed
        }
    }

    private var endChoice: Binding<RetirementLink?> {
        Binding {
            contribution.endRetirement
                ?? (contribution.end == nil ? RetirementLink(spouse: contribution.spouse) : nil)
        } set: { link in
            var changed = contribution
            if let link {
                changed.spouse = link.spouse
                changed.end = nil
                changed.endRetirement = nil
            } else {
                changed.end = changed.end ?? workspace.plan.spouse(named: changed.spouse)?.retirementDate
                changed.endRetirement = nil
            }
            contribution = changed
        }
    }
}

extension Spouse {
    /// The Spouse's exact age on a date, for display.
    func age(on date: CalendarDate) -> Int {
        let had = (date.month, date.day) >= (birthDate.month, birthDate.day)
        return date.year - birthDate.year - (had ? 0 : 1)
    }

    func age(on date: Date) -> Int { age(on: CalendarDates.fromDate(date)) }
}
