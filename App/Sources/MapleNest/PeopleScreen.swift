import MapleNestEngine
import SwiftUI

/// Your plan > People: each Spouse's name, birth date and retirement.
struct PeopleScreen: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ScreenTitle(title: "People", lead: "Who the plan is for: names, birth dates and when each person retires.")
            HStack(alignment: .top, spacing: 14) {
                ForEach(workspace.plan.spouses.indices, id: \.self) {
                    SpouseCard(index: $0).frame(maxHeight: .infinity, alignment: .top)
                }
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
            titleRow(spouse)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                GridRow {
                    Text("Name")
                    NameField(name: spouse.name) { workspace.renameSpouse(spouse.name, to: $0) }
                }
                GridRow {
                    Text("Born")
                    VStack(alignment: .leading, spacing: 2) {
                        DateField(label: "\(spouse.name)'s birth date", date: Binding(
                            get: { spouse.birthDate },
                            set: { binding.wrappedValue.changeBirthDate(to: $0) }))
                        caption(Self.longDate(spouse.birthDate))
                    }
                }
                GridRow {
                    Text("Retires at")
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            NumberStepper(label: "\(spouse.name)'s retirement age, years", value: Binding(
                                get: { spouse.retirementAge.years },
                                set: { years in
                                    let person = binding.wrappedValue
                                    binding.wrappedValue.retirementDate =
                                        person.retirementDate(atAge: years, inMonth: person.retirementDate.month)
                                }), range: 30...90)
                            Text("in").foregroundStyle(Theme.ink3)
                            QuietMenu(label: "\(spouse.name)'s retirement month",
                                      options: (1...12).map { ($0, monthNames[$0 - 1]) }, selection: Binding(
                                get: { spouse.retirementDate.month },
                                set: { month in
                                    let person = binding.wrappedValue
                                    binding.wrappedValue.retirementDate =
                                        person.retirementDate(atAge: person.retirementAge.years, inMonth: month)
                                }))
                        }
                        caption(Self.longDate(spouse.retirementDate))
                    }
                }
                GridRow {
                    Text("Plan ends at")
                    NumberStepper(label: "\(spouse.name)'s Plan End Age",
                                  value: binding.planEndAge, range: 80...110)
                }
            }
        }
    }

    /// The Spouse's name and age, with Remove spouse in a ⋯ menu on the second Spouse's card.
    private func titleRow(_ spouse: Spouse) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text(spouse.name).font(.system(size: 14, weight: .semibold))
                Text("Age \(spouse.age(on: .now)) today")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.ink2)
            }
            Spacer(minLength: 8)
            if index > 0 {
                Menu {
                    Button("Remove spouse", role: .destructive) { confirmingRemoval = true }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.ink2)
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("More for \(spouse.name)")
                .confirmationDialog("Remove \(spouse.name) from the plan?", isPresented: $confirmingRemoval) {
                    Button("Remove \(spouse.name)", role: .destructive) { workspace.removeSpouse() }
                } message: {
                    Text("Their Accounts and savings move to \(workspace.plan.referenceSpouse.name), Spousal RRSPs become RRSPs, and their dates, benefits and Contribution Room are deleted. This applies to every Scenario.")
                }
            }
        }
        .frame(minHeight: 36)
        .padding(.bottom, 10)
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.system(size: 11.5)).foregroundStyle(Theme.ink3)
    }

    /// "March 15, 1972".
    private static func longDate(_ date: CalendarDate) -> String {
        CalendarDates.toDate(date).formatted(.dateTime.month(.wide).day().year())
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
