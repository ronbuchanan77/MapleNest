import MapleNestEngine
import SwiftUI

/// Your plan > People: each Spouse's name, birth date and retirement.
struct PeopleScreen: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ScreenTitle(title: "People", lead: "Who the plan is for: names, birth dates and when each person retires.")
            HStack(alignment: .top, spacing: 14) {
                ForEach(workspace.plan.spouses.indices, id: \.self) { SpouseCard(index: $0) }
                if workspace.plan.spouses.count == 1 {
                    Button("Add spouse") { workspace.addSpouse() }
                        .buttonStyle(OutlineButtonStyle())
                }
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
                    HStack(spacing: 6) {
                        NumberStepper(label: "\(spouse.name)'s retirement age, years", value: Binding(
                            get: { spouse.retirementAge.years },
                            set: { years in
                                let person = binding.wrappedValue
                                binding.wrappedValue.retirementDate =
                                    person.retirementDate(atAge: years, inMonth: person.retirementDate.month)
                            }), range: 30...90, unit: "yr")
                        QuietMenu(label: "\(spouse.name)'s retirement month",
                                  options: (1...12).map { ($0, monthNames[$0 - 1]) }, selection: Binding(
                            get: { spouse.retirementDate.month },
                            set: { month in
                                let person = binding.wrappedValue
                                binding.wrappedValue.retirementDate =
                                    person.retirementDate(atAge: person.retirementAge.years, inMonth: month)
                            }))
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


extension Spouse {
    /// The Spouse's exact age on a date, for display.
    func age(on date: CalendarDate) -> Int {
        let had = (date.month, date.day) >= (birthDate.month, birthDate.day)
        return date.year - birthDate.year - (had ? 0 : 1)
    }

    func age(on date: Date) -> Int { age(on: CalendarDates.fromDate(date)) }
}
