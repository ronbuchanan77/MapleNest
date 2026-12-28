import Testing
@testable import MapleNestEngine

private func year(_ balances: [(String, String, AccountType, Double)]) -> ProjectionYear {
    ProjectionYear(year: 2026, ages: [52, 50],
                   balances: balances.map { AccountBalance(accountName: $0.0, owner: $0.1, type: $0.2, amount: $0.3) },
                   taxes: [])
}

private let mixed = year([
    ("Alex Cash", "Alex", .nonRegistered, 1),
    ("Alex TFSA", "Alex", .tfsa, 2),
    ("Alex RRSP", "Alex", .rrsp, 4),
    ("Pat Spousal", "Pat", .spousalRRSP, 8),
    ("Pat RRIF", "Pat", .rrif, 16),
    ("Alex LIRA", "Alex", .lira, 32),
    ("Alex LIF", "Alex", .lif, 64),
    ("Pat FHSA", "Pat", .fhsa, 128),
    ("Pat TFSA", "Pat", .tfsa, 256),
])

@Test func everyRegisteredAccountTypeGroupsWithRRSPs() {
    for type in AccountType.allCases {
        let expected: AccountGroup = switch type {
        case .rrsp, .spousalRRSP, .rrif, .lira, .lif: .rrsp
        case .tfsa: .tfsa
        case .fhsa, .nonRegistered, .cash: .other
        }
        #expect(AccountGroup(type) == expected, "\(type.rawValue)")
    }
}

@Test func groupsComeInRRSPTFSAOtherOrderAndKeepEveryAccountInPlanOrder() {
    #expect(mixed.groups() == [.rrsp, .tfsa, .other])
    #expect(mixed.balances(in: .rrsp).map(\.accountName)
            == ["Alex RRSP", "Pat Spousal", "Pat RRIF", "Alex LIRA", "Alex LIF"])
    #expect(mixed.balances(in: .tfsa).map(\.accountName) == ["Alex TFSA", "Pat TFSA"])
    #expect(mixed.balances(in: .other).map(\.accountName) == ["Alex Cash", "Pat FHSA"])
}

@Test func groupTotalsAddUpToTheAccountsTotal() {
    #expect(mixed.total(of: .rrsp) == 124)
    #expect(mixed.total(of: .tfsa) == 258)
    #expect(mixed.total(of: .other) == 129)
    #expect(mixed.groups().reduce(0) { $0 + mixed.total(of: $1) } == mixed.accountsTotal)
}

@Test func oneSpousesViewGroupsAndTotalsOnlyTheirAccounts() {
    #expect(mixed.groups(owner: "Pat") == [.rrsp, .tfsa, .other])
    #expect(mixed.balances(in: .rrsp, owner: "Pat").map(\.accountName) == ["Pat Spousal", "Pat RRIF"])
    #expect(mixed.total(of: .rrsp, owner: "Pat") == 24)
    #expect(mixed.total(of: .other, owner: "Pat") == 128)
}

@Test func groupsWithoutAccountsAreLeftOut() {
    #expect(year([("Alex TFSA", "Alex", .tfsa, 0)]).groups() == [.tfsa])
    #expect(year([]).groups().isEmpty)
}
