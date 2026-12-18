import MapleNestEngine
import SwiftUI

/// Your plan > Income (CPP, OAS, pensions): each Spouse's CPP Estimate and start age, OAS Start Age and
/// residence years, and an optional Workplace Pension, with the yearly amounts they give.
struct BenefitsScreen: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ScreenTitle(
                title: "Income (CPP, OAS, pensions)",
                lead: "Type the estimates from your Service Canada account. Start ages can be anywhere from 60 to 70 for CPP and 65 to 70 for OAS."
            )
            HStack(alignment: .top, spacing: 14) {
                ForEach(workspace.plan.spouses.indices, id: \.self) { BenefitsCard(index: $0) }
            }
            LifetimeBenefitsCard()
        }
    }
}

private struct BenefitsCard: View {
    @Environment(Workspace.self) private var workspace
    let index: Int

    var body: some View {
        @Bindable var workspace = workspace
        let spouse = workspace.plan.spouses[index]
        let rules = Rules.rules2026.benefits
        let name = spouse.name
        Card {
            CardTitle(title: name,
                      subtitle: "CPP estimate at 65 from My Service Canada Account. The most anyone gets at 65 in 2026 is \(Money.full(rules.cppMaximumAt65.value)) a year.")
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                GridRow {
                    Text("CPP estimate at 65, a year")
                    MoneyField(label: "\(name)'s CPP Estimate", value: $workspace.plan.spouses[index].cppEstimate, width: 130)
                        .gridColumnAlignment(.trailing)
                }
                GridRow {
                    Text("CPP starts at")
                    LinkedAgeField(label: "\(name)'s CPP start age", age: $workspace.plan.spouses[index].cppStartAge,
                                   link: $workspace.plan.spouses[index].cppRetirement,
                                   range: Int(rules.cppEarliestStartAge.value)...Int(rules.cppLatestStartAge.value))
                }
                GridRow {
                    Text("OAS starts at")
                    LinkedAgeField(label: "\(name)'s OAS Start Age", age: $workspace.plan.spouses[index].oasStartAge,
                                   link: $workspace.plan.spouses[index].oasRetirement,
                                   range: Int(rules.oasEarliestStartAge.value)...Int(rules.oasLatestStartAge.value))
                }
                GridRow {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Years in Canada after 18")
                        Text("40 or more earns full OAS").font(.system(size: 12)).foregroundStyle(Theme.ink3)
                    }
                    NumberStepper(label: "\(name)'s years of Canadian residence",
                                  value: $workspace.plan.spouses[index].oasResidenceYears, range: 0...60)
                }
                // The pension block always takes four rows, so both spouses' columns line up.
                let hasPension = spouse.workplacePension != nil
                let pension = Binding<WorkplacePension>(
                    get: { workspace.plan.spouses[index].workplacePension ?? WorkplacePension(yearlyAmount: 0, startAge: 65) },
                    set: { workspace.plan.spouses[index].workplacePension = $0 })
                if hasPension {
                    GridRow {
                        Text("Pension a year, before tax")
                        MoneyField(label: "\(name)'s Workplace Pension a year", value: pension.yearlyAmount, width: 130)
                    }
                } else {
                    GridRow {
                        Text("Workplace pension")
                        Button("Add workplace pension") {
                            workspace.plan.spouses[index].workplacePension = WorkplacePension(yearlyAmount: 20_000, startAge: 65)
                        }
                        .buttonStyle(OutlineButtonStyle())
                    }
                }
                // These three rows stay in place (hidden) when only the other spouse has a pension, so the
                // columns keep the same height; with no pension at all they are left out.
                let anyPension = workspace.plan.spouses.contains { $0.workplacePension != nil }
                if anyPension {
                GridRow {
                    Text("Pension starts at").opacity(hasPension ? 1 : 0)
                    LinkedAgeField(label: "\(name)'s Workplace Pension start age", age: pension.startAge,
                                   link: pension.startRetirement, range: 50...75)
                        .opacity(hasPension ? 1 : 0)
                        .allowsHitTesting(hasPension)
                        .accessibilityHidden(!hasPension)
                }
                GridRow {
                    Text("Increases").opacity(hasPension ? 1 : 0)
                    QuietMenu(label: "\(name)'s Workplace Pension rises with inflation",
                              options: [(false, "Fixed amount"), (true, "Rises with inflation")],
                              selection: pension.indexed)
                        .opacity(hasPension ? 1 : 0)
                        .allowsHitTesting(hasPension)
                        .accessibilityHidden(!hasPension)
                }
                GridRow {
                    Text("")
                    Button("Remove pension") { workspace.plan.spouses[index].workplacePension = nil }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.ink2)
                        .opacity(hasPension ? 1 : 0)
                        .allowsHitTesting(hasPension)
                        .accessibilityHidden(!hasPension)
                }
                }
            }
            Rectangle().fill(Theme.line).frame(height: 1).padding(.vertical, 12)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                amountRow("CPP a year from \(spouse.cppStartAge)", spouse.yearlyCPP(rules: rules))
                amountRow("OAS a year from \(spouse.oasStartAge)", spouse.yearlyOAS(rules: rules))
                if let pension = spouse.workplacePension {
                    amountRow("Workplace pension from \(pension.startAge)", pension.yearlyAmount)
                } else {
                    GridRow {
                        Text("Workplace pension").foregroundStyle(Theme.ink2)
                        Text("None").foregroundStyle(Theme.ink3).gridColumnAlignment(.trailing)
                    }
                }
            }
            .monospacedDigit()
            Text("Today's dollars, before tax. OAS rises 10% from 75.")
                .font(.system(size: 12)).foregroundStyle(Theme.ink3).padding(.top, 8)
        }
    }

    private func amountRow(_ label: String, _ amount: Double) -> some View {
        GridRow {
            Text(label).foregroundStyle(Theme.ink2)
            Text(Money.full(amount)).fontWeight(.medium).gridColumnAlignment(.trailing)
        }
    }
}

/// Lifetime CPP, OAS and pensions with this plan's start ages.
private struct LifetimeBenefitsCard: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let years = workspace.projection.years
        let benefits = years.flatMap(\.benefits)
        Card {
            CardTitle(title: "Lifetime government benefits", subtitle: "With this plan's start ages, in the dollars chosen above")
            Grid(alignment: .leading, horizontalSpacing: 40, verticalSpacing: 6) {
                row("Lifetime CPP", benefits.reduce(0) { $0 + $1.cpp })
                row("Lifetime OAS", benefits.reduce(0) { $0 + $1.oas })
                row("Lifetime workplace pensions", benefits.reduce(0) { $0 + $1.workplacePension })
            }
            .monospacedDigit()
        }
    }

    private func row(_ label: String, _ amount: Double) -> some View {
        GridRow {
            Text(label).foregroundStyle(Theme.ink2)
            Text(Money.full(amount)).fontWeight(.medium).gridColumnAlignment(.trailing)
        }
    }
}
