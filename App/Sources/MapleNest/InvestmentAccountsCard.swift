import MapleNestEngine
import MapleNestTracker
import SwiftUI

/// The plan's Accounts with their Snapshot balances from InvestmentTracker, and the tracker
/// accounts still waiting for Alex to confirm their Spouse and Account Type.
struct InvestmentAccountsCard: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let read = workspace.tracker.lastGoodRead
        let newAccounts = read?.newAccounts(for: workspace.plan) ?? []
        let removed = read?.removedAccounts(for: workspace.plan) ?? []
        Card {
            Text("Investment accounts")
                .font(.system(size: 14, weight: .semibold))
            Text(subtitle)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.ink2)
                .padding(.top, 2)
                .padding(.bottom, 10)
            TrackerNotices(read: read)
            WideRows { MappedAccountsTable() }
            Button("Add account") { workspace.addAccount() }
                .buttonStyle(OutlineButtonStyle())
                .padding(.top, 8)
            if !newAccounts.isEmpty {
                NewAccountsTable(title: "New in InvestmentTracker",
                                 lead: "Not in the plan yet. Confirm each one's owner and account type to add it.",
                                 badge: "New", accounts: newAccounts)
                    .padding(.top, 18)
            }
            if !removed.isEmpty {
                NewAccountsTable(title: "Removed from the plan",
                                 lead: "You deleted these. They stay out unless you add them back.",
                                 badge: nil, accounts: removed)
                    .padding(.top, 18)
            }
        }
    }

    private var subtitle: String {
        if let month = workspace.plan.snapshotMonth {
            return "Snapshot from the \(TrackerMonthName.long(month)) month-end in InvestmentTracker"
        }
        return "No Snapshot from InvestmentTracker yet"
    }
}

/// Problems with the latest read and incomplete months, above the table.
private struct TrackerNotices: View {
    @Environment(Workspace.self) private var workspace
    let read: LedgerRead?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let problem = workspace.tracker.problem {
                Notice(tint: Theme.warn, background: Theme.warnBackground) {
                    let plain = PlainProblem.tracker(problem)
                    Text(plain.text).help(problem)
                    Spacer(minLength: 8)
                    if plain.canChooseFile {
                        Button("Choose file…") { workspace.chooseLedger() }
                            .buttonStyle(OutlineButtonStyle())
                            .accessibilityLabel("Choose the InvestmentTracker file")
                    }
                }
            }
            if let read, !read.incompleteMonths.isEmpty {
                let flagged = read.incompleteMonths.filter { $0 > (read.snapshot?.month ?? "") }
                if !flagged.isEmpty {
                    Notice(tint: Theme.warn, background: Theme.warnBackground) {
                        Text(incompleteText(flagged, snapshot: read.snapshot?.month))
                    }
                }
            }
        }
        .padding(.bottom, 8)
    }

    private func incompleteText(_ months: [String], snapshot: String?) -> String {
        let names = months.map(TrackerMonthName.long).formatted(.list(type: .and))
        let verb = months.count == 1 ? "is" : "are"
        guard let snapshot else { return "\(names) \(verb) incomplete in InvestmentTracker, so there is no Snapshot yet." }
        return "\(names) \(verb) incomplete in InvestmentTracker, so the Snapshot uses \(TrackerMonthName.long(snapshot))."
    }
}

struct Notice<Content: View>: View {
    let tint: Color
    let background: Color
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
            content
        }
        .font(.system(size: 12.5))
        .foregroundStyle(tint)
        .padding(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(background, in: RoundedRectangle(cornerRadius: 8))
    }
}

/// The plan's Accounts. Owner and Account Type stay editable, so a mapping can be corrected any time.
private struct MappedAccountsTable: View {
    @Environment(Workspace.self) private var workspace
    /// The row under the pointer, whose delete control shows.
    @State private var hoveredRow: Int?

