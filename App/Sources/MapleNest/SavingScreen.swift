import MapleNestEngine
import SwiftUI

/// Your plan > Saving: Contribution Room, what you keep saving, one-time deposits, and where the savings go.
struct SavingScreen: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ScreenTitle(title: "Saving",
                        lead: "How much room you have in registered accounts, what you keep saving, one-time deposits, and where the savings go.")
            RoomReminder()
            ContributionRoomCard()
            UnplacedSavingsNotice()
            ContributionsCard()
            OneTimeDepositsCard()
            AllocationOrderCard()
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
                      subtitle: "Household savings, each over its own dates. Add or split entries to save different amounts at different times. MapleNest places them within Contribution Room, in the order set under “Where savings go”.")
            if contributions.isEmpty {
                Text("Nothing yet.").foregroundStyle(Theme.ink3).padding(.bottom, 10)
            } else {
                WideRows {
                    Rectangle().fill(Theme.line2).frame(height: 1)
                    ForEach(contributions.indices, id: \.self) { i in
                        if let row = workspace.contribution(at: i) {
                            ContributionRow(contribution: row, split: { workspace.plan.splitContribution(at: i) },
                                            remove: { workspace.plan.recurringContributions.remove(at: i) })
                                .padding(.vertical, 8)
                            Rectangle().fill(Theme.line).frame(height: 1)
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
}

/// One saving entry on one line: name, amount, yearly increase, dates and a ⋯ menu.
private struct ContributionRow: View {
    @Environment(Workspace.self) private var workspace
    @Binding var contribution: RecurringContribution
    let split: () -> Void
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            TextField("Name", text: $contribution.name)
                .fieldBox()
                .frame(minWidth: 100, maxWidth: .infinity)
            MoneyField(label: "\(contribution.name) amount", value: $contribution.amount, width: 96)
            QuietMenu(label: "\(contribution.name) how often",
                      options: [(RecurringContribution.Frequency.monthly, "a month"), (.yearly, "a year")],
                      selection: $contribution.frequency, width: 88)
            Text("rises").foregroundStyle(Theme.ink3).fixedSize()
            PercentField(label: "\(contribution.name) yearly increase", value: $contribution.yearlyIncrease)
            Text("/yr").foregroundStyle(Theme.ink3).fixedSize()
            startField
            endField
            Menu {
                Button("Split", action: split)
                    .disabled((workspace.plan.savingYears(of: contribution)?.count ?? 0) < 2)
                Button("Remove", role: .destructive, action: remove)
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
            .accessibilityLabel("More for \(contribution.name)")
        }
        .font(.system(size: 13.5))
    }

    private enum Start: Hashable {
        case now, date
        case retires(String)
    }

    private var startField: some View {
        HStack(spacing: 6) {
            Text("From").foregroundStyle(Theme.ink3).fixedSize()
            QuietMenu(label: "\(contribution.name) start set by",
                      options: [(Start.now, "Now"), (Start.date, "On a date…")]
                          + workspace.plan.spouses.map(\.name).map { (Start.retires($0), "When \($0) retires") },
                      selection: startChoice, width: linkedDateMenu(hasDate: contribution.start != nil))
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
            Text("to").foregroundStyle(Theme.ink3).fixedSize()
            RetirementPicker(label: "\(contribution.name) end set by", fixed: "On a date…", link: endChoice,
                             width: linkedDateMenu(hasDate: contribution.end != nil))
            if let end = contribution.end {
                dateValue("\(contribution.name) end date",
                          Binding(get: { end }, set: { contribution.end = $0 }),
                          linked: contribution.endRetirement != nil)
            }
        }
    }

    /// The menu gives up room for the date when there is one, so the two together stay one width.
    private func linkedDateMenu(hasDate: Bool) -> CGFloat {
        hasDate ? RowWidth.linkedDate - 6 - RowWidth.date : RowWidth.linkedDate
    }

    private func dateValue(_ label: String, _ date: Binding<CalendarDate>, linked: Bool) -> some View {
        Group {
            if linked {
                Text(CalendarDates.toDate(date.wrappedValue).formatted(date: .abbreviated, time: .omitted)).lineLimit(1)
            } else {
                DateField(label: label, date: date)
            }
        }
        .frame(width: RowWidth.date, alignment: .leading)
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
