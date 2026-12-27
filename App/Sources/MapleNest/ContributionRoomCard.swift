import MapleNestEngine
import SwiftUI

/// Each Spouse's Contribution Room from CRA My Account, typed in once a year.
struct ContributionRoomCard: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let spouses = workspace.plan.spouses
        Card {
            CardTitle(title: "Contribution room",
                      subtitle: "From CRA My Account: this year's RRSP deduction limit and TFSA room. New RRSP room comes from your Notice of Assessment, never from salary. MapleNest adds the TFSA limit each January and never puts more into an account than its room.")
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 0) {
                GridRow {
                    header("")
                    header("RRSP deduction limit")
                    header("TFSA room")
                    header("New RRSP room a year")
                    header("FHSA room")
                    header("Marginal rate")
                }
                .padding(.vertical, 8)
                Rectangle().fill(Theme.line2).frame(height: 1).gridCellUnsizedAxes(.horizontal)
                ForEach(spouses, id: \.name) { spouse in
                    RoomRow(spouse: spouse.name, room: workspace.roomBinding(for: spouse.name))
                        .padding(.vertical, 6)
                    Rectangle().fill(Theme.line).frame(height: 1).gridCellUnsizedAxes(.horizontal)
                }
            }
            Text("With a marginal rate, the tax refund on RRSP and FHSA contributions is reinvested the next year. Leave it not set to ignore refunds.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.ink3)
                .padding(.top, 10)
        }
    }

    private func header(_ text: String) -> some View {
        Text(text).fontWeight(.medium).foregroundStyle(Theme.ink2).font(.system(size: 13.5))
    }
}

private struct RoomRow: View {
    @Environment(Workspace.self) private var workspace
    let spouse: String
    @Binding var room: ContributionRoom

    var body: some View {
        GridRow {
            Text(spouse)
            MoneyField(label: "\(spouse)'s RRSP deduction limit", value: $room.rrspDeductionLimit)
            MoneyField(label: "\(spouse)'s TFSA room", value: $room.tfsaRoom)
            MoneyField(label: "\(spouse)'s new RRSP room a year", value: $room.newRRSPRoomPerYear)
            // An empty FHSA room means none: nil in the plan, so the engine skips the FHSA.
            MoneyField(label: "\(spouse)'s FHSA room", value: Binding(
                get: { room.fhsaRoom ?? 0 },
                set: { room.fhsaRoom = $0 > 0 ? $0 : nil }))
            MarginalRatePicker(spouse: spouse, rate: $room.marginalRate)
        }
    }
}

/// "Not set" or one of this year's combined federal and Ontario marginal rates.
private struct MarginalRatePicker: View {
    @Environment(Workspace.self) private var workspace
    let spouse: String
    @Binding var rate: Double?

    var body: some View {
        let plan = workspace.plan
        let rates = marginalRates(in: plan.startYear, rules: .rules2026, inflationRate: plan.inflationRate)
        var options: [(Double?, String)] = [(nil, "Not set")]
        options += rates.map { (Double?.some($0.rate), label($0)) }
        if let rate, !rates.contains(where: { $0.rate == rate }) {
            options.append((rate, percent(rate)))
        }
        return QuietMenu(label: "\(spouse)'s marginal rate", options: options, selection: $rate)
    }

    private func label(_ r: MarginalRate) -> String {
        let range = r.to.map { "\(Money.short(r.from))–\(Money.short($0))" } ?? "over \(Money.short(r.from))"
        return "\(percent(r.rate)) (income \(range))"
    }

    private func percent(_ rate: Double) -> String {
        rate.formatted(.percent.precision(.fractionLength(0...2)))
    }
}

