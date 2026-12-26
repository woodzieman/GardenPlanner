import Foundation
import SwiftData

// MARK: - Supporting Types

enum UnitSystem: String, CaseIterable, Codable {
    case metric = "Metric (m, cm)"
    case imperial = "Imperial (ft, in)"
}

extension UnitSystem {
    /// Format an area for display in the user's unit system.
    /// (Audit 2026-12-16 §4.2: imperial was promised in onboarding but only
    /// SeasonHistory honored it; garden measurements now follow the profile.)
    func areaString(_ squareMeters: Double) -> String {
        switch self {
        case .imperial: return String(format: "%.0f ft²", squareMeters * 10.7639)
        case .metric:   return String(format: "%.1f m²", squareMeters)
        }
    }

    /// Format a length for display in the user's unit system.
    func lengthString(_ meters: Double) -> String {
        switch self {
        case .imperial: return String(format: "%.0f ft", meters * 3.28084)
        case .metric:   return String(format: "%.0f m", meters)
        }
    }
}

struct AppState {
    /// True when the CloudKit-enabled ModelContainer failed validation and the
    /// app fell back to local-only storage (GUI #18). Read by the Gardens
    /// banner and Settings → Sync. A pure computed view of the one-time
    /// container setup — no mutable global state (audit §E3: the old
    /// `nonisolated(unsafe) static var` was only ever written from the
    /// container closure, so it never needed to be writable at all).
    @MainActor
    static var cloudKitSyncDegraded: Bool { GardenPlannerApp.containerSetup.cloudKitDegraded }

    /// True when even the on-disk stores failed and the app is running on an
    /// in-memory container (audit §E2): nothing persists beyond this session.
    /// The Gardens banner says so plainly.
    @MainActor
    static var storageDegraded: Bool { GardenPlannerApp.containerSetup.storageDegraded }

    /// G-12: re-validate the CloudKit container without relaunching. Builds a
    /// throwaway in-memory container against the same private database — the
    /// same validation that failed at launch runs again, so "fixed" and
    /// "still broken" are both real answers. Returns nil on success or the
    /// error description on failure.
    @MainActor
    static func retryCloudKitSync() async -> String? {
        do {
            let schema = Schema([Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
                                 SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
                                 HarvestRecord.self, PlanBlock.self,
                                 SeedTrayType.self, SeedTray.self, SeedCell.self])
            let config = ModelConfiguration(
                "ck-validate-\(UUID().uuidString)",
                schema: schema,
                isStoredInMemoryOnly: true,
                cloudKitDatabase: .private("iCloud.com.josephwoods.GardenPlanner")
            )
            _ = try ModelContainer(for: schema, configurations: config)
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
