import MapleNestEngine
import SwiftUI

/// Decisions > CPP and OAS timing: one Spouse's grid of CPP start ages (rows) against OAS start ages
/// (columns), each cell the plan re-run at those ages and shown as a change against the plan's
/// current ages. Picking a cell shows all three changes and can adopt its ages into the plan.
struct TimingScreen: View {
    @Environment(Workspace.self) private var workspace
    @State private var spouse = 0
    @State private var measure: HeadlineMeasure = .estate
    @State private var picked: StartAges?

    var body: some View {
        let names = workspace.plan.spouses.map(\.name)
        // The pick can be left over from before a Spouse was removed.
        let spouse = min(self.spouse, names.count - 1)
        VStack(alignment: .leading, spacing: 14) {
            ScreenTitle(
                title: "CPP and OAS timing",
                lead: "Each cell re-runs the plan with that CPP and OAS start age, choosing the best withdrawal strategy again, and shows the change against today's start ages. Pick a cell to see it and adopt it."
            )
            HStack(spacing: 16) {
                if names.count > 1 {
                    filter("Spouse") {
                        Segmented(options: names.indices.map { ($0, names[$0]) }, selection: self.$spouse, label: "Spouse")
                    }
                }
                filter("Measure") {
                    Segmented(options: TimingGrid.measures.map { ($0, TimingFormat.title($0)) }, selection: $measure,
                              label: "Show the change in")
                }
                Spacer()
            }
            if let grid = workspace.timingGrid(spouse: spouse) {
                // The detail sits beside the grid, so picking a cell and reading it needs no scrolling.
                HStack(alignment: .top, spacing: 14) {
                    Card {
                        CardTitle(title: "\(names[spouse])'s start ages",
                                  subtitle: "Rows are CPP start ages, columns OAS start ages. The outlined cell is the plan today; ★ is the best for the plan's goal.")
                        gridTable(grid)
                        colourKey.padding(.top, 12)
                    }
                    if let ages = picked ?? grid.best?.startAges, let cell = grid.cell(ages) {
                        detail(cell, grid: grid, name: names[spouse])
                            .frame(width: 320)
                    }
                }
            } else {
                Card {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text("Re-running the plan for all 66 pairs of start ages…").foregroundStyle(Theme.ink2)
                    }
                    .frame(maxWidth: .infinity, minHeight: 200)
                }
            }
        }
        .onChange(of: self.spouse) { picked = nil }
    }

    /// A small caption above a filter control.
    private func filter<Control: View>(_ title: String, @ViewBuilder control: () -> Control) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 12)).foregroundStyle(Theme.ink3)
            control()
        }
    }

    /// What the cell colours mean.
    private var colourKey: some View {
        HStack(spacing: 16) {
            keyItem("Better than today", TimingFormat.background(.favourable), TimingFormat.color(.favourable))
            keyItem("Worse than today", TimingFormat.background(.unfavourable), TimingFormat.color(.unfavourable))
            keyItem("About the same", TimingFormat.background(.same), Theme.ink2)
        }
        .font(.system(size: 12))
        .foregroundStyle(Theme.ink2)
    }

    private func keyItem(_ title: String, _ fill: Color, _ stroke: Color) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3).fill(fill)
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(stroke.opacity(0.5)))
                .frame(width: 14, height: 14)
            Text(title)
        }
    }

    private func gridTable(_ grid: TimingGrid) -> some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            GridRow {
                Text("CPP \\ OAS").font(.system(size: 12)).foregroundStyle(Theme.ink3)
                ForEach(grid.oasAges, id: \.self) { oas in
                    Text("\(oas)").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.ink2)
                }
            }
            ForEach(grid.cppAges, id: \.self) { cpp in
                GridRow {
                    Text("\(cpp)").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.ink2)
                    ForEach(grid.oasAges, id: \.self) { oas in
                        cellView(grid, StartAges(cpp: cpp, oas: oas))
                    }
                }
            }
        }
        .monospacedDigit()
    }

    private func cellView(_ grid: TimingGrid, _ ages: StartAges) -> some View {
        let cell = grid.cell(ages)!
        let change = cell.changes(from: grid.baseline, in: workspace.dollars).first { $0.measure == measure }!
        let isCurrent = ages == grid.current
        let isPicked = ages == (picked ?? grid.best?.startAges)
        return Button {
            picked = ages
        } label: {
            HStack(spacing: 2) {
                if ages == grid.best?.startAges { Text("★").font(.system(size: 10)) }
                Text(isCurrent ? "today" : TimingFormat.change(change))
            }
            .font(.system(size: 12, weight: isPicked ? .semibold : .regular))
            .foregroundStyle(TimingFormat.color(change.verdict))
            .frame(maxWidth: .infinity, minHeight: 28)
            .background(TimingFormat.background(change.verdict), in: RoundedRectangle(cornerRadius: 5))
            .overlay {
                RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(isCurrent ? Theme.ink : isPicked ? Theme.series[0] : .clear, lineWidth: 1.5)
            }
        }
        .buttonStyle(.plain)
        .help("CPP at \(ages.cpp), OAS at \(ages.oas)")
        .accessibilityLabel("CPP at \(ages.cpp), OAS at \(ages.oas): \(isCurrent ? "today's start ages" : TimingFormat.change(change))")
    }

    private func detail(_ cell: TimingCell, grid: TimingGrid, name: String) -> some View {
        let changes = cell.changes(from: grid.baseline, in: workspace.dollars)
        let numbers = cell.numbers(in: workspace.dollars)
        return Card {
            CardTitle(title: "CPP at \(cell.startAges.cpp), OAS at \(cell.startAges.oas)",
                      subtitle: cell.startAges == grid.current
                          ? "\(name)'s start ages in the plan today."
                          : "Against \(name)'s start ages today: CPP at \(grid.current.cpp), OAS at \(grid.current.oas).")
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                ForEach(changes, id: \.measure) { change in
                    GridRow {
                        Text(TimingFormat.title(change.measure)).foregroundStyle(Theme.ink2)
                        Text(TimingFormat.value(numbers[change.measure], change.measure)).fontWeight(.medium)
                            .gridColumnAlignment(.trailing)
                        Text(TimingFormat.change(change)).foregroundStyle(TimingFormat.color(change.verdict))
                            .gridColumnAlignment(.trailing)
                    }
                }
            }
            .font(.system(size: 13))
            .monospacedDigit()
            if cell.startAges != grid.current {
                Button("Adopt these start ages") {
                    workspace.plan = workspace.plan.withStartAges(cell.startAges, forSpouse: grid.spouse)
                    picked = nil
                }
                .buttonStyle(PrimaryButtonStyle())
                .help("Sets \(name)'s CPP start age to \(cell.startAges.cpp) and OAS Start Age to \(cell.startAges.oas)")
                .padding(.top, 14)
            }
        }
    }
}

