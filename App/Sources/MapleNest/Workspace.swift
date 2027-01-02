import AppKit
import MapleNestEngine
import MapleNestStore
import MapleNestTracker
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// The app's view state: which screen is showing and how amounts are valued.
@MainActor @Observable
final class Workspace {
    var screen: Screen = .overview {
        didSet { if screen != oldValue { selectedYear = nil } }
    }
    /// The year open in the Year Detail panel, or nil when it is closed.
    var selectedYear: Int?
    var dollars: Dollars = .today
    /// Whose Accounts the charts show: one Spouse's name, or nil for both.
    var owner: String?

    /// The plan every screen shows and edits. Every change is saved to the plan file straight away,
    /// then backed up.
    var plan: Plan {
        didSet { save() }
    }

    /// The folder Alex picked for Backups (normally their Google Drive folder), or nil until he picks one.
    private(set) var backupFolder: BackupFolder?
    /// The Backups in that folder, newest first.
    private(set) var backups: [Backup] = []
    /// A problem writing or reading Backups, shown in the sidebar and Settings, or nil when all is well.
    private(set) var backupProblem: String?

    @ObservationIgnored private var pendingBackup: Task<Void, Never>?
    @ObservationIgnored private var dailyBackups: Task<Void, Never>?

    /// The local plan file, or nil if it could not be opened (the plan then lives only in memory).
    private(set) var planFile: PlanFile?
    /// A problem with the plan file, shown in the sidebar, or nil when all is well.
    private(set) var fileProblem: String?

    /// The last good read of InvestmentTracker's ledger, and any problem with the latest read.
    private(set) var tracker = TrackerReading()
    private let ledgerLocation: TrackerLedgerLocation

    /// Opens the last plan file, or starts one from the sample plan on first launch, then reads
    /// InvestmentTracker.
    init(lastPlan: LastPlan = LastPlan(), ledgerLocation: TrackerLedgerLocation = TrackerLedgerLocation()) {
        self.ledgerLocation = ledgerLocation
        do {
            let opened = try lastPlan.open(orStartWith: { SamplePlan.plan })
            plan = opened.plan
            planFile = opened.file
        } catch {
            plan = SamplePlan.plan
            fileProblem = "Plan file could not be opened: \(error)"
        }
        backupFolder = BackupFolder.remembered()
        refreshBackups()
        startDailyBackups()
        refreshTracker()
    }

    /// Reads InvestmentTracker's ledger (read-only) and moves the Snapshot to its latest complete
    /// month. A failed read keeps the last good one and the plan's balances as they were.
    func refreshTracker() {
        guard let url = ledgerLocation.ledgerURL else {
            tracker.noLedger()
            return
        }
        tracker.refresh(from: url)
        guard tracker.problem == nil, let read = tracker.lastGoodRead else { return }
        updatePlan { $0.applySnapshot(from: read) }
    }

    /// Applies a change, such as a new Snapshot, saving only if it alters the plan.
    private func updatePlan(_ change: (inout Plan) -> Void) {
        var updated = plan
        change(&updated)
        if updated != plan { plan = updated }
    }

    // MARK: Spouses

