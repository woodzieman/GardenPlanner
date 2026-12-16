import SwiftUI

/// Design system tokens for the app.
/// Consistent colors, typography, and spacing across all views.

// MARK: - Colors

extension Color {
    static let gardenPrimary = Color("PrimaryGreen")
    static let gardenSecondary = Color("SecondaryGreen")
    static let gardenAccent = Color("AccentGold")
    static let gardenBackground = Color("Background")
    static let gardenSurface = Color("Surface")
    
    // Semantic colors
    static let gardenWarning = Color("WarningOrange")
    static let gardenError = Color("ErrorRed")
    static let gardenSuccess = Color("SuccessGreen")
    
    // Convenience
    static func gardenGradient() -> LinearGradient {
        LinearGradient(
            colors: [.green.opacity(0.8), .green],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

// MARK: - Typography

extension Font {
    static let gardenTitle = Font.system(.title, design: .rounded)
    static let gardenHeadline = Font.system(.headline, design: .rounded)
    static let gardenBody = Font.system(.body, design: .rounded)
    static let gardenCaption = Font.system(.caption, design: .rounded)
    static let gardenCaption2 = Font.system(.caption2, design: .rounded)
}
// MARK: - Safety helper

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

// MARK: - Color hex convenience

extension Color {
    /// Initialize from a "#RRGGBB" string (falls back to gray on bad input).
    init(hexString: String) {
        var value: UInt64 = 0
        let cleaned = hexString.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        let scanned = Scanner(string: cleaned)
        scanned.scanHexInt64(&value)
        if scanned.currentIndex == cleaned.endIndex && cleaned.count == 6 {
            let r = Double((value >> 16) & 0xFF) / 255
            let g = Double((value >> 8) & 0xFF) / 255
            let b = Double(value & 0xFF) / 255
            self = Color(red: r, green: g, blue: b)
        } else {
            self = .gray
        }
    }
}
