import Foundation
import SwiftData

// MARK: - SwiftData + CloudKit

extension GardenPlannerApp {
    /// What building the container actually produced: the store plus which
    /// degradation tiers tripped along the way. Computed ONCE at first
    /// access and read by `AppState` as pure computed properties (audit
    /// §E3 — no mutable global, no `nonisolated(unsafe)`).
    struct ContainerSetup {
        let container: ModelContainer
        /// CloudKit container failed → local-only storage (GUI #18).
        let cloudKitDegraded: Bool
        /// Even on-disk stores failed → in-memory, session-only (audit §E2).
        let storageDegraded: Bool
    }

    /// One schema for every fallback tier, so they all register the same
    /// model types.
    private static let schema = Schema([
        Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
        SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
        HarvestRecord.self, PlanBlock.self,
        SeedTrayType.self, SeedTray.self, SeedCell.self,
    ])

    /// Whether this build should skip the CloudKit tier. CI defines
    /// `CI_UNSIGNED` (an `xcodebuild` build-setting override) because its
    /// unsigned test host carries no CloudKit entitlement — asking SwiftData
    /// for a `cloudKitDatabase` container without the entitlement made the
    /// test host hang/crash on launch (verified 2026-12-24), so CI must go
    /// straight to local storage instead of trying it. Signed builds never
    /// define the flag and are unaffected.
    #if CI_UNSIGNED
        private static let skipCloudKitTier = true
    #else
        private static let skipCloudKitTier = false
    #endif

    /// A single CloudKit-enabled container that syncs *all* models to each user's
    /// private CloudKit database — full-content sync. This replaces the old
    /// garden-names-only SyncRepository (see CODE_AUDIT §5.1/§5.6).
    private static func cloudKitContainer() throws -> ModelContainer {
        // `cloudKitDatabase: .private(...)` opts every registered model into automatic
        // CloudKit sync against the app's own private database (no public account).
        let config = ModelConfiguration(cloudKitDatabase: .private("iCloud.com.josephwoods.GardenPlanner"))
        return try ModelContainer(for: schema, configurations: config)
    }

    /// Local-only fallback chain (tiers 2–4). Used when the CloudKit tier is
    /// unavailable or fails — never crash-loop at launch (audit
    /// 2026-12-16 §3.2). iCloud sync stops working, but the app keeps
    /// running and local data is intact for when sync is fixed.
    /// GUI #18: surface the fallback instead of failing silently — the
    /// Gardens tab banner and Settings → Sync read this flag.
    private static func localContainer() -> ContainerSetup {
        do {
            return try ContainerSetup(
                container: ModelContainer(for: schema),
                cloudKitDegraded: true,
                storageDegraded: false
            )
        } catch {
            // The failed CloudKit attempt can leave default.store carrying
            // metadata that re-triggers the same validation on every open
            // (reproduced 2026-12-16 on a fresh simulator install — the
            // plain fallback then crashed too). Isolate the fallback in its
            // own store file so the app always launches. default.store stays
            // on disk untouched and is reclaimed once the CloudKit schema
            // issue (HANDOFF top priority) is fixed.
            NSLog(
                "GardenPlanner: default store unusable (\(error.localizedDescription)) — creating isolated fallback store"
            )
            do {
                return try ContainerSetup(
                    container: ModelContainer(
                        for: schema,
                        configurations: ModelConfiguration("LocalFallback", cloudKitDatabase: .none)
                    ),
                    cloudKitDegraded: true,
                    storageDegraded: false
                )
            } catch {
                // Tier 4 (audit §E2): in-memory store. Building an
                // `isStoredInMemoryOnly` container does no disk or CloudKit
                // I/O, so this tier cannot fail in practice — a degraded
                // (session-only) app with a visible banner beats the old
                // crash-loop-at-launch.
                NSLog(
                    "GardenPlanner: local stores unusable (\(error.localizedDescription)) — falling back to in-memory storage; data will NOT persist"
                )
                do {
                    return try ContainerSetup(
                        container: ModelContainer(
                            for: schema,
                            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
                        ),
                        cloudKitDegraded: true,
                        storageDegraded: true
                    )
                } catch {
                    // Unreachable: an in-memory container has no I/O to
                    // fail on. If SwiftData itself is broken, no
                    // configuration would have worked — surface the launch
                    // failure once instead of looping.
                    fatalError("ModelContainer unavailable even in-memory: \(error.localizedDescription)")
                }
            }
        }
    }

    static let containerSetup: ContainerSetup = {
        guard !skipCloudKitTier else {
            // Unsigned CI build: no entitlement to sync with, so go straight
            // to local storage instead of crashing the host on launch.
            NSLog("GardenPlanner: CI_UNSIGNED build — using local-only storage")
            return localContainer()
        }
        do {
            return try ContainerSetup(
                container: cloudKitContainer(),
                cloudKitDegraded: false,
                storageDegraded: false
            )
        } catch {
            NSLog(
                "GardenPlanner: CloudKit container failed (\(error.localizedDescription)) — falling back to local-only storage"
            )
            return localContainer()
        }
    }()

    static let modelContainer: ModelContainer = containerSetup.container
}
