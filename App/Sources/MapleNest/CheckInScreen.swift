import Charts
import MapleNestEngine
import MapleNestTracker
import SwiftUI

/// Tracking > Monthly check-in: the latest complete month's Actuals against the baseline Projection,
/// its history and the breakdown by Account, Spouse and Account Type. Amounts are the tracker's own
/// dollars, whatever the dollars toggle says, because Actuals are.
struct CheckInScreen: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let check = workspace.planVsActual
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom, spacing: 16) {
                ScreenTitle(title: "Monthly check-in", lead: lead(check?.latest))
                Spacer()
                if let check, check.latest != nil {
                    TrackingStartPicker(check: check)
                    Button("Export CSV…") { workspace.exportPlanVsActualCSV() }
                        .buttonStyle(OutlineButtonStyle())
                }
                Button("Refresh") { workspace.refreshTracker() }
                    .buttonStyle(OutlineButtonStyle())
                    .help("Read InvestmentTracker's monthly balances again")
            }
            CheckInNotices(check: check)
            if let check, let latest = check.latest {
                HStack(alignment: .top, spacing: 14) {
                    StatusCard(latest: latest)
                    DifferenceCard(latest: latest)
                    LastTwelveCard(months: check.months)
                }
                Card {
                    Text("Actual against plan").font(.system(size: 14, weight: .semibold))
                    Text("Every complete month since \(TrackerMonthName.long(check.startMonth ?? latest.month))")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.ink2)
                        .padding(.bottom, 8)
                    CheckInChart(months: check.months)
                        .frame(height: 280)
                }
                BreakdownTable(title: "By account", lines: latest.accounts, total: latest.total, showsOwner: true)
                HStack(alignment: .top, spacing: 14) {
                    if latest.spouses.count > 1 {
                        BreakdownTable(title: "By spouse", lines: latest.spouses, total: latest.total, showsOwner: false)
                    }
                    BreakdownTable(title: "By account type", lines: latest.accountTypes, total: latest.total,
                                   showsOwner: false)
                }
            } else {
                CheckInEmptyState(text: emptyText, needsFile: workspace.tracker.lastGoodRead == nil)
            }
        }
    }

    private func lead(_ latest: CheckInMonth?) -> String {
        let month = latest.map { "\(TrackerMonthName.long($0.month)) balances" } ?? "Balances"
        return "\(month) from InvestmentTracker against the baseline plan, \(workspace.baselineName). On track means at or above plan."
    }

    private var emptyText: String {
        if workspace.tracker.lastGoodRead == nil {
            return "InvestmentTracker hasn't been read yet, so there is nothing to compare."
        }
        if !workspace.plan.accounts.contains(where: { $0.tracker != nil }) {
            return "Add your InvestmentTracker accounts to the plan on Accounts and property to start the check-in."
        }
        return "No complete month in InvestmentTracker to compare yet."
    }
}

/// The check-in before there is anything to compare: what it does and, when no ledger has been read,
/// a button to choose InvestmentTracker's file.
private struct CheckInEmptyState: View {
    @Environment(Workspace.self) private var workspace
    let text: String
    let needsFile: Bool

    var body: some View {
        Card {
            VStack(spacing: 10) {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 28))
                    .foregroundStyle(Theme.ink3)
                Text(needsFile ? "Check-in isn't set up yet" : "Nothing to compare yet")
                    .font(.system(size: 15, weight: .semibold))
                Text("Each month, the check-in compares your real balances from InvestmentTracker with the baseline plan and says whether you are on track.")
                    .foregroundStyle(Theme.ink2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
                Text(text)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.ink2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
                if needsFile {
                    Button("Choose InvestmentTracker file…") { workspace.chooseLedger() }
                        .buttonStyle(PrimaryButtonStyle())
                        .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 220)
        }
    }
}

/// Incomplete months, flagged and left out, and any problem with the latest read.
private struct CheckInNotices: View {
    @Environment(Workspace.self) private var workspace
    let check: PlanVsActual?

    var body: some View {
        let incomplete = check?.incompleteMonths ?? []
        if let problem = workspace.tracker.problem {
            notice(PlainProblem.tracker(problem).text, help: problem)
        }
        if !incomplete.isEmpty {
            let names = incomplete.map(TrackerMonthName.long).formatted(.list(type: .and))
            let verb = incomplete.count == 1 ? "is" : "are"
            notice("\(names) \(verb) incomplete in InvestmentTracker, so \(incomplete.count == 1 ? "it is" : "they are") left out of the check-in.")
        }
    }

    private func notice(_ text: String, help: String? = nil) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
            Text(text)
            Spacer(minLength: 0)
        }
        .font(.system(size: 13))
        .foregroundStyle(Theme.warn)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Theme.warnBackground, in: RoundedRectangle(cornerRadius: 8))
        .help(help ?? "")
    }
}

