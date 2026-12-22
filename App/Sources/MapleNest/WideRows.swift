import SwiftUI

/// Rows or a table that fill the card, and scroll sideways when the window is too narrow for them
/// instead of pushing the whole page past its edges.
struct WideRows<Content: View>: View {
    @ViewBuilder var content: Content
    @State private var available: CGFloat = 0

    var body: some View {
        ScrollView(.horizontal) {
            FillOrMinimum(available: available) {
                VStack(alignment: .leading, spacing: 0) { content }
            }
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { available = $0 }
    }
}

/// Gives its one child the available width, or the least width it can take if that is more.
private struct FillOrMinimum: Layout {
    let available: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let width = max(available, child.sizeThatFits(ProposedViewSize(width: 0, height: nil)).width)
        return CGSize(width: width, height: child.sizeThatFits(ProposedViewSize(width: width, height: nil)).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

/// Widths shared by the one-line rows, so a column starts at the same place whatever is picked in it.
enum RowWidth {
    /// Every input is this tall; plain text beside one is centred in the same height.
    static let line: CGFloat = 30
    /// "At age…" with its stepper, or "When X retires" with the age it gives.
    static let linkedAge: CGFloat = 210
    static let ageRangeWord: CGFloat = 32
    /// Two linked ages with "to" between them.
    static let ageRange: CGFloat = linkedAge * 2 + ageRangeWord + 12
    /// "On a date…" with its date, or a choice that needs no date.
    static let linkedDate: CGFloat = 240
    static let date: CGFloat = 96
    /// "Once", "Every year" or "Every N years…" with its stepper.
    static let frequency: CGFloat = 292
    static let expectedReturn: CGFloat = 178
}

extension View {
    /// Text on a row, level with the inputs beside it even when one of them has a caption under it.
    func rowText() -> some View { fixedSize().frame(height: RowWidth.line) }
}
