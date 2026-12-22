import MapleNestEngine
import SwiftUI

/// Chooses between a typed-in start or end and a Spouse's retirement.
struct RetirementPicker: View {
    @Environment(Workspace.self) private var workspace
    let label: String
    /// What the typed-in choice is called, such as "At age…" or "On a date…".
    let fixed: String
    @Binding var link: RetirementLink?

    var width: CGFloat?

    var body: some View {
        QuietMenu(label: label,
                  options: [(RetirementLink?.none, fixed)]
                      + workspace.plan.spouses.map(\.name).map {
                          (Optional(RetirementLink(spouse: $0)), "When \($0) retires")
                      },
                  selection: $link, width: width)
    }
}

/// An age that is either stepped to by hand or follows a retirement, shown read-only. It is the same
/// width either way, so what comes after it stays in line.
struct LinkedAgeField: View {
    let label: String
    @Binding var age: Int
    @Binding var link: RetirementLink?
    let range: ClosedRange<Int>
    /// When a linked age falls, such as "in 2032 · 58 on May 1", shown under it.
    var caption: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                RetirementPicker(label: "\(label) set by", fixed: "At age…", link: $link, width: link == nil ? 88 : 176)
                if link == nil {
                    NumberStepper(label: label, value: $age, range: range)
                } else {
                    Text("\(age)").font(.system(size: 13.5)).foregroundStyle(Theme.ink3).monospacedDigit()
                        .frame(width: 28, alignment: .trailing)
                }
            }
            if link != nil, let caption {
                Text(caption).font(.system(size: 11.5)).foregroundStyle(Theme.ink3).lineLimit(1)
            }
        }
        .frame(width: RowWidth.linkedAge, alignment: .leading)
    }
}