/// Which complete month the comparison starts from. Defaults to the plan's first Snapshot.
private struct TrackingStartPicker: View {
    @Environment(Workspace.self) private var workspace
    let check: PlanVsActual

    var body: some View {
        let complete = workspace.tracker.lastGoodRead?.months.filter(\.isComplete).map(\.month) ?? []
        Menu {
            ForEach(complete.reversed(), id: \.self) { month in
                Button(TrackerMonthName.long(month)) { workspace.setTrackingStart(month) }
            }
        } label: {
            HStack(spacing: 8) {
                Text("Since \(TrackerMonthName.long(check.startMonth ?? ""))")
                    .font(.system(size: 13, weight: .medium))
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.ink2)
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 30)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.line2))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("The month the baseline plan starts from")
        .accessibilityLabel("Tracking since")
    }
}

private struct StatusCard: View {
    let latest: CheckInMonth

    var body: some View {
        Card {
            Text("Status").foregroundStyle(Theme.ink3)
            HStack(spacing: 10) {
                Text(latest.total.status.rawValue)
                    .font(.system(size: 26, weight: .semibold))
                StatusPill(comparison: latest.total, ahead: true)
            }
        }
    }
}

private struct DifferenceCard: View {
    let latest: CheckInMonth

    var body: some View {
        let total = latest.total
        Card {
            Text("Actual vs plan").foregroundStyle(Theme.ink3)
            Text(CheckInFormat.signed(total.difference))
                .font(.system(size: 26, weight: .semibold))
            Text(CheckInFormat.percentText(total))
                .foregroundStyle(Theme.ink3)
        }
        .monospacedDigit()
    }
}

private struct LastTwelveCard: View {
    let months: [CheckInMonth]

    var body: some View {
        let recent = months.suffix(12)
        let onTrack = recent.filter { $0.total.status == .onTrack }.count
        Card {
            Text(recent.count == 12 ? "Last 12 months" : "Since tracking started").foregroundStyle(Theme.ink3)
            Text("\(onTrack) of \(recent.count) on track")
                .font(.system(size: 26, weight: .semibold))
        }
        .monospacedDigit()
    }
}

/// "On track" in green or "Behind" in red; `ahead` says "Ahead" instead of "On track", as in the
/// prototype's status card.
struct StatusPill: View {
    let comparison: Comparison
    var ahead = false

    var body: some View {
        let onTrack = comparison.status == .onTrack
        HStack(spacing: 5) {
            if onTrack { Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)) }
            Text(onTrack ? (ahead ? "Ahead" : "On track") : "Behind")
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(onTrack ? CheckInFormat.good : CheckInFormat.bad)
        .padding(.horizontal, 10)
        .padding(.vertical, 3)
        .background(onTrack ? CheckInFormat.goodBackground : CheckInFormat.badBackground, in: Capsule())
    }
}

/// Actuals as a solid line against the plan as a dashed one. A hollow red point marks a month behind.
private struct CheckInChart: View {
    let months: [CheckInMonth]
    @State private var selected: Date?

    private struct Point: Identifiable {
        let month: CheckInMonth
        let date: Date
        var id: String { month.month }
    }

    private var points: [Point] {
        months.map { Point(month: $0, date: CheckInFormat.date($0.month)) }
    }

    var body: some View {
        let points = points
        let hovered = selected.flatMap { date in
            points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
        }
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 14) {
                legendLine("Actual", Theme.series[0], dashed: false)
                legendLine("Plan", Theme.ink3, dashed: true)
                HStack(spacing: 6) {
                    Circle().strokeBorder(CheckInFormat.bad, lineWidth: 2).frame(width: 10, height: 10)
                    Text("Behind that month")
                }
            }
            .font(.system(size: 12.5))
            .foregroundStyle(Theme.ink2)
            Chart {
                ForEach(points) { p in
                    LineMark(x: .value("Month", p.date, unit: .month), y: .value("Plan", p.month.total.projection),
                             series: .value("Series", "Plan"))
                        .foregroundStyle(Theme.ink3)
                        .lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
                }
                ForEach(points) { p in
                    LineMark(x: .value("Month", p.date, unit: .month), y: .value("Actual", p.month.total.actual),
                             series: .value("Series", "Actual"))
                        .foregroundStyle(Theme.series[0])
                        .lineStyle(StrokeStyle(lineWidth: 2))
                }
                ForEach(points) { p in
                    let onTrack = p.month.total.status == .onTrack
                    PointMark(x: .value("Month", p.date, unit: .month), y: .value("Actual", p.month.total.actual))
                        .symbol {
                            Circle()
                                .fill(onTrack ? Theme.series[0] : Color.white)
                                .strokeBorder(onTrack ? Color.white : CheckInFormat.bad, lineWidth: 2)
                                .frame(width: 10, height: 10)
                        }
                }
                if let hovered {
                    RuleMark(x: .value("Month", hovered.date, unit: .month))
                        .foregroundStyle(Theme.ink.opacity(0.12))
                        .annotation(position: .top, overflowResolution: .init(x: .fit, y: .disabled)) {
                            Tooltip(month: hovered.month)
                        }
                }
            }
            .chartXSelection(value: $selected)
            .chartYScale(domain: .automatic(includesZero: false))
            .chartXAxis {
                AxisMarks(values: .stride(by: .month, count: max(1, points.count / 12))) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated))
                        .foregroundStyle(Theme.ink3)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine().foregroundStyle(Theme.gridLine)
                    AxisValueLabel {
                        Text(Money.short(value.as(Double.self) ?? 0)).foregroundStyle(Theme.ink3)
                    }
                }
            }
        }
    }

    private func legendLine(_ title: String, _ color: Color, dashed: Bool) -> some View {
        HStack(spacing: 6) {
            Path { path in
                path.move(to: CGPoint(x: 0, y: 1))
                path.addLine(to: CGPoint(x: 14, y: 1))
            }
            .stroke(color, style: StrokeStyle(lineWidth: 2, dash: dashed ? [4, 3] : []))
            .frame(width: 14, height: 2)
            Text(title)
        }
    }
}

