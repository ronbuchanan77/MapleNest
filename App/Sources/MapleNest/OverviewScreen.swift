import Charts
import MapleNestEngine
import SwiftUI

/// Overview: the headline answer, the large year-by-year net worth chart and Opportunities. Each thing
/// is said once (UX review B4): the header strip carries the key numbers, and the year-by-year table
/// lives on Results > Year by year.
struct OverviewScreen: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let projection = workspace.projection
        let spouses = workspace.plan.spouses
        VStack(alignment: .leading, spacing: 14) {
            RoomReminder()
            HStack(alignment: .bottom, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Headline.title(projection, plan: workspace.plan) ?? "Net worth, year by year")
                        .font(.system(size: 24, weight: .semibold))
                        .tracking(-0.48)
                    // Blank while the affordable amount is worked out, so the chart doesn't move.
                    Text(workspace.plan.spendingPhases.isEmpty
                         ? "Add a spending phase to see if your money lasts."
                         : Headline.detail(projection, plan: workspace.plan) ?? " ")
                        .foregroundStyle(Theme.ink2)
                }
            }
            .padding(.bottom, 2)
            Card {
                if workspace.plan.spouses.count > 1 {
                    HStack {
                        Spacer()
                        WhoFilter()
                    }
                    .padding(.bottom, 8)
                }
                BalanceChart(projection: projection, spouses: spouses, grouping: .accountType, owner: workspace.owner,
                             phases: workspace.phases, estate: workspace.estateValues, selectedYear: workspace.selectedYear,
                             onSelect: { workspace.selectedYear = $0 })
                    .containerRelativeFrame(.vertical) { height, _ in max(420, height - 300) }
            }
            OpportunitiesCard()
        }
    }
}

/// The one Spouse / Both filter, shown when there are two, for charts (a view setting, not an engine input).
struct WhoFilter: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        @Bindable var workspace = workspace
        if workspace.plan.spouses.count > 1 {
            Segmented(
                options: workspace.plan.spouses.map { (Optional($0.name), $0.name) } + [(nil, "Both")],
                selection: $workspace.owner,
                label: "Whose money"
            )
        }
    }
}

/// A chart's colours, then its lines, wrapping onto another row when they don't fit.
struct Legend: View {
    let items: [(String, Color)]
    /// Lines drawn over the chart.
    var lines: [LegendLine] = []

    var body: some View {
        WrappingRow(spacing: 14, lineSpacing: 6) {
            ForEach(items.indices, id: \.self) { i in
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 3).fill(items[i].1).frame(width: 10, height: 10)
                    Text(items[i].0).lineLimit(1)
                }
            }
            ForEach(lines.indices, id: \.self) { i in
                HStack(spacing: 6) {
                    LineSample(color: lines[i].color, dash: lines[i].dash)
                    Text(lines[i].name).lineLimit(1)
                }
            }
        }
        .font(.system(size: 12.5))
        .foregroundStyle(Theme.ink2)
    }
}

struct LegendLine {
    let name: String
    /// Empty for a solid line.
    var dash: [CGFloat] = []
    var color = Theme.ink
}

/// A short piece of a chart line, for its legend or the row that draws it.
struct LineSample: View {
    let color: Color
    var dash: [CGFloat] = []

    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 0, y: 1))
            path.addLine(to: CGPoint(x: 14, y: 1))
        }
        .stroke(color, style: StrokeStyle(lineWidth: 2, dash: dash))
        .frame(width: 14, height: 2)
        .accessibilityHidden(true)
    }
}

/// Lays its children out left to right at their own size, starting a new row when one doesn't fit.
struct WrappingRow: Layout {
    let spacing: CGFloat
    let lineSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, arrange(subviews, width: bounds.width).frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            var size = subview.sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            // Half a point of slack, so rounding never wraps a row that was measured to fit.
            if x > 0, x + size.width > width + 0.5 {
                x = 0
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            widest = max(widest, x + size.width)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return (frames, CGSize(width: widest, height: y + rowHeight))
    }
}
