# Temporary: patches the checkout so the app renders pages with made-up data to PNGs.
f='App/Sources/MapleNest/MapleNestApp.swift'; s=open(f).read()
s=s.replace('import AppKit\n','import AppKit\nimport MapleNestEngine\n',1)
s=s.replace('.onAppear { NSApp.activate() }','.onAppear { NSApp.activate(); shots(workspace) }')
s+='''
@MainActor func shots(_ w: Workspace) {
    guard let dir = ProcessInfo.processInfo.environment["SHOTS"] else { return }
    Task { @MainActor in
        var p = w.plan
        p.spouses[0].name = "Alex"; p.spouses[1].name = "Sam"
        p.accounts = [("Sun Life DCPP", AccountType.rrsp, "Alex"), ("Alex LIRA (former employer)", .lira, "Alex"), ("Joint investing", .nonRegistered, "Alex"), ("Sam spousal", .spousalRRSP, "Sam"), ("Sam TFSA", .tfsa, "Sam")].map {
            Account(name: $0.0, owner: $0.2, type: $0.1, balance: 153_616.67, expectedReturn: 0.055, usesDefaultReturn: $0.1 != .tfsa) }
        p.recurringContributions = [RecurringContribution(name: "Savings", amount: 2_000, frequency: .monthly, spouse: "Alex"), RecurringContribution(name: "Bonus", amount: 5_000, frequency: .yearly, spouse: "Sam")]
        p.recurringContributions[1].start = CalendarDate(2028, 12, 1); p.recurringContributions[1].end = CalendarDate(2031, 12, 1)
        p.spendingPhases = [SpendingPhase(name: "gogo", fromAge: 62, toAge: 65, yearlyTarget: 115_000), SpendingPhase(name: "Slow-go", fromAge: 66, toAge: 72, yearlyTarget: 30_000), SpendingPhase(name: "No-go", fromAge: 73, toAge: 95, yearlyTarget: 20_000)]
        p.spendingPhases[0].fromRetirement = RetirementLink(spouse: "Alex")
        p.spendingGoals = [SpendingGoal(name: "Travel", amount: 10_000, fromAge: 63, toAge: 72, everyYears: 1), SpendingGoal(name: "Car", amount: 40_000, fromAge: 64, toAge: 80, everyYears: 8), SpendingGoal(name: "Wedding", amount: 20_000, fromAge: 66)]
        p.oneTimeEvents = [OneTimeEvent(name: "Inheritance", date: CalendarDate(2031, 1, 1), amount: 50_000, direction: .moneyIn), OneTimeEvent(name: "Severance", date: CalendarDate(2032, 7, 1), amount: 80_000, direction: .moneyIn, account: "Joint investing"), OneTimeEvent(name: "Roof", date: CalendarDate(2030, 1, 1), amount: 25_000, direction: .moneyOut)]
        p.oneTimeEvents[1].dateRetirement = RetirementLink(spouse: "Alex")
        w.plan = p
        try? await Task.sleep(for: .seconds(3))
        guard let win = NSApp.windows.first(where: { $0.contentView != nil && $0.frame.width > 500 }) else { return }
        for width in [1400, 1100] {
            win.setFrame(NSRect(x: 0, y: 0, width: width, height: 1100), display: true)
            for screen in [Screen.accounts, .saving, .spending, .benefits] {
                w.screen = screen
                try? await Task.sleep(for: .seconds(1.5))
                let v = win.contentView!
                if let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
                    v.cacheDisplay(in: v.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\\(dir)/\\(screen.rawValue)-\\(width).png"))
                }
            }
        }
        FileManager.default.createFile(atPath: dir + "/done", contents: nil)
    }
}
'''
open(f,'w').write(s)
