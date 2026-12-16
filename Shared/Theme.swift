import SwiftUI
import UIKit

extension EventTheme {
    var color: Color {
        switch self {
        case .aqua: return Color(red: 0.36, green: 0.89, blue: 0.82)
        case .violet: return Color(red: 0.74, green: 0.65, blue: 1)
        case .peach: return Color(red: 1, green: 0.75, blue: 0.55)
        case .blue: return Color(red: 0.50, green: 0.76, blue: 1)
        case .rose: return Color(red: 1, green: 0.61, blue: 0.73)
        }
    }
}

extension EventTheme {
    var accent: Color {
        switch self {
        case .aqua: return Palette.tint
        case .violet: return Palette.dynamic(light: 0x6844af, dark: 0xbda6ff)
        case .peach: return Palette.dynamic(light: 0xa44615, dark: 0xffbf8c)
        case .blue: return Palette.dynamic(light: 0x175fa9, dark: 0x80c2ff)
        case .rose: return Palette.dynamic(light: 0xb42855, dark: 0xff9cba)
        }
    }
}

enum Palette {
    static let night = Color(red: 0.055, green: 0.075, blue: 0.09)
    static let background = dynamic(light: 0xf1f5f6, dark: 0x0e1317)
    static let surface = dynamic(light: 0xffffff, dark: 0x192024)
    static let ink = Color(red: 0.055, green: 0.16, blue: 0.16)
    static let muted = dynamic(light: 0x53656e, dark: 0x99a9ac)
    static let aqua = EventTheme.aqua.color
    static let tint = dynamic(light: 0x006e65, dark: 0x5ce3d1)

    static func dynamic(light: Int, dark: Int) -> Color {
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(value >> 16) / 255, green: CGFloat((value >> 8) & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        })
    }
}
