import MapleNestEngine
import SwiftUI

/// Saving > One-time deposits: the incoming One-time Events.
struct OneTimeDepositsCard: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        Card {
            CardTitle(title: "One-time deposits",
                      subtitle: "Lump sums coming in, such as an inheritance, before or after retirement. Pick an account for each, or let MapleNest place it within contribution room. Deposits on Cash flow shows where each one lands.")
            if workspace.plan.oneTimeEvents.contains(where: { $0.direction == .moneyIn }) {
                OneTimeEventRows(direction: .moneyIn)
            } else {
                Text("Nothing yet.").foregroundStyle(Theme.ink3).padding(.bottom, 10)
            }
            Button("Add one-time deposit") {
                workspace.plan.oneTimeEvents.append(OneTimeEvent(
                    name: "Inheritance", date: CalendarDate(workspace.plan.startYear + 5, 1, 1),
                    amount: 50_000, direction: .moneyIn))
            }
            .buttonStyle(OutlineButtonStyle())
        }
    }
}

/// Spending and goals: outgoing One-time Events a plan already has, so they never change the
/// Projection unseen. They can be edited or removed but not added; new spending is a Spending Goal.
struct OneTimeSpendingCard: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        if workspace.plan.oneTimeEvents.contains(where: { $0.direction == .moneyOut }) {
            Card {
                CardTitle(title: "One-time spending",
                          subtitle: "Lump sums going out that this plan already had. They still count, and you can change or remove them. Add new spending under Goals.")
                OneTimeEventRows(direction: .moneyOut)
            }
        }
    }
}

/// The One-time Events going one way, each on its own line.
private struct OneTimeEventRows: View {
    @Environment(Workspace.self) private var workspace
    let direction: OneTimeEvent.Direction

    var body: some View {
        let events = workspace.plan.oneTimeEvents
        WideRows {
            Rectangle().fill(Theme.line2).frame(height: 1)
            // Indices into the whole list, because the bindings and removal use them.
            ForEach(events.indices.filter { events[$0].direction == direction }, id: \.self) { i in
                if let row = workspace.oneTimeEvent(at: i) {
                    EventRow(event: row) { workspace.plan.oneTimeEvents.remove(at: i) }
                        .padding(.vertical, 6)
                    Rectangle().fill(Theme.line).frame(height: 1)
                }
            }
        }
        .padding(.bottom, 12)
    }
}

private struct EventRow: View {
    @Environment(Workspace.self) private var workspace
    @Binding var event: OneTimeEvent
    let remove: () -> Void

    /// Name, when, amount, account and remove on one line.
    var body: some View {
        HStack(spacing: 8) {
            TextField("Name", text: $event.name).fieldBox(width: 130)
            // A date typed or following a retirement takes the same width.
            HStack(spacing: 6) {
                RetirementPicker(label: "\(event.name) date set by", fixed: "On a date…", link: $event.dateRetirement,
                                 width: 170)
                if event.dateRetirement == nil {
                    DateField(label: "\(event.name) date", date: $event.date)
                        .frame(width: RowWidth.date, alignment: .leading)
                } else {
                    Text(CalendarDates.toDate(event.date).formatted(date: .abbreviated, time: .omitted))
                        .font(.system(size: 13)).lineLimit(1)
                        .frame(width: RowWidth.date, alignment: .leading)
                }
            }
            .fixedSize()
            MoneyField(label: "\(event.name) amount", value: $event.amount, width: 100)
            QuietMenu(label: "\(event.name) account",
                      options: [(String?.none, "Placed by MapleNest")]
                          + workspace.plan.accounts.map {
                              (Optional($0.name), "\($0.name) (\($0.owner), \($0.type.rawValue))")
                          },
                      selection: $event.account, width: 170)
            Spacer(minLength: 0)
            RemoveButton(label: "Remove \(event.name)", action: remove)
        }
    }
}