private struct Tooltip: View {
    let month: CheckInMonth

    var body: some View {
        let total = month.total
        VStack(alignment: .leading, spacing: 3) {
            Text(TrackerMonthName.long(month.month)).fontWeight(.semibold).padding(.bottom, 2)
            row("Actual", Money.full(total.actual))
            row("Plan", Money.full(total.projection))
            row(total.difference >= 0 ? "Ahead" : "Behind", Money.full(abs(total.difference)))
        }
        .tooltipCard()
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
            Spacer(minLength: 14)
            Text(value).fontWeight(.semibold)
        }
    }
}

/// One breakdown of the latest month, with a total row.
private struct BreakdownTable: View {
    let title: String
    let lines: [CheckInLine]
    let total: Comparison
    let showsOwner: Bool

    var body: some View {
        Card {
            Text(title).font(.system(size: 14, weight: .semibold)).padding(.bottom, 6)
            Grid(alignment: .trailing, horizontalSpacing: 16, verticalSpacing: 0) {
                GridRow {
                    header(title == "By account" ? "Account" : title == "By spouse" ? "Spouse" : "Account type")
                        .gridColumnAlignment(.leading)
                    if showsOwner {
                        header("Owner").gridColumnAlignment(.leading)
                        header("Type").gridColumnAlignment(.leading)
                    }
                    header("Actual")
                    header("Plan")
                    header("Difference")
                    header("Status")
                }
                .padding(.vertical, 8)
                Rectangle().fill(Theme.line2).frame(height: 1).gridCellUnsizedAxes(.horizontal)
                ForEach(lines.indices, id: \.self) { i in
                    let line = lines[i]
                    GridRow {
                        Text(line.name)
                        if showsOwner {
                            Text(line.owner ?? "")
                            Text(line.type?.rawValue ?? "")
                        }
                        Text(Money.full(line.comparison.actual))
                        Text(Money.full(line.comparison.projection))
                        Text(CheckInFormat.signed(line.comparison.difference))
                        StatusPill(comparison: line.comparison)
                    }
                    .padding(.vertical, 8)
                    Rectangle().fill(Theme.line).frame(height: 1).gridCellUnsizedAxes(.horizontal)
                }
                GridRow {
                    Text("Total")
                    if showsOwner {
                        Text("")
                        Text("")
                    }
                    Text(Money.full(total.actual))
                    Text(Money.full(total.projection))
                    Text(CheckInFormat.signed(total.difference))
                    Text("")
                }
                .fontWeight(.semibold)
                .padding(.vertical, 8)
            }
            .font(.system(size: 13.5))
            .monospacedDigit()
        }
    }

    private func header(_ text: String) -> some View {
        Text(text).fontWeight(.medium).foregroundStyle(Theme.ink2)
    }
}

enum CheckInFormat {
    static let good = Color(hex: 0x0A7D33)
    static let goodBackground = Color(hex: 0xE3F5E9)
    static let bad = Color(hex: 0xC4271B)
    static let badBackground = Color(hex: 0xFDE8E6)

    /// "+$1,050" or "−$500".
    static func signed(_ value: Double) -> String {
        (value >= 0 ? "+" : "") + Money.full(value)
    }

    /// "1.0% above" or "0.9% below".
    static func percentText(_ comparison: Comparison) -> String {
        guard let percent = comparison.percent else { return "No plan amount to compare with" }
        return String(format: "%.1f%% ", abs(percent) * 100) + (percent >= 0 ? "above" : "below")
    }

    /// The first of the month, for the chart's time axis.
    static func date(_ month: String) -> Date {
        let parts = month.split(separator: "-").compactMap { Int($0) }
        let components = DateComponents(year: parts.first, month: parts.count > 1 ? parts[1] : 1, day: 1)
        return Calendar(identifier: .gregorian).date(from: components) ?? .now
    }
}
