import MapleNestEngine

extension LedgerRead {
    /// Tracker accounts Alex has not yet mapped to a Spouse and Account Type. They are left out of
    /// the plan until they do, and flagged so nothing is silently missing. Closed accounts with no
    /// Snapshot balance are not offered.
    public func newAccounts(for plan: Plan) -> [TrackerAccount] {
        unmappedAccounts(for: plan).filter { !plan.removedTrackerIDs.contains($0.id) }
    }

    /// Tracker accounts Alex removed from the plan, which can be added back.
    public func removedAccounts(for plan: Plan) -> [TrackerAccount] {
        unmappedAccounts(for: plan).filter { plan.removedTrackerIDs.contains($0.id) }
    }

    private func unmappedAccounts(for plan: Plan) -> [TrackerAccount] {
        let mapped = Set(plan.accounts.compactMap(\.tracker?.id))
        return accounts.filter { account in
            !mapped.contains(account.id) && (account.isActive || snapshot?.balances[account.id] != nil)
        }
    }
}

extension Plan {
    /// Alex's confirmation of which Spouse owns a tracker account and its Account Type. Adds the
    /// Account to the plan, or corrects it if already mapped, then refreshes the Snapshot.
    public mutating func map(_ account: TrackerAccount, owner: String, type: AccountType, using read: LedgerRead) {
        if let i = accounts.firstIndex(where: { $0.tracker?.id == account.id }) {
            accounts[i].owner = owner
            setType(type, ofAccountAt: i)
        } else {
            removedTrackerIDs.removeAll { $0 == account.id }
            accounts.append(Account(
                // A newly mapped Account follows the plan-wide default return until Alex sets its own; Cash starts at 0%.
                name: unusedAccountName(account.name), owner: owner, type: .nonRegistered, balance: 0,
                expectedReturn: defaultReturn, usesDefaultReturn: true,
                tracker: TrackerAccountRef(id: account.id, name: account.name)))
            setType(type, ofAccountAt: accounts.count - 1)
        }
        applySnapshot(from: read)
    }

    /// Fills every mapped Account's balance from the latest complete month, except one typed by hand.
    /// Once any Account comes from InvestmentTracker, Accounts neither from it nor added or edited by
    /// hand (the starter plan's placeholder) are dropped. The first Snapshot (or the one an older plan
    /// file already had) also becomes the tracking start month.
    public mutating func applySnapshot(from read: LedgerRead) {
        guard let snapshot = read.snapshot, accounts.contains(where: { $0.tracker != nil }) else { return }
        let names = Dictionary(read.accounts.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        accounts = accounts.filter { $0.tracker != nil || $0.byHand }.map { account in
            var account = account
            guard let id = account.tracker?.id else { return account }
            if !account.byHand { account.balance = snapshot.balances[id] ?? 0 }
            if let name = names[id] { account.tracker?.name = name }
            return account
        }
        // Plan-vs-Actual compares from where the plan first started, not from each new Snapshot.
        if trackingStartMonth == nil { trackingStartMonth = snapshotMonth ?? snapshot.month }
        snapshotMonth = snapshot.month
        startYear = snapshot.year
    }

    /// Hands a balance typed by hand back to InvestmentTracker.
    public mutating func followTracker(account name: String, using read: LedgerRead) {
        guard let i = accounts.firstIndex(where: { $0.name == name && $0.tracker != nil }) else { return }
        accounts[i].byHand = false
        applySnapshot(from: read)
    }
}

extension TrackerAccount {
    /// The Account Type to offer before Alex confirms: from the tax bucket, or the account's name when
    /// the bucket is the tracker's catch-all "Registered".
    public var suggestedType: AccountType {
        let bucket = taxBucket.lowercased(), name = name.lowercased()
        if bucket.contains("spousal") || name.contains("spousal") { return .spousalRRSP }
        if bucket.contains("tfsa") || name.contains("tfsa") { return .tfsa }
        if bucket.contains("fhsa") || name.contains("fhsa") { return .fhsa }
        if bucket.contains("rrif") || name.contains("rrif") { return .rrif }
        // Whole words, so "Acme Life" is not a LIF.
        let words = Set((bucket + " " + name).split { !$0.isLetter }.map(String.init))
        if words.contains("lira") || words.contains("locked") { return .lira }
        if words.contains("lif") { return .lif }
        if bucket.contains("non") { return .nonRegistered }
        if bucket.contains("regist") || bucket.contains("rrsp") || name.contains("rrsp") { return .rrsp }
        return .nonRegistered
    }

    /// The Spouse to offer before Alex confirms: the one whose name matches the tracker's owner,
    /// otherwise the Reference Spouse (for owners like "Joint").
    public func suggestedOwner(in plan: Plan) -> String {
        plan.spouses.first { $0.name.caseInsensitiveCompare(owner) == .orderedSame }?.name
            ?? plan.referenceSpouse.name
    }
}