    var body: some View {
        @Bindable var workspace = workspace
        let accounts = workspace.plan.accounts
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 0) {
            GridRow {
                HeaderCell("Account")
                HeaderCell("Source")
                HeaderCell("Owner")
                HeaderCell("Type")
                HeaderCell("Balance").gridColumnAlignment(.trailing)
                HeaderCell("Expected return")
                HeaderCell("Cost base").gridColumnAlignment(.trailing)
                HeaderCell("Room this year").gridColumnAlignment(.trailing)
                HeaderCell("")
            }
            Divider().gridCellUnsizedAxes(.horizontal).overlay(Theme.line2)
            ForEach(accounts.indices, id: \.self) { i in
                GridRow {
                    let account = accounts[i]
                    AccountNameField(name: account.name)
                        .id("name \(account.name)")
                        .onHover { hover($0, row: i) }
                    AccountSource(account: account)
                        .onHover { hover($0, row: i) }
                    // Guarded, because a deleted row's controls can still be read once.
                    OwnerPicker(spouses: workspace.plan.spouses.map(\.name), selection: Binding(
                        get: { account.owner },
                        set: { if workspace.plan.accounts.indices.contains(i) { workspace.plan.accounts[i].owner = $0 } }))
                    TypePicker(selection: Binding(
                        get: { account.type },
                        set: { if workspace.plan.accounts.indices.contains(i) { workspace.plan.accounts[i].type = $0 } }))
                    MoneyField(label: "\(account.name) balance", value: Binding(
                        get: { account.balance },
                        set: { workspace.setBalance($0, ofAccount: account.name) }), width: 104)
                        .id("balance \(account.name)")
                    ExpectedReturnField(accountIndex: i)
                        .onHover { hover($0, row: i) }
                    if accounts[i].type == .nonRegistered {
                        CostBaseField(accountIndex: i)
                    } else {
                        Text("")
                    }
                    Text(workspace.roomThisYear(for: accounts[i]))
                        .fixedSize()
                        .monospacedDigit()
                        .foregroundStyle([.rrif, .lira, .lif].contains(accounts[i].type) ? Theme.ink3 : Theme.ink)
                        .onHover { hover($0, row: i) }
                    Button { workspace.removeAccount(named: account.name) } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless)
                        .help("Delete this account")
                        .accessibilityLabel("Delete \(account.name)")
                        .opacity(hoveredRow == i ? 1 : 0)
                        .onHover { hover($0, row: i) }
                }
                .padding(.vertical, 6)
                Divider().gridCellUnsizedAxes(.horizontal).overlay(Theme.line)
            }
            GridRow {
                Text("Total")
                Text("")
                Text("")
                Text("")
                Text(Money.full(accounts.reduce(0) { $0 + $1.balance })).monospacedDigit().fixedSize()
                Text("")
                Text("")
                Text("")
                Text("")
            }
            .fontWeight(.semibold)
            .padding(.vertical, 8)
        }
        .font(.system(size: 13.5))
    }

    /// Tracks which row the pointer is over, so only that row shows its delete control.
    private func hover(_ inside: Bool, row: Int) {
        if inside {
            hoveredRow = row
        } else if hoveredRow == row {
            hoveredRow = nil
        }
    }
}

/// An Account's name, saved on Return or on leaving the field. A blank or taken name is put back.
private struct AccountNameField: View {
    @Environment(Workspace.self) private var workspace
    let name: String
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("Account name", text: $draft)
            .focused($focused)
            .fieldBox()
            .frame(minWidth: 150, maxWidth: .infinity)
            .onAppear { draft = name }
            .onSubmit(commit)
            .onChange(of: focused) { if !focused { commit() } }
    }

    private func commit() {
        guard draft != name else { return }
        workspace.renameAccount(name, to: draft)
        draft = name
    }
}

/// Where an Account's balance comes from.
private struct AccountSource: View {
    @Environment(Workspace.self) private var workspace
    let account: Account

    var body: some View {
        HStack(spacing: 6) {
            if let tracker = account.tracker {
                let source = account.byHand ? "\(tracker.name) (typed by hand)" : tracker.name
                Text(source).lineLimit(1).help(source)
                if account.byHand, workspace.tracker.lastGoodRead != nil {
                    Button("Use tracker") { workspace.followTracker(account: account.name) }
                        .buttonStyle(OutlineButtonStyle())
                        .fixedSize()
                }
            } else {
                Text("By hand")
            }
        }
        .foregroundStyle(Theme.ink3)
        .frame(width: account.byHand && account.tracker != nil ? 180 : 100, alignment: .leading)
    }
}

/// A Non-registered Account's Cost Base, the part of the balance that is not taxable when withdrawn.
/// Until Alex types one, it shows the balance (no gain yet).
private struct CostBaseField: View {
    @Environment(Workspace.self) private var workspace
    let accountIndex: Int

