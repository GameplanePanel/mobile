import SwiftUI
import UIKit

// The "Gameplane colours" of mobile.fig, light and dark; the widgets follow
// the phone's light or dark setting (FR-034).

private func hex(_ value: UInt32) -> UIColor {
    UIColor(
        red: CGFloat((value >> 16) & 0xFF) / 255,
        green: CGFloat((value >> 8) & 0xFF) / 255,
        blue: CGFloat(value & 0xFF) / 255,
        alpha: 1
    )
}

private func adaptive(light: UInt32, dark: UInt32) -> Color {
    Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? hex(dark) : hex(light) })
}

enum GP {
    static let background = adaptive(light: 0xFFF7FB, dark: 0x1C1A20)
    static let foreground = adaptive(light: 0x2A0F1E, dark: 0xF5F3F7)
    static let muted = adaptive(light: 0x6E5262, dark: 0x9E98A6)
    static let tileBackground = adaptive(light: 0xF6DCE7, dark: 0x331525)
    static let tileText = adaptive(light: 0x9D3A63, dark: 0xFF8AC4)
    static let warningText = adaptive(light: 0x92400E, dark: 0xF6AD4C)
}

/// Colours of one server state: the dot, the text and the chip.
struct StateLook {
    let dot: Color
    let text: Color
    let chip: Color

    static func of(_ state: String) -> StateLook {
        switch state {
        case "running":
            return StateLook(
                dot: adaptive(light: 0x21C45D, dark: 0x21C45D),
                text: adaptive(light: 0x006924, dark: 0x42BD66),
                chip: adaptive(light: 0xE0FAE4, dark: 0x0B2211)
            )
        case "starting", "stopping":
            return StateLook(
                dot: adaptive(light: 0xF59F0A, dark: 0xF59F0A),
                text: adaptive(light: 0x92400E, dark: 0xF6AD4C),
                chip: adaptive(light: 0xFEF3C7, dark: 0x331F05)
            )
        case "sleeping":
            return StateLook(
                dot: adaptive(light: 0x7C3AED, dark: 0xA78BFA),
                text: adaptive(light: 0x7C3AED, dark: 0xA78BFA),
                chip: adaptive(light: 0xEBE1FC, dark: 0x282337)
            )
        case "failed":
            return StateLook(
                dot: adaptive(light: 0xDC2828, dark: 0xE0304F),
                text: adaptive(light: 0xEF4444, dark: 0xF87171),
                chip: adaptive(light: 0xFEE2E2, dark: 0x2E1317)
            )
        default:
            return StateLook(
                dot: adaptive(light: 0x6E5262, dark: 0x9E98A6),
                text: adaptive(light: 0x6E5262, dark: 0x9E98A6),
                chip: adaptive(light: 0xF6DCE7, dark: 0x232128)
            )
        }
    }
}