/// The Allocation Order, explained, with each Account Type movable up or down.
struct AllocationOrderCard: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let order = workspace.plan.allocationOrder
        Card {
            CardTitle(title: "Where savings go",
                      subtitle: "MapleNest fills each account type up to its room before the next, starting with the Accounts of the Spouse the saving stops with. Move a type up or down to change the order.")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(order.enumerated()), id: \.element) { i, type in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "line.3.horizontal")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.ink3)
                            .frame(width: 16, height: 18)
                            .help("Drag to reorder")
                        Text("\(i + 1)")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.ink3)
                            .frame(width: 16, alignment: .trailing)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(type.rawValue).fontWeight(.semibold)
                            Text(Self.reason(type))
                                .font(.system(size: 12.5))
                                .foregroundStyle(Theme.ink2)
                        }
                        Spacer(minLength: 8)
                        moveButton("chevron.up", "Move \(type.rawValue) up", disabled: i == 0) { move(i, by: -1) }
                        moveButton("chevron.down", "Move \(type.rawValue) down", disabled: i == order.count - 1) {
                            move(i, by: 1)
                        }
                    }
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                    .draggable(type.rawValue)
                    .dropDestination(for: String.self) { items, _ in
                        guard let name = items.first, let moved = AccountType(rawValue: name) else { return false }
                        moveType(moved, to: i)
                        return true
                    }
                    if i < order.count - 1 { Rectangle().fill(Theme.line).frame(height: 1) }
                }
            }
            if order != DefaultAllocationOrder.defaultValue {
                Button("Use the default order") { workspace.plan.allocationOrder = DefaultAllocationOrder.defaultValue }
                    .buttonStyle(OutlineButtonStyle())
                    .padding(.top, 10)
            }
        }
    }

    /// Drops a dragged type into another type's place; the types in between shift by one.
    private func moveType(_ type: AccountType, to target: Int) {
        var order = workspace.plan.allocationOrder
        guard let from = order.firstIndex(of: type), order.indices.contains(target), from != target else { return }
        order.remove(at: from)
        order.insert(type, at: target)
        workspace.plan.allocationOrder = order
    }

    private func move(_ i: Int, by step: Int) {
        var order = workspace.plan.allocationOrder
        let j = i + step
        guard order.indices.contains(j) else { return }
        order.swapAt(i, j)
        workspace.plan.allocationOrder = order
    }

    /// An arrow that moves a type one place; where it can't move, an empty space keeps the rows aligned.
    @ViewBuilder
    private func moveButton(_ symbol: String, _ label: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        if disabled {
            Color.clear.frame(width: 26, height: 26)
        } else {
            Button(action: action) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.ink2)
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(label)
            .accessibilityLabel(label)
        }
    }

    /// Why each type sits where it does in the default order.
    static func reason(_ type: AccountType) -> String {
        switch type {
        case .fhsa: "Deductible going in and tax-free coming out for a first home. Used only for a Spouse with FHSA room."
        case .rrsp: "Deductible, so each contribution earns a refund. Stops at the Retirement Date or the year the Spouse turns 71."
        case .spousalRRSP: "Uses the contributing Spouse's RRSP room and evens out retirement income between Spouses."
        case .tfsa: "Grows and comes out tax-free. Room grows each January, and withdrawals come back the next year."
        case .nonRegistered: "No limit, so it takes whatever is left."
        case .rrif: "Takes no new money."
        case .lira: "Locked in: takes no new money."
        case .lif: "Takes no new money."
        }
    }
}

/// The January reminder to type this year's Contribution Room from CRA My Account.
struct RoomReminder: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let thisYear = CalendarDates.fromDate(.now).year
        if workspace.plan.contributionRoomUpdated.map({ $0.year < thisYear }) ?? true {
            Notice(tint: Theme.warn, background: Theme.warnBackground) {
                Text("It's \(String(thisYear)): update each Spouse's RRSP deduction limit and TFSA room from CRA My Account.")
                Spacer(minLength: 8)
                if workspace.screen != .saving {
                    Button("Update room") { workspace.screen = .saving }
                        .buttonStyle(OutlineButtonStyle())
                }
                Button("Room is up to date") { workspace.plan.contributionRoomUpdated = CalendarDates.fromDate(.now) }
                    .buttonStyle(OutlineButtonStyle())
            }
        }
    }
}

/// Shown when some savings fit in no room and the plan has no Non-registered Account to take them.
struct UnplacedSavingsNotice: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let unplaced = workspace.projection.years.reduce(0) { $0 + $1.unplaced }
        if unplaced >= 0.5 {
            Notice(tint: Theme.warn, background: Theme.warnBackground) {
                Text("\(Money.full(unplaced)) of savings and one-time deposits doesn't fit in any Contribution Room and is left out of the Projection. Add a Non-registered Account to take it.")
            }
        }
    }
}

extension Workspace {
    /// One Spouse's Contribution Room. Editing it adds an entry if there was none and marks the
    /// room as updated today, which clears the January reminder.
    func roomBinding(for spouse: String) -> Binding<ContributionRoom> {
        Binding(
            get: { self.plan.room(for: spouse) },
            set: { room in
                var plan = self.plan
                if let i = plan.contributionRoom.firstIndex(where: { $0.spouse == spouse }) {
                    plan.contributionRoom[i] = room
                } else {
                    plan.contributionRoom.append(room)
                }
                plan.contributionRoomUpdated = CalendarDates.fromDate(.now)
                self.plan = plan
            }
        )
    }

    /// What the Accounts and property table shows under "Room this year" for one Account.
    func roomThisYear(for account: Account) -> String {
        switch account.type {
        case .rrsp:
            return Money.full(plan.room(for: account.owner).rrspDeductionLimit)
        case .spousalRRSP:
            if plan.spouses.count < 2 { return "No new money" }
            let contributor = plan.spouses.first { $0.name != account.owner }?.name ?? account.owner
            return "\(Money.full(plan.room(for: contributor).rrspDeductionLimit)) of \(contributor)'s"
        case .tfsa:
            return Money.full(plan.room(for: account.owner).tfsaRoom)
        case .fhsa:
            return plan.room(for: account.owner).fhsaRoom.map(Money.full) ?? "None"
        case .rrif, .lif:
            return "No new money"
        case .lira:
            return "Locked in"
        case .nonRegistered:
            return "No limit"
        }
    }
}