    /// Renames a Spouse. False if the plan refuses the name.
    func renameSpouse(_ name: String, to newName: String) -> Bool {
        var trial = plan
        guard trial.renameSpouse(name, to: newName) else { return false }
        updatePlan { $0 = trial }
        if owner == name { owner = trial.spouses.first { $0.name.caseInsensitiveCompare(newName.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame }?.name }
        return true
    }

    /// Adds a second Spouse, named so the user can tell and then rename them.
    func addSpouse() {
        let name = plan.referenceSpouse.name.caseInsensitiveCompare("Spouse") == .orderedSame ? "Spouse 2" : "Spouse"
        updatePlan { $0.addSpouse(named: name) }
    }

    func removeSpouse() {
        owner = nil
        updatePlan { $0.removeSpouse() }
    }

    /// Asks Alex where InvestmentTracker's ledger is, for when it is not at its standard location.
    func chooseLedger() {
        let panel = NSOpenPanel()
        panel.title = "Choose InvestmentTracker's Ledger"
        panel.message = "Choose InvestmentTracker's ledger file, usually ledger-v2.db."
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.directoryURL = TrackerLedgerLocation.standardFile.deletingLastPathComponent()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        ledgerLocation.choose(url)
        refreshTracker()
    }

    /// Confirms the Spouse and Account Type of a tracker account, adding it to the plan.
    func map(_ account: TrackerAccount, owner: String, type: AccountType) {
        guard let read = tracker.lastGoodRead else { return }
        updatePlan { $0.map(account, owner: owner, type: type, using: read) }
    }

    func addAccount() {
        _ = plan.addAccount(owner: plan.referenceSpouse.name, type: .rrsp)
    }

    func setBalance(_ balance: Double, ofAccount name: String) {
        updatePlan { $0.setBalance(balance, ofAccount: name) }
    }

    func renameAccount(_ name: String, to newName: String) {
        updatePlan { $0.renameAccount(name, to: newName) }
    }

    /// Asks to confirm, then removes an Account.
    func removeAccount(named name: String) {
        let alert = NSAlert()
        alert.messageText = "Delete the Account \u{201C}\(name)\u{201D}?"
        let isTracked = plan.accounts.first { $0.name == name }?.tracker != nil
        alert.informativeText = isTracked ? "You can add it back from Accounts and property."
            : "Its balance and settings are deleted."
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        updatePlan { $0.removeAccount(named: name) }
    }

    func followTracker(account name: String) {
        guard let read = tracker.lastGoodRead else { return }
        updatePlan { $0.followTracker(account: name, using: read) }
    }

    /// True while a restore sets the plan: the plan file already holds it, so nothing to save or back up.
    @ObservationIgnored private var restoring = false

    private func save() {
        guard !restoring, let planFile else { return }
        do {
            try planFile.save(plan)
            fileProblem = nil
        } catch {
            fileProblem = "Plan not saved: \(error)"
            return
        }
        backUpSoon()
    }

    /// Any plan's Projection, valued in the selected dollars, worked out once per plan.
    func projection(of plan: Plan) -> Projection {
        nominalProjection(of: plan).valued(in: dollars)
    }

    // MARK: Backups (ADR 0004)

    /// The Backup after each change. Waits for a few quiet seconds so a burst of edits makes one Backup.
    private func backUpSoon() {
        pendingBackup?.cancel()
        pendingBackup = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.backUpNow()
        }
    }

    /// The daily Backup: checked at launch and every hour while MapleNest is open.
    private func startDailyBackups() {
        dailyBackups = Task { [weak self] in
            while !Task.isCancelled {
                self?.runBackup { folder, file in try folder.backUpIfDue(file) }
                try? await Task.sleep(for: .seconds(3600))
            }
        }
    }

    func backUpNow() {
        runBackup { folder, file in try folder.backUp(file) }
    }

    private func runBackup(_ write: (BackupFolder, PlanFile) throws -> Void) {
        guard let backupFolder, let planFile else { return }
        do {
            try write(backupFolder, planFile)
            backupProblem = nil
        } catch {
            backupProblem = "Backup failed: \(error.localizedDescription)"
        }
        refreshBackups()
    }

    private func refreshBackups() {
        guard let backupFolder else { backups = []; return }
        do {
            backups = try backupFolder.list()
        } catch {
            backups = []
            backupProblem = "Backup folder could not be read: \(error.localizedDescription)"
        }
    }