/// Words and colours for the timing grid.
enum TimingFormat {
    static func title(_ measure: HeadlineMeasure) -> String {
        switch measure {
        case .estate: "After-tax estate"
        case .lifetimeTax: "Lifetime tax"
        case .fundedPercent: "Plan funded"
        case .successRate: "Success rate"
        case .yearsShort: "Years short"
        }
    }

    static func value(_ value: Double?, _ measure: HeadlineMeasure) -> String {
        guard let value else { return "—" }
        return measure == .fundedPercent ? Headline.percent(value) : Money.full(value)
    }

    /// The change with its sign, e.g. +$12k, −$3k or +2 pts; "same" within a dollar or a tenth of a percent.
    static func change(_ change: HeadlineChange) -> String {
        guard let delta = change.change else { return "—" }
        if change.verdict == .same { return "same" }
        let sign = delta > 0 ? "+" : "−"
        if change.measure == .fundedPercent {
            let points = abs(delta * 100)
            return sign + (points < 1 ? String(format: "%.1f", points) : "\(Int(points.rounded()))") + " pts"
        }
        return sign + Money.short(abs(delta))
    }

    static func color(_ verdict: HeadlineChange.Verdict) -> Color {
        switch verdict {
        case .favourable: CheckInFormat.good
        case .unfavourable: CheckInFormat.bad
        case .same, .notCompared: Theme.ink2
        }
    }

    static func background(_ verdict: HeadlineChange.Verdict) -> Color {
        switch verdict {
        case .favourable: CheckInFormat.goodBackground
        case .unfavourable: CheckInFormat.badBackground
        case .same, .notCompared: Theme.background
        }
    }
}
