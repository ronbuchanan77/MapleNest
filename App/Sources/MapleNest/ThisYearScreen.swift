import MapleNestEngine
import SwiftUI

/// Tracking > This year's actions: what to do this year to follow the baseline plan, and a preview of
/// the first retirement year's income mix. Read from the baseline Projection, so it follows whatever
/// the Allocation and the Withdrawal Strategy do in that year.
struct ThisYearScreen: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let plan = workspace.baselinePlan
        let projection = workspace.projection(of: plan)
        if let actions = projection.actions(for: plan) {
            VStack(alignment: .leading, spacing: 14) {
                ScreenTitle(title: "This year's actions",
                            lead: "What to do in \(String(actions.year)) to follow the plan, \(workspace.baselineName), and a preview of the first retirement year.")
                HStack(alignment: .top, spacing: 14) {
                    ToDoCard(actions: actions, plan: plan, year: projection.years[1])
                    FirstRetirementYearCard(preview: actions.firstRetirementYear, plan: plan)
                }
            }
        } else {
            ScreenTitle(title: "This year's actions", lead: "The plan ends in its Snapshot year, so there is nothing to do.")
        }
    }
}

/// The year's Actions as a list to tick off. Ticks are kept on this Mac, not in the plan file.
private struct ToDoCard: View {
    @Environment(Workspace.self) private var workspace
    @AppStorage("thisYearsActionsDone") private var doneStore = ""
    let actions: ThisYearsActions
    let plan: Plan
    let year: ProjectionYear

    var body: some View {
        Card {
            CardTitle(title: "\(String(actions.year)) to-do", subtitle: "Tick them off as you go")
            VStack(spacing: 0) {
                let roomDone = plan.contributionRoomUpdated.map { $0.year >= actions.year } ?? false
                row("room", "Update contribution room",
                    "Enter RRSP deduction limits and TFSA room from CRA My Account in January", done: roomDone) {
                    TagPill(text: "January")
                }
                ForEach(actions.conversions, id: \.accountName) { c in
                    row("convert \(c.accountName)", "Convert \(c.accountName) to a \(c.to.rawValue)",
                        conversionDetail(c)) { TagPill(text: "By December 31") }
                }
                ForEach(actions.contributions, id: \.accountName) { c in
                    row("contribute \(c.accountName)", "Contribute \(Money.full(c.amount)) to \(c.accountName)",
                        "\(c.owner)'s \(c.type.rawValue)") { perMonth(c.amount) }
                }
                ForEach(actions.withdrawals, id: \.accountName) { w in
                    row("withdraw \(w.accountName)", "Withdraw \(Money.full(w.amount)) from \(w.accountName)",
                        withdrawalDetail(w)) { perMonth(w.amount) }
                }
                if year.mortgagePayments > 0 {
                    row("mortgage", "Mortgage",
                        "\(Money.full(year.mortgagePayments)) a year, balance \(Money.full(year.mortgageBalance)) at year end") {
                        perMonth(year.mortgagePayments)
                    }
                }
            }
            if year.unplaced > 0.5 {
                Text("\(Money.full(year.unplaced)) of this year's savings finds no Contribution Room and the plan has no Non-registered Account to hold it.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.ink2)
                    .padding(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.background, in: RoundedRectangle(cornerRadius: 8))
                    .padding(.top, 12)
            }
        }
    }

    private func conversionDetail(_ c: AccountConversion) -> String {
        c.to == .rrif
            ? "\(c.owner) turns 71 this year, so the \(c.from.rawValue) must become a RRIF"
            : "The plan starts drawing on the LIRA, so it becomes a LIF"
    }

    private func withdrawalDetail(_ w: AccountWithdrawal) -> String {
        guard w.minimum > 0 else { return "\(w.owner)'s \(w.type.rawValue), as the Withdrawal Strategy plans" }
        return "Includes the \(Money.full(w.minimum)) \(w.type.rawValue) minimum"
    }

    private func perMonth(_ amount: Double) -> some View {
        Text("\(Money.full(amount / 12))/mo").foregroundStyle(Theme.ink3)
    }

    /// One Action: a tick box, a bold line and a grey detail, and something on the trailing edge.
    private func row<Trailing: View>(_ id: String, _ title: String, _ detail: String, done: Bool = false,
                                     @ViewBuilder trailing: () -> Trailing) -> some View {
        let key = "\(actions.year) \(id)"
        let ticked = done || isDone(key)
        return HStack(alignment: .top, spacing: 10) {
            Button { toggle(key) } label: {
                RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(ticked ? Theme.ink : Theme.line2, lineWidth: 1.5)
                    .background(ticked ? Theme.ink : .clear, in: RoundedRectangle(cornerRadius: 5))
                    .overlay {
                        if ticked {
                            Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                        }
                    }
                    .frame(width: 18, height: 18)
                    .padding(.top, 1)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(done)
            .accessibilityLabel(ticked ? "Done" : "Not done")
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.semibold).strikethrough(ticked, color: Theme.ink3)
                Text(detail).font(.system(size: 12.5)).foregroundStyle(Theme.ink2)
            }
            Spacer(minLength: 8)
            trailing()
        }
        .monospacedDigit()
        .padding(.vertical, 11)
        .overlay(alignment: .top) { if id != "room" { Rectangle().fill(Theme.line).frame(height: 1) } }
    }