    /// Asks for the Backup folder, remembers it and writes the first Backup there.
    func chooseBackupFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choose Backup Folder"
        panel.message = "Pick a Google Drive folder to keep copies off this Mac."
        panel.prompt = "Choose"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = backupFolder?.url ?? Self.cloudStorageFolder
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let folder = BackupFolder(url: url)
        folder.remember()
        backupFolder = folder
        backUpNow()
    }

    /// Where the Google Drive desktop app mounts My Drive, when it is installed.
    private static var cloudStorageFolder: URL? {
        let url = URL.homeDirectory.appendingPathComponent("Library/CloudStorage")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// Asks to confirm, then puts the plan from `backup` back in the plan file.
    func restore(_ backup: Backup) {
        guard let backupFolder, let planFile else { return }
        let alert = NSAlert()
        alert.messageText = "Restore the Backup from \(backup.date.formatted(date: .long, time: .shortened))?"
        alert.informativeText = "Your current plan is backed up first."
        alert.addButton(withTitle: "Restore")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            let restored = try backupFolder.restore(backup, into: planFile)
            pendingBackup?.cancel()
            restoring = true
            plan = restored
            restoring = false
            backupProblem = nil
        } catch {
            let failed = NSAlert(error: error)
            failed.messageText = "The Backup could not be restored."
            failed.runModal()
        }
        refreshBackups()
    }

    /// Asks where to save, then writes the plan as JSON (docs/plan-json-format.md).
    func exportJSON() {
        let panel = NSSavePanel()
        panel.title = "Export Plan as JSON"
        panel.nameFieldStringValue = "MapleNest plan.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try PlanJSON.encode(plan).write(to: url, options: .atomic)
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "The plan could not be exported."
            alert.runModal()
        }
    }

    /// A binding to one Recurring Contribution that stays safe while a removed row is still on screen.
    func contribution(at index: Int) -> Binding<RecurringContribution>? {
        guard plan.recurringContributions.indices.contains(index) else { return nil }
        let fallback = plan.recurringContributions[index]
        return Binding(
            get: { self.plan.recurringContributions.indices.contains(index) ? self.plan.recurringContributions[index] : fallback },
            set: { if self.plan.recurringContributions.indices.contains(index) { self.plan.recurringContributions[index] = $0 } }
        )
    }

    /// A binding to one One-time Event that stays safe while a removed row is still on screen.
    func oneTimeEvent(at index: Int) -> Binding<OneTimeEvent>? {
        guard plan.oneTimeEvents.indices.contains(index) else { return nil }
        let fallback = plan.oneTimeEvents[index]
        return Binding(
            get: { self.plan.oneTimeEvents.indices.contains(index) ? self.plan.oneTimeEvents[index] : fallback },
            set: { if self.plan.oneTimeEvents.indices.contains(index) { self.plan.oneTimeEvents[index] = $0 } }
        )
    }

    /// Plan-vs-Actual from the last good read of InvestmentTracker, or nil before any read. Always in
    /// the tracker's own (future) dollars, because Actuals are.
    var planVsActual: PlanVsActual? {
        tracker.lastGoodRead.map { PlanVsActual(plan: plan, read: $0, rules: .rules2026) }
    }

    /// Moves the month Plan-vs-Actual compares from.
    func setTrackingStart(_ month: String) {
        updatePlan { $0.trackingStartMonth = month }
    }

    /// Asks where to save, then writes Plan-vs-Actual as CSV.
    func exportPlanVsActualCSV() {
        guard let planVsActual else { return }
        let panel = NSSavePanel()
        panel.title = "Export Plan-vs-Actual as CSV"
        panel.nameFieldStringValue = "MapleNest plan-vs-actual.csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try Data(planVsActual.csv().utf8).write(to: url, options: .atomic)
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "Plan-vs-Actual could not be exported."
            alert.runModal()
        }
    }

    /// The engine's Projection of the plan on screen, valued in the selected dollars.
    var projection: Projection {
        projection(of: plan)
    }

    /// Moves the Year Detail panel `step` years, staying within the Projection.
    func stepYear(by step: Int) {
        guard let year = selectedYear else { return }
        selectedYear = nominalProjection(of: plan).year(year, steppedBy: step)
    }

    /// The phases shaded on the yearly charts.
    var phases: [ChartPhase] { nominalProjection(of: plan).phases(for: plan) }

    /// The Spending Phases shaded on the Cash Flow chart.
    var spendingBands: [ChartPhase] { nominalProjection(of: plan).spendingBands(for: plan) }

    /// The Projection in future dollars, worked out once per plan: finding the Funded Percent re-runs
    /// the engine many times, and several views read it on every redraw. Keeps the last few plans.
    private func nominalProjection(of plan: Plan) -> Projection {
        if let i = projectionCache.firstIndex(where: { $0.plan == plan }) { return projectionCache[i].projection }
        let fresh = project(plan, rules: .rules2026, goal: plan.optimizationGoal)
        projectionCache.append((plan, fresh))
        if projectionCache.count > 8 { projectionCache.removeFirst() }
        return fresh
    }
    @ObservationIgnored private var projectionCache: [(plan: Plan, projection: Projection)] = []

    /// Each year's Estate Value in the selected dollars, or none in one Spouse's view: the first to die
    /// leaves everything to the other, so an estate belongs to the Household.
    var estateValues: [YearlyEstate] {
        owner == nil ? nominalProjection(of: plan).estateValues(of: plan, rules: .rules2026, in: dollars) : []
    }

    /// Any plan's Stress Test with the Withdrawal Strategy of its Projection, valued in the selected
    /// dollars, or nil while it is still running in the background. Each plan runs once.
    func stressTest(of plan: Plan) -> StressTest? {
        let projection = nominalProjection(of: plan)
        return stressTest(of: plan, strategy: projection.strategy, spendingScale: projection.spendingScale)
    }

    /// The Stress Test of `plan` drawn with `strategy` at `spendingScale` times its spending, or nil while it runs.
    func stressTest(of plan: Plan, strategy: WithdrawalStrategy, spendingScale: Double) -> StressTest? {
        stressTests.result(for: StressTestInput(plan: plan, strategy: strategy, spendingScale: spendingScale))?.valued(in: dollars)
    }
    @ObservationIgnored private let stressTests = BackgroundResults<StressTestInput, StressTest> {
        MapleNestEngine.stressTest($0.plan, rules: .rules2026, strategy: $0.strategy, spendingScale: $0.spendingScale)
    }

    /// The plan on screen run through each Bad Market with its Projection's Withdrawal Strategy, valued in the
    /// selected dollars, or nil while they run.
    var badMarkets: [BadMarketResult]? {
        let projection = nominalProjection(of: plan)
        return badMarketRuns.result(for: StressTestInput(plan: plan, strategy: projection.strategy,
                                                         spendingScale: projection.spendingScale))?.map { $0.valued(in: dollars) }
    }
    /// The Bad Market drawn on the fan chart. Kept here so it survives a visit to the Assumptions page.
    var marketPick = MarketPick.worst
    @ObservationIgnored private let badMarketRuns = BackgroundResults<StressTestInput, [BadMarketResult]> {
        MapleNestEngine.badMarkets($0.plan, rules: .rules2026, strategy: $0.strategy, spendingScale: $0.spendingScale)
    }

    /// Every candidate Withdrawal Strategy projected on the plan on screen, in future dollars, or nil
    /// while the optimizer runs in the background. For the side-by-side of the Optimization Goals.
    var optimization: Optimization? { optimizations.result(for: plan) }
    @ObservationIgnored private let optimizations = BackgroundResults<Plan, Optimization> {
        optimize($0, rules: .rules2026)
    }

    /// One Spouse's CPP and OAS timing grid for the plan on screen, or nil while its 66 optimizer runs
    /// are still going in the background.
    func timingGrid(spouse: Int) -> TimingGrid? {
        timingGrids.result(for: TimingGridInput(plan: plan, spouse: spouse))
    }
    @ObservationIgnored private let timingGrids = BackgroundResults<TimingGridInput, TimingGrid> {
        MapleNestEngine.timingGrid($0.plan, spouse: $0.spouse, rules: .rules2026)
    }

    /// The Stress Test of the plan on screen, or nil while it runs.
    var stressTest: StressTest? { stressTest(of: plan) }

    // MARK: Opportunities

    /// The changes that improve the plan on screen on its Optimization Goal, largest first, or nil
    /// while the timing grids or the Opportunities themselves are still running in the background.
    var opportunities: [Opportunity]? {
        let grids = plan.spouses.indices.compactMap { timingGrid(spouse: $0) }
        guard grids.count == plan.spouses.count else { return nil }
        return opportunityResults.result(for: OpportunitiesInput(plan: plan, grids: grids))
    }
    @ObservationIgnored private let opportunityResults = BackgroundResults<OpportunitiesInput, [Opportunity]> {
        MapleNestEngine.opportunities($0.plan, rules: .rules2026, grids: $0.grids)
    }

    /// The last Opportunity applied, with the plan before it, for one-click undo. Cleared once the plan
    /// on screen changes in any other way.
    private(set) var appliedOpportunity: (title: String, before: Plan, after: Plan)?

    /// The applied Opportunity that can still be undone on the plan on screen, if any.
    var undoableOpportunity: String? {
        guard let applied = appliedOpportunity, applied.after == plan
        else { return nil }
        return applied.title
    }

    /// Sets the plan on screen to the plan with the Opportunity's change.
    func apply(_ opportunity: Opportunity) {
        appliedOpportunity = (opportunity.title, plan, opportunity.plan)
        plan = opportunity.plan
    }

    /// Puts the plan back as it was before the last Opportunity.
    func undoOpportunity() {
        guard undoableOpportunity != nil, let applied = appliedOpportunity else { return }
        plan = applied.before
        appliedOpportunity = nil
    }

    /// Asks where to save, then writes the Projection as CSV in the selected dollars.
    func exportProjectionCSV() {
        let panel = NSSavePanel()
        panel.title = "Export Projection as CSV"
        panel.nameFieldStringValue = "MapleNest projection.csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try Data(projection.csv(spouseNames: plan.spouses.map(\.name), province: plan.province).utf8).write(to: url, options: .atomic)
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "The Projection could not be exported."
            alert.runModal()
        }
    }

    /// Asks for a folder, then writes the plan's cross-check files (config.json,
    /// transactions.csv, balances.csv) into a new folder, for an outside tool to
    /// recompute (docs/cross-check.md). Always nominal dollars, whatever the view shows.
    func exportCrossCheckFiles() {
        let panel = NSOpenPanel()
        panel.title = "Export Cross-check Files"
        panel.message = "The files go into a new folder here."
        panel.prompt = "Export"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try crossCheckFiles(plan, rules: .rules2026, goal: plan.optimizationGoal, scenario: "MapleNest plan")
                .write(to: url.appendingPathComponent("MapleNest plan cross-check"))
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "The cross-check files could not be exported."
            alert.runModal()
        }
    }

    /// A binding to one Spending Phase that stays safe while a removed row is still on screen.
    func spendingPhase(at index: Int) -> Binding<SpendingPhase>? {
        guard plan.spendingPhases.indices.contains(index) else { return nil }
        let fallback = plan.spendingPhases[index]
        return Binding(
            get: { self.plan.spendingPhases.indices.contains(index) ? self.plan.spendingPhases[index] : fallback },
            set: { if self.plan.spendingPhases.indices.contains(index) { self.plan.spendingPhases[index] = $0 } }
        )
    }

    /// A binding to one Spending Goal that survives the goal being removed while a field still holds it.
    func spendingGoal(at index: Int) -> Binding<SpendingGoal>? {
        guard plan.spendingGoals.indices.contains(index) else { return nil }
        let fallback = plan.spendingGoals[index]
        return Binding(
            get: { self.plan.spendingGoals.indices.contains(index) ? self.plan.spendingGoals[index] : fallback },
            set: { if self.plan.spendingGoals.indices.contains(index) { self.plan.spendingGoals[index] = $0 } }
        )
    }

    /// Adds a phase after the last one, named go-go, slow-go or no-go while those are unused.
    func addSpendingPhase() {
        let used = Set(plan.spendingPhases.map(\.name))
        let name = SpendingPhase.defaultNames.first { !used.contains($0) } ?? "New phase"
        let from = (plan.spendingPhases.map(\.toAge).max()).map { $0 + 1 } ?? plan.spendingAges?.lowerBound ?? 65
        let to = max(from, plan.spendingAges?.upperBound ?? from + 9)
        let target = plan.spendingPhases.last?.yearlyTarget ?? 80_000
        plan.spendingPhases.append(SpendingPhase(name: name, fromAge: from, toAge: to, yearlyTarget: target))
    }
}

