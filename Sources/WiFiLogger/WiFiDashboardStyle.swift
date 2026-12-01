import SwiftUI

struct WiFiDashboardStyle {
    let colorScheme: ColorScheme

    var canvas: Color { color(0xf4f5f7, 0x222428) }
    var panel: Color { color(0xffffff, 0x292b30) }
    var border: Color { color(0xd8dfe8, 0x424753) }
    var tile: Color { color(0xf0f3f7, 0x353943) }
    var ink: Color { color(0x19212d, 0xf0f2f6) }
    var secondary: Color { color(0x586576, 0xb1b9c5) }
    var accent: Color { color(0x1d5da8, 0x9cc6ff) }
    var selection: Color { color(0xe7f0ff, 0x263d61) }

    func series(_ trend: WiFiTrend) -> Color {
        switch trend {
        case .signal: color(0x007d79, 0x56d4c7)
        case .noise: color(0x64748b, 0xb7c1d2)
        case .channel: color(0x275fa4, 0x83baff)
        case .phyMode: color(0x8d5f16, 0xecc182)
        case .snr, .transmitRate, .gatewayRTT: color(0x7145b0, 0xc899ff)
        }
    }

    private func color(_ light: UInt32, _ dark: UInt32) -> Color {
        let rgb = colorScheme == .dark ? dark : light
        return Color(red: Double(rgb >> 16) / 255,
                     green: Double((rgb >> 8) & 0xff) / 255,
                     blue: Double(rgb & 0xff) / 255)
    }
}