    var body: some View {
        if workspace.plan.accounts.indices.contains(accountIndex) {
            let account = workspace.plan.accounts[accountIndex]
            MoneyField(label: "\(account.name) Cost Base", value: Binding(
                get: { account.costBase ?? account.balance },
                set: { workspace.plan.accounts[accountIndex].costBase = max(0, $0) }
            ), width: 104)
            .help("The part of this account's balance that is not taxable when withdrawn. The rest is capital gain, half of it taxed.")
        }
    }
}

/// Tracker accounts not yet in the plan, flagged New, each with suggested owner and type to confirm.
private struct NewAccountsTable: View {
    @Environment(Workspace.self) private var workspace
    let title: String
    let lead: String
    let badge: String?
    let accounts: [TrackerAccount]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
            Text(lead)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.ink2)
                .padding(.top, 2)
                .padding(.bottom, 8)
            WideRows {
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 0) {
                GridRow {
                    HeaderCell("InvestmentTracker name")
                    HeaderCell("Tracker owner and tax bucket")
                    HeaderCell("Owner")
                    HeaderCell("Type")
                    HeaderCell("Balance").gridColumnAlignment(.trailing)
                    HeaderCell("")
                }
                Divider().gridCellUnsizedAxes(.horizontal).overlay(Theme.line2)
                ForEach(accounts) { account in
                    NewAccountRow(account: account, badge: badge)
                    Divider().gridCellUnsizedAxes(.horizontal).overlay(Theme.line)
                }
            }
            .font(.system(size: 13.5))
            }
        }
    }
}

private struct NewAccountRow: View {
    @Environment(Workspace.self) private var workspace
    let account: TrackerAccount
    let badge: String?
    @State private var owner: String?
    @State private var type: AccountType?

    var body: some View {
        let plan = workspace.plan
        let ownerBinding = Binding { owner ?? account.suggestedOwner(in: plan) } set: { owner = $0 }
        let typeBinding = Binding { type ?? account.suggestedType } set: { type = $0 }
        GridRow {
            HStack(spacing: 8) {
                Text(account.name).fixedSize()
                if let badge {
                    Text(badge)
                        .fixedSize()
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Theme.series[6])
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Theme.newBackground, in: RoundedRectangle(cornerRadius: 5))
                }
            }
            Text("\(account.owner), \(account.taxBucket)")
                .fixedSize()
                .foregroundStyle(Theme.ink3)
            OwnerPicker(spouses: plan.spouses.map(\.name), selection: ownerBinding)
            TypePicker(selection: typeBinding)
            Text(workspace.tracker.lastGoodRead?.snapshot?.balances[account.id].map(Money.full) ?? "–")
                .fixedSize()
                .monospacedDigit()
            Button("Add to plan") {
                workspace.map(account, owner: ownerBinding.wrappedValue, type: typeBinding.wrappedValue)
            }
            .buttonStyle(OutlineButtonStyle())
            .fixedSize()
        }
        .padding(.vertical, 6)
    }
}

private struct HeaderCell: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(.system(size: 13.5, weight: .medium))
            .foregroundStyle(Theme.ink2)
            .fixedSize()
            .padding(.vertical, 8)
    }
}

private struct OwnerPicker: View {
    let spouses: [String]
    @Binding var selection: String

    var body: some View {
        QuietMenu(label: "Owner",
                  options: (spouses + (spouses.contains(selection) ? [] : [selection])).map { ($0, $0) },
                  selection: $selection)
    }
}

private struct TypePicker: View {
    @Binding var selection: AccountType

    var body: some View {
        QuietMenu(label: "Account Type",
                  options: AccountType.allCases.map { ($0, $0.rawValue) }, selection: $selection, width: 130)
    }
}

/// The prototype's outlined button.
struct OutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 30)
            .background(configuration.isPressed ? Theme.background : Theme.card, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.line2))
            .contentShape(Rectangle())
    }
}

enum TrackerMonthName {
    /// "2026-11" → "November 2026".
    static func long(_ month: String) -> String {
        let parts = month.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2, (1...12).contains(parts[1]) else { return month }
        // With no locale the calendar names December "M12".
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = .current
        return "\(calendar.standaloneMonthSymbols[parts[1] - 1]) \(parts[0])"
    }
}

extension Theme {
    static let warn = Color(hex: 0x9A6200)
    static let warnBackground = Color(hex: 0xFFF3D6)
    static let newBackground = Color(hex: 0xEFEBFD)
}