/// The starter plan saved to a new plan file on first launch. The InvestmentTracker Snapshot
/// (ticket #8) replaces its Accounts; the user edits the rest on the People, Accounts and property, and Saving screens.
enum SamplePlan {
    static let plan = Plan(
        startYear: 2026,
        spouses: [
            Spouse(name: "Person 1", birthDate: CalendarDate(1970, 1, 1), retirementDate: CalendarDate(2032, 7, 1)),
            Spouse(name: "Person 2", birthDate: CalendarDate(1976, 1, 1), retirementDate: CalendarDate(2033, 7, 1)),
        ],
        accounts: [
            Account(name: "RRSP", owner: "Person 1", type: .rrsp, balance: 548_200, expectedReturn: 0.055,
                    usesDefaultReturn: true)
        ],
        inflationRate: 0.021,
        defaultReturn: 0.055,
        recurringContributions: [
            RecurringContribution(name: "Savings", amount: 2_000, frequency: .monthly, spouse: "Person 1")
        ],
        spendingPhases: [
            SpendingPhase(name: "Go-go", fromAge: 58, toAge: 69, yearlyTarget: 80_000),
            SpendingPhase(name: "Slow-go", fromAge: 70, toAge: 79, yearlyTarget: 70_000),
            SpendingPhase(name: "No-go", fromAge: 80, toAge: 95, yearlyTarget: 60_000),
        ]
    )
}

