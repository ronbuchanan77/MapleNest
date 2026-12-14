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
            HStack(spacing: 8) {
                Toggle("Applies", isOn: Binding(
                    get: { room.fhsaRoom != nil },
                    set: { room.fhsaRoom = $0 ? (room.fhsaRoom ?? 8_000) : nil }
                ))
                .toggleStyle(.checkbox)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.ink2)
                .help("Only if \(spouse) can open or has an FHSA")
                if room.fhsaRoom != nil {
                    MoneyField(label: "\(spouse)'s FHSA room",
                               value: Binding(get: { room.fhsaRoom ?? 0 }, set: { room.fhsaRoom = $0 }), width: 96)
                }
            }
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
        Picker("\(spouse)'s marginal rate", selection: $rate) {
            Text("Not set").tag(Double?.none)
            ForEach(rates, id: \.self) { Text(label($0)).tag(Double?.some($0.rate)) }
            if let rate, !rates.contains(where: { $0.rate == rate }) {
                Text(percent(rate)).tag(Double?.some(rate))
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .fixedSize()
    }

    private func label(_ r: MarginalRate) -> String {
        let range = r.to.map { "\(Money.full(r.from)) to \(Money.full($0))" } ?? "over \(Money.full(r.from))"
        return "\(percent(r.rate)), income \(range)"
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

    private func move(_ i: Int, by step: Int) {
        var order = workspace.plan.allocationOrder
        let j = i + step
        guard order.indices.contains(j) else { return }
        order.swapAt(i, j)
        workspace.plan.allocationOrder = order
    }

    private func moveButton(_ symbol: String, _ label: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(disabled ? Theme.line2 : Theme.ink2)
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(label)
        .accessibilityLabel(label)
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
                if workspace.screen != .household {
                    Button("Update room") { workspace.screen = .household }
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
                Text("\(Money.full(unplaced)) of savings and One-time Events doesn't fit in any Contribution Room and is left out of the Projection. Add a Non-registered Account to take it.")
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

    /// What the Household and accounts table shows under "Room this year" for one Account.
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
