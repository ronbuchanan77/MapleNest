import MapleNestEngine
import SwiftUI

/// Quiet input controls drawn to match the prototype (ADR 0005).

/// A bordered box around an input, like the prototype's text fields.
private struct FieldBox: ViewModifier {
    var width: CGFloat?
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .padding(.horizontal, 9)
            .frame(width: width, alignment: .leading)
            .frame(minHeight: 30)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line2))
    }
}

extension View {
    func fieldBox(width: CGFloat? = nil) -> some View { modifier(FieldBox(width: width)) }
}

/// Dollars, typed as a plain number.
struct MoneyField: View {
    let label: String
    @Binding var value: Double
    var width: CGFloat = 110

    var body: some View {
        HStack(spacing: 2) {
            Text("$").foregroundStyle(Theme.ink3)
            TextField(label, value: $value, format: .number.precision(.fractionLength(0...2)))
                .multilineTextAlignment(.trailing)
        }
        .monospacedDigit()
        .fieldBox(width: width)
        .accessibilityLabel(label)
    }
}

/// A yearly rate stored as a fraction (0.055) and typed in percent (5.5).
struct PercentField: View {
    let label: String
    @Binding var value: Double
    var width: CGFloat = 76

    var body: some View {
        HStack(spacing: 2) {
            TextField(label, value: Binding(get: { (value * 100 * 1000).rounded() / 1000 },
                                            set: { value = $0 / 100 }),
                      format: .number.precision(.fractionLength(0...3)))
                .multilineTextAlignment(.trailing)
            Text("%").foregroundStyle(Theme.ink3)
        }
        .monospacedDigit()
        .fieldBox(width: width)
        .accessibilityLabel(label)
    }
}

/// A calendar date picked with the system's compact date field.
struct DateField: View {
    let label: String
    @Binding var date: CalendarDate

    var body: some View {
        DatePicker(label, selection: Binding(get: { CalendarDates.toDate(date) }, set: { date = CalendarDates.fromDate($0) }),
                   displayedComponents: .date)
            .labelsHidden()
            .datePickerStyle(.field)
            .accessibilityLabel(label)
    }
}

/// Converts between the plan's calendar dates and Foundation dates in the Mac's time zone.
enum CalendarDates {
    private static var calendar: Calendar { Calendar(identifier: .gregorian) }

    static func toDate(_ date: CalendarDate) -> Date {
        calendar.date(from: DateComponents(year: date.year, month: date.month, day: date.day)) ?? .now
    }

    static func fromDate(_ date: Date) -> CalendarDate {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return CalendarDate(c.year ?? 2000, c.month ?? 1, c.day ?? 1)
    }
}

/// The prototype's − value + stepper.
struct NumberStepper: View {
    let label: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var unit: String?

    var body: some View {
        HStack(spacing: 0) {
            button("−", "Less", -1)
            Text(unit.map { "\(value) \($0)" } ?? "\(value)")
                .font(.system(size: 13.5, weight: .semibold))
                .monospacedDigit()
                .frame(minWidth: 56)
            button("+", "More", 1)
        }
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.line2))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func button(_ symbol: String, _ name: String, _ step: Int) -> some View {
        // A value outside the range (left over from an edit elsewhere) steps back into it rather than
        // leaving both buttons dead.
        let next = min(range.upperBound, max(range.lowerBound, value + step))
        return Button { value = next } label: {
            Text(symbol)
                .font(.system(size: 16))
                .foregroundStyle(Theme.ink2)
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(next == value)
        .accessibilityLabel(name)
    }
}

/// A small × that removes a row.
struct RemoveButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.ink3)
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// A card's heading. Give it a subtitle only when someone would misread a number, type the wrong one
/// or miss a consequence without it.
struct CardTitle: View {
    let title: String
    var subtitle: String?

    var body: some View {
        Text(title)
            .font(.system(size: 14, weight: .semibold))
            .padding(.bottom, subtitle == nil ? 10 : 0)
        if let subtitle {
            Text(subtitle)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.ink2)
                .padding(.bottom, 10)
        }
    }
}

/// A screen's title, with a lead line only where the screen needs one (see `CardTitle`).
struct ScreenTitle: View {
    let title: String
    var lead: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 24, weight: .semibold))
                .tracking(-0.48)
            if let lead { Text(lead).foregroundStyle(Theme.ink2) }
        }
        .padding(.bottom, 2)
    }
}

/// The one quiet dropdown (A4): a white field with a hairline border and a small chevron, in place
/// of the grey system pop-up chip. Use it for every choice from a short list.
struct QuietMenu<Value: Hashable>: View {
    let label: String
    let options: [(Value, String)]
    @Binding var selection: Value
    var width: CGFloat?

    var body: some View {
        Menu {
            ForEach(options.indices, id: \.self) { i in
                let (value, title) = options[i]
                Button {
                    selection = value
                } label: {
                    if value == selection {
                        Label(title, systemImage: "checkmark")
                    } else {
                        Text(title)
                    }
                }
            }
        } label: {
            HStack(spacing: 0) {
                Text(options.first { $0.0 == selection }?.1 ?? "")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if width != nil { Spacer(minLength: 0) }
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.ink3)
                    .padding(.leading, 6)
            }
            .fieldBox(width: width)
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize(horizontal: width == nil, vertical: true)
        .accessibilityLabel(label)
    }
}

/// The prototype's dark primary button.
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(minHeight: 34)
            .background(configuration.isPressed ? Color(hex: 0x26324A) : Theme.ink, in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
    }
}
