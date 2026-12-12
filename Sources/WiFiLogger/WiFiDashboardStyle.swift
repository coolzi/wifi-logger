import SwiftUI

struct WiFiDashboardStyle {
    let colorScheme: ColorScheme

    var canvas: Color { color(0xf1f5f5, 0x151d20) }
    var panel: Color { color(0xffffff, 0x202b2f) }
    var border: Color { color(0xd8dfe8, 0x424753) }
    var tile: Color { color(0xe7eeef, 0x2a373b) }
    var ink: Color { color(0x19212d, 0xf0f2f6) }
    var secondary: Color { color(0x586576, 0xb1b9c5) }
    var accent: Color { color(0x006b66, 0x71e0ce) }
    var selection: Color { color(0xe0f3ef, 0x20433f) }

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

struct WiFiDashboardButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    let palette: WiFiDashboardStyle
    var isSelected = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6)
        return configuration.label
            .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
            .foregroundStyle(isSelected ? palette.accent : palette.ink)
            .padding(.horizontal, 8)
            .frame(minHeight: 29)
            .background(isSelected || configuration.isPressed ? palette.selection : palette.tile, in: shape)
            .overlay { shape.strokeBorder(isFocused ? palette.accent : palette.border,
                                          lineWidth: isFocused ? 2 : 1).allowsHitTesting(false) }
            .contentShape(shape)
            .opacity(isEnabled ? 1 : 0.56)
    }
}