    private var doneKeys: Set<String> { Set(doneStore.split(separator: "\n").map(String.init)) }
    private func isDone(_ key: String) -> Bool { doneKeys.contains(key) }
    private func toggle(_ key: String) {
        var keys = doneKeys
        if keys.contains(key) { keys.remove(key) } else { keys.insert(key) }
        doneStore = keys.sorted().joined(separator: "\n")
    }
}

/// The first year the Reference Spouse is retired: income by source, the tax set aside and what is spent.
private struct FirstRetirementYearCard: View {
    let preview: RetirementPreview?
    let plan: Plan

    var body: some View {
        Card {
            if let preview {
                CardTitle(title: "First retirement year, \(String(preview.year))",
                          subtitle: "\(ages(preview)). Income the plan expects, by source")
                let totals = CashFlowSeries.totals(preview.income, out: false)
                let total = totals.reduce(0) { $0 + $1.amount }
                if total > 0 {
                    GeometryReader { geo in
                        HStack(spacing: 2) {
                            ForEach(totals, id: \.series) { part in
                                Rectangle().fill(part.series.color)
                                    .frame(width: max(0, (geo.size.width - CGFloat(totals.count - 1) * 2) * part.amount / total))
                            }
                        }
                    }
                    .frame(height: 10)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .padding(.bottom, 12)
                }
                VStack(spacing: 0) {
                    ForEach(Array(preview.income.enumerated()), id: \.offset) { _, item in
                        line(CashFlowSeries.label(item, showOwner: true), item.amount,
                             color: CashFlowSeries.series(of: item, out: false).color)
                    }
                    line("Total income", total, bold: true)
                    line("Set aside for tax", preview.tax)
                    line("Spending and goals", preview.spending, bold: true)
                }
                .monospacedDigit()
            } else {
                CardTitle(title: "First retirement year", subtitle: "Not in the plan")
                Text("\(plan.referenceSpouse.name) retires after the plan ends.").foregroundStyle(Theme.ink2)
            }
            Text("Convert RRSPs to RRIFs by the end of the year the owner turns 71. MapleNest lists it here that year.")
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.ink2)
                .padding(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.background, in: RoundedRectangle(cornerRadius: 8))
                .padding(.top, 12)
        }
    }

    private func ages(_ preview: RetirementPreview) -> String {
        zip(plan.spouses, preview.ages).map { "\($0.name) \($1)" }.joined(separator: ", ")
    }

    private func line(_ label: String, _ amount: Double, color: Color? = nil, bold: Bool = false) -> some View {
        HStack(spacing: 7) {
            if let color { RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 9, height: 9) }
            Text(label)
            Spacer(minLength: 8)
            Text(Money.full(amount))
        }
        .fontWeight(bold ? .semibold : .regular)
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
    }
}

/// The prototype's amber month pill on a to-do line.
private struct TagPill: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Theme.warn)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background(Theme.warnBackground, in: Capsule())
    }
}