enum Screen: String, CaseIterable, Identifiable {
    case overview
    case people, accounts, saving, spending, benefits, assumptions
    case withdrawals, timing
    case netWorth, cashFlow, taxes, stress, yearByYear
    case checkIn, thisYear

    var id: String { rawValue }

    /// Screens whose yearly charts open the Year Detail panel.
    var hasYearlyCharts: Bool { [.overview, .netWorth, .cashFlow, .taxes, .withdrawals].contains(self) }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .people: "People"
        case .accounts: "Accounts and property"
        case .saving: "Saving"
        case .spending: "Spending and goals"
        case .benefits: "Benefits and pensions"
        case .assumptions: "Assumptions"
        case .yearByYear: "Year by year"
        case .netWorth: "Net worth"
        case .cashFlow: "Cash flow"
        case .taxes: "Taxes"
        case .withdrawals: "Withdrawal strategy"
        case .timing: "CPP and OAS timing"
        case .stress: "Stress test"
        case .checkIn: "Monthly check-in"
        case .thisYear: "This year's actions"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .people: "person.2"
        case .accounts: "building.2"
        case .saving: "banknote"
        case .assumptions: "slider.horizontal.3"
        case .yearByYear: "tablecells"
        case .spending: "cart"
        case .benefits: "building.columns"
        case .netWorth: "chart.bar"
        case .cashFlow: "arrow.left.arrow.right"
        case .taxes: "percent"
        case .withdrawals: "arrow.down.right.circle"
        case .timing: "calendar"
        case .stress: "waveform.path.ecg"
        case .checkIn: "checkmark.circle"
        case .thisYear: "list.bullet"
        }
    }

    /// Sidebar groups (UX review B1): inputs, then the decisions you make, then read-only results.
    static let groups: [(title: String?, screens: [Screen])] = [
        (nil, [.overview]),
        ("Your plan", [.people, .accounts, .saving, .spending, .benefits, .assumptions]),
        ("Decisions", [.withdrawals, .timing]),
        ("Results", [.netWorth, .cashFlow, .taxes, .stress, .yearByYear]),
        ("Tracking", [.checkIn, .thisYear]),
    ]
}
