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
        var home = Home(value: 900_000, growthRate: 0.03)
        home.downsizing = Downsizing(age: 75, amountReleased: 300_000)
        home.downsizing?.ageRetirement = RetirementLink(spouse: "Alex")
        w.plan.home = home
        w.plan.mortgage = Mortgage(balance: 100_000, rate: 0.045, monthlyPayment: 2_000)
        for width in [1102, 804] {
            let pages: [(String, AnyView)] = [("accounts", AnyView(AccountsScreen())), ("saving", AnyView(SavingScreen())), ("spending", AnyView(SpendingScreen())), ("benefits", AnyView(BenefitsScreen()))]
            for (name, page) in pages {
                let v = NSHostingView(rootView: page.environment(w).foregroundStyle(Theme.ink).font(.system(size: 14)).frame(width: CGFloat(width), height: 1250, alignment: .topLeading).background(Theme.background))
                v.frame = NSRect(x: 0, y: 0, width: width, height: 1250)
                let win = NSWindow(contentRect: v.frame, styleMask: [.borderless], backing: .buffered, defer: false)
                win.isReleasedWhenClosed = false
                win.contentView = v
                win.orderFront(nil)
                try? await Task.sleep(for: .seconds(1.5))
                if let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
                    v.cacheDisplay(in: v.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\\(dir)/\\(name)-\\(width).png"))
                }
                win.close()
            }
        }
        FileManager.default.createFile(atPath: dir + "/done", contents: nil)
    }
}
'''
open(f,'w').write(s)
