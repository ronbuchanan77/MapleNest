import MapleNestEngine
import SwiftUI

/// Chooses between a typed-in start or end and a Spouse's retirement.
struct RetirementPicker: View {
    @Environment(Workspace.self) private var workspace
    let label: String
    /// What the typed-in choice is called, such as "At age".
    let fixed: String
    @Binding var link: RetirementLink?

    var body: some View {
        Picker(label, selection: $link) {
            Text(fixed).tag(RetirementLink?.none)
            ForEach(workspace.plan.spouses.map(\.name), id: \.self) {
                Text("\($0) retires").tag(Optional(RetirementLink(spouse: $0)))
            }
        }
        .labelsHidden()
        .fixedSize()
        .accessibilityLabel(label)
    }
}

/// An age that is either stepped to by hand or follows a retirement, shown read-only.
struct LinkedAgeField: View {
    let label: String
    @Binding var age: Int
    @Binding var link: RetirementLink?
    let range: ClosedRange<Int>
    /// When a linked age falls, such as "in 2032 · 58 on May 1", shown under it.
    var caption: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            RetirementPicker(label: "\(label) set by", fixed: "Age", link: $link)
            if link == nil {
                NumberStepper(label: label, value: $age, range: range)
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(age)").font(.system(size: 13.5, weight: .semibold)).monospacedDigit()
                    if let caption {
                        Text(caption).font(.system(size: 11.5)).foregroundStyle(Theme.ink3).fixedSize()
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}
