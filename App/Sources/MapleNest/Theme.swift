import SwiftUI

/// The prototype's quiet palette: light chrome, colour kept for data (ADR 0005).
enum Theme {
    static let background = Color(hex: 0xF4F5F7)
    static let sidebar = Color(hex: 0xECEEF2)
    static let card = Color.white
    static let ink = Color(hex: 0x0F1726)
    static let ink2 = Color(hex: 0x566176)
    static let ink3 = Color(hex: 0x8A93A6)
    static let line = Color(hex: 0xE3E6EC)
    static let line2 = Color(hex: 0xD5D9E1)
    static let hover = Color(hex: 0xE2E5EB)
    static let gridLine = Color(hex: 0xECEEF2)

    /// Data series colours, in the prototype's order.
    static let series: [Color] = [
        Color(hex: 0x257DE0), Color(hex: 0xF47230), Color(hex: 0x00B894), Color(hex: 0xF2A600),
        Color(hex: 0xEE7FAC), Color(hex: 0x008A17), Color(hex: 0x6A4CE2), Color(hex: 0xEC4647),
    ]
    /// Cash, the same in every chart.
    static let cash = Color(hex: 0xA3C644)
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

enum Money {
    /// Whole dollars, e.g. $548,200 or −$1,200.
    static func full(_ value: Double) -> String {
        let text = Int(abs(value).rounded()).formatted(.number.locale(Locale(identifier: "en_CA")))
        return (value < 0 ? "−$" : "$") + text
    }

    /// Compact dollars for axes and headlines, e.g. $548k or $1.25M.
    static func short(_ value: Double) -> String {
        let sign = value < 0 ? "−" : ""
        let x = abs(value)
        if x >= 995_000 {
            var m = String(format: "%.2f", x / 1_000_000)
            while m.hasSuffix("0") { m.removeLast() }
            if m.hasSuffix(".") { m.removeLast() }
            return "\(sign)$\(m)M"
        }
        if x >= 1000 { return "\(sign)$\(Int((x / 1000).rounded()))k" }
        return "\(sign)$\(Int(x.rounded()))"
    }
}
