import SwiftUI
import SwiftData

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

// MARK: - Shared garden selection (GUI improvement #1, 2026-12-16)

/// Persisted "current garden" so every tab agrees on which garden is active.
/// Stored as a UUID string — @AppStorage-friendly. Falls back to the first
/// garden when nothing is stored or the stored garden was deleted.
@MainActor
enum GardenSelection {
    static let storageKey = "selectedGardenId"

    static func save(_ garden: Garden?) {
        UserDefaults.standard.set(garden?.id.uuidString ?? "", forKey: storageKey)
    }

    static func load(in gardens: [Garden]) -> Garden? {
        let stored = UserDefaults.standard.string(forKey: storageKey) ?? ""
        return gardens.first { $0.id.uuidString == stored } ?? gardens.first
    }
}

// MARK: - Hub row (GUI improvement #15, 2026-12-16)

/// Standard navigation-hub row: icon + title + subtitle + optional count badge.
/// Used by the Track hub so those views stay declarative and consistent.
struct HubRow: View {
    let systemImage: String
    let title: String
    let subtitle: String
    var tint: Color = .gardenPrimary
    var badge: Int = 0

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .accessibilityHidden(true)
                .font(.title3)
                .foregroundStyle(tint)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if badge > 0 {
                Text("\(badge)")
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.gardenWarning, in: Capsule())
                    .accessibilityLabel("\(badge) needing attention")
            }
        }
        .padding(.vertical, 2)
        // GUI #11: one VoiceOver element per row instead of four fragments.
        .accessibilityElement(children: .combine)
    }
}

// MARK: - CloudKit degraded banner (GUI improvement #18, 2026-12-16)

/// Persistent warning shown when the CloudKit container failed validation and
/// the app is running local-only. Surfaces the fallback instead of hiding it.
struct CloudKitDegradedBanner: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "cloud.slash.fill")
                .accessibilityHidden(true)
            Text("iCloud sync is off — changes stay on this device only.")
                .font(.caption)
            Spacer()
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(Color.gardenWarning.opacity(0.15))
        .accessibilityElement(children: .combine)
    }
}

/// Persistent warning shown when the bundled plant database failed to load and
/// the app fell back to demo varieties (audit §5.2). Same pattern as
/// `CloudKitDegradedBanner`: surface the fallback instead of hiding it.
struct PlantDatabaseDegradedBanner: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .accessibilityHidden(true)
            Text("Plant database unavailable — showing demo varieties. Reinstall or update the app to restore the full list.")
                .font(.caption)
            Spacer()
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(Color.gardenWarning.opacity(0.15))
        .accessibilityElement(children: .combine)
    }
}
