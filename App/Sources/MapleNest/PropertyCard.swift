import MapleNestEngine
import SwiftUI

/// Accounts and property > Property and debts: the Home (value, growth and a planned downsizing) and
/// the Mortgage (balance, rate and monthly payment).
struct PropertyCard: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        Card {
            CardTitle(title: "Property and debts",
                      subtitle: "Counted in net worth and estate; the mortgage payment comes off cash flow")
            HStack(alignment: .top, spacing: 28) {
                HomeSection()
                MortgageSection()
            }
        }
    }
}

private struct HomeSection: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Home").fontWeight(.medium)
            if let home = workspace.plan.home {
                let reference = workspace.plan.referenceSpouse
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                    GridRow {
                        Text("Value today")
                        MoneyField(label: "Home value", value: bind(\.value), width: 130).gridColumnAlignment(.trailing)
                    }
                    GridRow {
                        Text("Grows each year")
                        PercentField(label: "Home growth rate", value: bind(\.growthRate))
                    }
                    if home.downsizing == nil {
                        GridRow {
                            Text("Downsizing")
                            Button("Add downsizing") {
                                workspace.plan.home?.downsizing = Downsizing(
                                    age: max(75, reference.age(in: workspace.plan.startYear) + 1),
                                    amountReleased: (home.value * 0.3).rounded())
                            }
                            .buttonStyle(OutlineButtonStyle())
                        }
                    }
                    if let downsizing = home.downsizing {
                        GridRow {
                            Text("When \(reference.name) is")
                            LinkedAgeField(label: "Downsizing age", age: Binding(
                                get: { downsizing.age },
                                set: { workspace.plan.home?.downsizing?.age = $0 }
                            ), link: Binding(
                                get: { downsizing.ageRetirement },
                                set: { workspace.plan.home?.downsizing?.ageRetirement = $0 }
                            ), range: (reference.age(in: workspace.plan.startYear) + 1)...110)
                        }
                        GridRow {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Equity released")
                                Text("in that year's dollars").font(.system(size: 12)).foregroundStyle(Theme.ink3)
                            }
                            MoneyField(label: "Equity released by downsizing", value: Binding(
                                get: { downsizing.amountReleased },
                                set: { workspace.plan.home?.downsizing?.amountReleased = max(0, $0) }
                            ), width: 130)
                        }
                        GridRow {
                            Text("")
                            Button("Remove downsizing") { workspace.plan.home?.downsizing = nil }
                                .buttonStyle(.plain)
                                .foregroundStyle(Theme.ink2)
                        }
                    }
                }
                if home.downsizing != nil {
                    Text("Placed in your Accounts like a one-time deposit; the Home's value drops by the same amount.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.ink3)
                        .frame(maxWidth: 320, alignment: .leading)
                }
                Button("Remove home") { workspace.plan.home = nil }.buttonStyle(OutlineButtonStyle())
            } else {
                Text("No home entered.").foregroundStyle(Theme.ink3)
                Button("Add home") { workspace.plan.home = Home(value: 0, growthRate: 0.03) }
                    .buttonStyle(OutlineButtonStyle())
            }
        }
    }

    private func bind(_ keyPath: WritableKeyPath<Home, Double>) -> Binding<Double> {
        Binding(get: { workspace.plan.home?[keyPath: keyPath] ?? 0 },
                set: { workspace.plan.home?[keyPath: keyPath] = $0 })
    }
}

private struct MortgageSection: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Mortgage").fontWeight(.medium)
            if let mortgage = workspace.plan.mortgage {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                    GridRow {
                        Text("Balance today")
                        MoneyField(label: "Mortgage balance", value: bind(\.balance), width: 130)
                            .gridColumnAlignment(.trailing)
                    }
                    GridRow {
                        Text("Interest rate")
                        PercentField(label: "Mortgage interest rate", value: bind(\.rate))
                    }
                    GridRow {
                        Text("Payment a month")
                        MoneyField(label: "Mortgage monthly payment", value: bind(\.monthlyPayment), width: 130)
                    }
                }
                Text(summary(mortgage))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.ink3)
                    .monospacedDigit()
                Button("Remove mortgage") { workspace.plan.mortgage = nil }.buttonStyle(OutlineButtonStyle())
            } else {
                Text("No mortgage entered.").foregroundStyle(Theme.ink3)
                Button("Add mortgage") { workspace.plan.mortgage = Mortgage(balance: 0, rate: 0.045, monthlyPayment: 0) }
                    .buttonStyle(OutlineButtonStyle())
            }
        }
    }

    /// "$36,000 a year, paid off in 2031".
    private func summary(_ mortgage: Mortgage) -> String {
        let yearly = "\(Money.full(mortgage.monthlyPayment * 12)) a year"
        guard mortgage.balance > 0 else { return "Nothing owed" }
        guard let year = mortgage.payoffYear(from: workspace.plan.startYear) else {
            return "\(yearly), which does not cover the interest"
        }
        return "\(yearly), paid off in \(year)"
    }

    private func bind(_ keyPath: WritableKeyPath<Mortgage, Double>) -> Binding<Double> {
        Binding(get: { workspace.plan.mortgage?[keyPath: keyPath] ?? 0 },
                set: { workspace.plan.mortgage?[keyPath: keyPath] = max(0, $0) })
    }
}
