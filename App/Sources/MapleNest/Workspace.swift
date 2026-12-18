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

    /// The main plan. Every change is saved to the plan file straight away, then backed up.
    private(set) var mainPlan: Plan {
        didSet { save() }
    }

    /// The Scenarios and which plan is the baseline for tracking, saved in the plan file like the main plan.
    private(set) var scenarios = Scenarios() {
        didSet { saveScenarios() }
    }

    /// The Scenario the header picker shows and every screen edits, or nil for the main plan.
    var selectedScenarioID: Scenario.ID?

    /// The plan every screen shows and edits: the selected Scenario, or the main plan.
    var plan: Plan {
        get {
            if let id = selectedScenarioID, let scenario = scenarios[id] { return scenario.plan }
            return mainPlan
        }
        set {
            if let id = selectedScenarioID, let i = scenarios.list.firstIndex(where: { $0.id == id }) {
                scenarios.list[i].plan = newValue
            } else {
                mainPlan = newValue
            }
        }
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
            mainPlan = opened.plan
            planFile = opened.file
        } catch {
            mainPlan = SamplePlan.plan
            fileProblem = "Plan file could not be opened: \(error)"
        }
        if let planFile {
            do {
                restoring = true
                scenarios = try planFile.loadScenarios()
                restoring = false
            } catch {
                restoring = false
                // Leave the plan file unwritable for Scenarios rather than overwrite ones that didn't read.
                self.planFile = nil
                fileProblem = "Scenarios could not be read, so changes are not being saved: \(error)"
            }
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
        updateEveryPlan { $0.applySnapshot(from: read) }
    }

    /// Applies a Household change, such as a new Snapshot, to the main plan and every Scenario, so a
    /// Scenario only differs from the main plan by what Alex changed in it.
    private func updateEveryPlan(_ change: (inout Plan) -> Void) {
        var main = mainPlan
        change(&main)
        if main != mainPlan { mainPlan = main }
        var updated = scenarios
        updated.updateEveryPlan(change)
        if updated != scenarios { scenarios = updated }
    }

    // MARK: Spouses

    /// Renames a Spouse in every plan. False if the plan on screen refuses the name.
    func renameSpouse(_ name: String, to newName: String) -> Bool {
        var trial = plan
        guard trial.renameSpouse(name, to: newName) else { return false }
        updateEveryPlan { $0.renameSpouse(name, to: newName) }
        if owner == name { owner = trial.spouses.first { $0.name.caseInsensitiveCompare(newName.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame }?.name }
        return true
    }

    /// Adds a second Spouse to every plan, named so the user can tell and then rename them.
    func addSpouse() {
        let name = plan.referenceSpouse.name.caseInsensitiveCompare("Spouse") == .orderedSame ? "Spouse 2" : "Spouse"
        updateEveryPlan { $0.addSpouse(named: name) }
    }

    func removeSpouse() {
        owner = nil
        updateEveryPlan { $0.removeSpouse() }
    }

    /// Asks Alex where InvestmentTracker's ledger is, for when it is not at its standard location.
    func chooseLedger() {
        let panel = NSOpenPanel()
        panel.title = "Choose InvestmentTracker's Ledger"
        panel.message = "MapleNest only reads the ledger and never changes it."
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
        updateEveryPlan { $0.map(account, owner: owner, type: type, using: read) }
    }

    /// Hand edits to Accounts are Household facts like a Snapshot, so they apply to every plan.
    func addAccount() {
        var main = mainPlan
        let name = main.addAccount(owner: main.referenceSpouse.name, type: .rrsp)
        // The same name in every plan, so later edits find it.
        updateEveryPlan { plan in
            var added = main.accounts.first { $0.name == name }!
            added.name = plan.unusedAccountName(name)
            added.expectedReturn = plan.defaultReturn
            plan.accounts.append(added)
        }
    }

    func setBalance(_ balance: Double, ofAccount name: String) {
        // Only when the plan on screen changes, so a field committing its old value edits nothing.
        guard plan.accounts.contains(where: { $0.name == name && $0.balance != max(0, balance) }) else { return }
        updateEveryPlan { $0.setBalance(balance, ofAccount: name) }
    }

    func renameAccount(_ name: String, to newName: String) {
        updateEveryPlan { $0.renameAccount(name, to: newName) }
    }

    /// Asks to confirm, then removes an Account from every plan.
    func removeAccount(named name: String) {
        let alert = NSAlert()
        alert.messageText = "Delete the Account \u{201C}\(name)\u{201D}?"
        alert.informativeText = "It is removed from the Base plan and every Scenario."
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        updateEveryPlan { $0.removeAccount(named: name) }
    }

    func followTracker(account name: String) {
        guard let read = tracker.lastGoodRead else { return }
        updateEveryPlan { $0.followTracker(account: name, using: read) }
    }

    /// True while a restore sets the plan: the plan file already holds it, so nothing to save or back up.
    @ObservationIgnored private var restoring = false

    private func save() {
        guard !restoring, let planFile else { return }
        do {
            try planFile.save(mainPlan)
            fileProblem = nil
        } catch {
            fileProblem = "Plan not saved: \(error)"
            return
        }
        backUpSoon()
    }

    private func saveScenarios() {
        guard !restoring, let planFile else { return }
        do {
            try planFile.saveScenarios(scenarios)
            fileProblem = nil
        } catch {
            fileProblem = "Scenarios not saved: \(error)"
            return
        }
        backUpSoon()
    }

    // MARK: Scenarios

    /// The Scenario the picker shows, or nil for the main plan.
    var selectedScenario: Scenario? { selectedScenarioID.flatMap { scenarios[$0] } }

    /// The name the picker shows for the plan on screen.
    var selectedPlanName: String { selectedScenario?.name ?? Self.mainPlanName }

    static let mainPlanName = "Base plan"

    /// Copies the plan on screen into a new Scenario and shows it, so Alex can change any input.
    func newScenario() {
        let id = scenarios.add(named: scenarios.unusedName(), copying: plan)
        selectedScenarioID = id
    }

    func renameScenario(_ id: Scenario.ID, to name: String) {
        scenarios.rename(id, to: name)
    }

    /// Asks to confirm, then deletes a Scenario. The main plan becomes the baseline if it was.
    func deleteScenario(_ id: Scenario.ID) {
        guard let scenario = scenarios[id] else { return }
        let alert = NSAlert()
        alert.messageText = "Delete the Scenario \u{201C}\(scenario.name)\u{201D}?"
        alert.informativeText = scenarios.baselineID == id
            ? "It is the baseline for tracking, so the Base plan becomes the baseline again. A Backup keeps the old version."
            : "A Backup keeps the old version, so you can restore it."
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        if selectedScenarioID == id { selectedScenarioID = nil }
        scenarios.delete(id)
    }

    /// Marks a Scenario, or the main plan when nil, as the baseline Plan-vs-Actual compares against.
    func setBaseline(_ id: Scenario.ID?) {
        scenarios.baselineID = id
    }

    /// The plan the Monthly check-in compares against: the baseline Scenario, or the main plan.
    var baselinePlan: Plan { scenarios.baseline?.plan ?? mainPlan }

    /// The baseline's name, for "compared with" wording.
    var baselineName: String { scenarios.baseline?.name ?? Self.mainPlanName }

    /// Every plan to compare, main plan first: (id, name, plan), where a nil id is the main plan.
    var allPlans: [(id: Scenario.ID?, name: String, plan: Plan)] {
        [(nil, Self.mainPlanName, mainPlan)] + scenarios.list.map { ($0.id, $0.name, $0.plan) }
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
        panel.message = "MapleNest copies the plan file here after each change and once a day. Pick your Google Drive folder so the copies leave this Mac."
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
        alert.informativeText = "The plan now in MapleNest is backed up first, so you can go back to it."
        alert.addButton(withTitle: "Restore")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            let restored = try backupFolder.restore(backup, into: planFile)
            pendingBackup?.cancel()
            restoring = true
            mainPlan = restored
            scenarios = (try? planFile.loadScenarios()) ?? Scenarios()
            restoring = false
            if let id = selectedScenarioID, scenarios[id] == nil { selectedScenarioID = nil }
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
            try PlanJSON.encode(mainPlan).write(to: url, options: .atomic)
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
        tracker.lastGoodRead.map { PlanVsActual(plan: baselinePlan, read: $0, rules: .rules2026) }
    }

    /// Moves the month Plan-vs-Actual compares from. It belongs to the Household, so every plan moves.
    func setTrackingStart(_ month: String) {
        updateEveryPlan { $0.trackingStartMonth = month }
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
    /// the engine many times, and several views read it on every redraw. Keeps the last few plans,
    /// enough for the main plan and its Scenarios side by side.
    private func nominalProjection(of plan: Plan) -> Projection {
        if let i = projectionCache.firstIndex(where: { $0.plan == plan }) { return projectionCache[i].projection }
        let fresh = project(plan, rules: .rules2026, goal: plan.optimizationGoal)
        projectionCache.append((plan, fresh))
        if projectionCache.count > max(8, scenarios.list.count + 2) { projectionCache.removeFirst() }
        return fresh
    }
    @ObservationIgnored private var projectionCache: [(plan: Plan, projection: Projection)] = []

    /// Any plan's Stress Test with the Withdrawal Strategy of its Projection, valued in the selected
    /// dollars, or nil while it is still running in the background. Each plan runs once.
    func stressTest(of plan: Plan) -> StressTest? {
        stressTest(of: plan, strategy: nominalProjection(of: plan).strategy)
    }

    /// The Stress Test of `plan` drawn with `strategy`, or nil while it runs.
    func stressTest(of plan: Plan, strategy: WithdrawalStrategy) -> StressTest? {
        stressTests.capacity = max(8, scenarios.list.count + 4)
        return stressTests.result(for: StressTestInput(plan: plan, strategy: strategy))?.valued(in: dollars)
    }
    @ObservationIgnored private let stressTests = BackgroundResults<StressTestInput, StressTest> {
        MapleNestEngine.stressTest($0.plan, rules: .rules2026, strategy: $0.strategy)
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
    private(set) var appliedOpportunity: (title: String, before: Plan, after: Plan, scenario: Scenario.ID?)?

    /// The applied Opportunity that can still be undone on the plan on screen, if any.
    var undoableOpportunity: String? {
        guard let applied = appliedOpportunity, applied.scenario == selectedScenarioID, applied.after == plan
        else { return nil }
        return applied.title
    }

    /// Sets the plan on screen to the plan with the Opportunity's change.
    func apply(_ opportunity: Opportunity) {
        appliedOpportunity = (opportunity.title, plan, opportunity.plan, selectedScenarioID)
        plan = opportunity.plan
    }

    /// Puts the plan back as it was before the last Opportunity.
    func undoOpportunity() {
        guard undoableOpportunity != nil, let applied = appliedOpportunity else { return }
        plan = applied.before
        appliedOpportunity = nil
    }

    /// A new Scenario with the Opportunity's change, shown in the picker; the plan on screen is untouched.
    func newScenario(from opportunity: Opportunity) {
        let name = scenarios.list.contains { $0.name == opportunity.title } ? scenarios.unusedName() : opportunity.title
        selectedScenarioID = scenarios.add(named: name, copying: opportunity.plan)
    }

    /// Asks where to save, then writes the Projection as CSV in the selected dollars.
    func exportProjectionCSV() {
        let panel = NSSavePanel()
        panel.title = "Export Projection as CSV"
        panel.nameFieldStringValue = "MapleNest projection.csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try Data(projection.csv(spouseNames: plan.spouses.map(\.name)).utf8).write(to: url, options: .atomic)
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "The Projection could not be exported."
            alert.runModal()
        }
    }

    /// Asks for a folder, then writes the plan on screen's cross-check files (config.json,
    /// transactions.csv, balances.csv) into a folder named after it, for an outside tool to
    /// recompute (docs/cross-check.md). Always nominal dollars, whatever the view shows.
    func exportCrossCheckFiles() {
        let panel = NSOpenPanel()
        panel.title = "Export Cross-check Files"
        panel.message = "MapleNest writes config.json, transactions.csv and balances.csv into a new folder here."
        panel.prompt = "Export"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let name = selectedPlanName.replacingOccurrences(of: "/", with: "-")
        do {
            try crossCheckFiles(plan, rules: .rules2026, goal: plan.optimizationGoal, scenario: selectedPlanName)
                .write(to: url.appendingPathComponent("\(name) cross-check"))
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
    case withdrawals, timing, scenarios
    case netWorth, cashFlow, taxes, stress, yearByYear
    case checkIn, thisYear

    var id: String { rawValue }

    /// Screens whose yearly charts open the Year Detail panel.
    var hasYearlyCharts: Bool { [.overview, .netWorth, .cashFlow, .taxes, .withdrawals].contains(self) }

    /// The name in the sidebar: the title, shortened where it would not fit.
    var sidebarTitle: String { self == .benefits ? "Income" : title }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .people: "People"
        case .accounts: "Accounts and property"
        case .saving: "Saving"
        case .spending: "Spending and goals"
        case .benefits: "Income (CPP, OAS, pensions)"
        case .assumptions: "Assumptions"
        case .yearByYear: "Year by year"
        case .netWorth: "Net worth"
        case .cashFlow: "Cash flow"
        case .taxes: "Taxes"
        case .withdrawals: "Withdrawal strategy"
        case .timing: "CPP and OAS timing"
        case .stress: "Stress test"
        case .scenarios: "Scenarios"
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
        case .scenarios: "square.on.square"
        case .checkIn: "checkmark.circle"
        case .thisYear: "list.bullet"
        }
    }

    /// Sidebar groups (UX review B1): inputs, then the decisions you make, then read-only results.
    static let groups: [(title: String?, screens: [Screen])] = [
        (nil, [.overview]),
        ("Your plan", [.people, .accounts, .saving, .spending, .benefits, .assumptions]),
        ("Decisions", [.withdrawals, .timing, .scenarios]),
        ("Results", [.netWorth, .cashFlow, .taxes, .stress, .yearByYear]),
        ("Tracking", [.checkIn, .thisYear]),
    ]
}
