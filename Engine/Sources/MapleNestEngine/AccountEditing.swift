import Foundation

/// Adding, changing and removing Accounts by hand, for balances no other app supplies. Accounts are
/// identified by name, which these keep unique.
extension Plan {
    /// Adds an empty Account following the default return, and returns its name.
    public mutating func addAccount(owner: String, type: AccountType) -> String {
        let name = unusedAccountName("New account")
        var account = Account(name: name, owner: owner, type: type, balance: 0,
                              expectedReturn: type.startsAtDefaultReturn ? defaultReturn : 0,
                              usesDefaultReturn: type.startsAtDefaultReturn)
        account.byHand = true
        accounts.append(account)
        return name
    }

    /// Changes an Account's type. Becoming Cash replaces the default return with 0%, and leaving Cash
    /// takes the default return back if the 0% was never changed. A return Alex typed is kept.
    public mutating func setType(_ type: AccountType, ofAccountAt i: Int) {
        guard accounts.indices.contains(i), accounts[i].type != type else { return }
        if type == .cash, accounts[i].usesDefaultReturn {
            accounts[i].usesDefaultReturn = false
            accounts[i].expectedReturn = 0
        } else if accounts[i].type == .cash, !accounts[i].usesDefaultReturn, accounts[i].expectedReturn == 0 {
            accounts[i].usesDefaultReturn = true
            accounts[i].expectedReturn = defaultReturn
        }
        accounts[i].type = type
    }

    /// `base`, or "base 2", "base 3" and so on if an Account already has that name.
    public func unusedAccountName(_ base: String) -> String {
        var name = base, n = 2
        while accounts.contains(where: { $0.name == name }) {
            name = "\(base) \(n)"
            n += 1
        }
        return name
    }

    /// Sets a balance typed by hand. The same balance again changes nothing.
    public mutating func setBalance(_ balance: Double, ofAccount name: String) {
        guard let i = accounts.firstIndex(where: { $0.name == name }) else { return }
        let balance = max(0, balance)
        guard balance != accounts[i].balance else { return }
        accounts[i].balance = balance
        accounts[i].byHand = true
    }

    /// Renames an Account, along with the One-time Events tied to it. A blank or taken name is refused.
    public mutating func renameAccount(_ name: String, to newName: String) {
        let newName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !newName.isEmpty, !accounts.contains(where: { $0.name == newName }),
              let i = accounts.firstIndex(where: { $0.name == name }) else { return }
        accounts[i].name = newName
        // An Account not from the tracker is now Alex's own, not the starter placeholder.
        if accounts[i].tracker == nil { accounts[i].byHand = true }
        for e in oneTimeEvents.indices where oneTimeEvents[e].account == name {
            oneTimeEvents[e].account = newName
        }
    }

    /// Removes an Account, remembering a tracker account so it does not come back.
    public mutating func removeAccount(named name: String) {
        guard let i = accounts.firstIndex(where: { $0.name == name }) else { return }
        if let id = accounts[i].tracker?.id, !removedTrackerIDs.contains(id) { removedTrackerIDs.append(id) }
        accounts.remove(at: i)
        for e in oneTimeEvents.indices where oneTimeEvents[e].account == name {
            oneTimeEvents[e].account = nil
        }
    }
}
