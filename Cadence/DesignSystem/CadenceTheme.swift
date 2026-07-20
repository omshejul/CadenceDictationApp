import AppKit
import SwiftUI

enum CadenceTheme {
    static let accent = Color(light: NSColor(hex: 0xFF6B5F), dark: NSColor(hex: 0xFF8178))
    static let listeningEnd = Color(nsColor: NSColor(hex: 0xFFB45E))
    static let spacing: [CGFloat] = [4, 8, 12, 16, 24, 32]
    static let hubMinimum = CGSize(width: 900, height: 620)
}

extension NSColor {
    fileprivate convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension Color {
    fileprivate init(light: NSColor, dark: NSColor) {
        self.init(
            nsColor: NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            }
        )
    }
}
