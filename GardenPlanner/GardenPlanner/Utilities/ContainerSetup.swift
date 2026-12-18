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

    /// A single CloudKit-enabled container that syncs *all* models to each user's
    /// private CloudKit database — full-content sync. This replaces the old
    /// garden-names-only SyncRepository (see CODE_AUDIT §5.1/§5.6).
    static let containerSetup: ContainerSetup = {
        // `cloudKitDatabase: .private(...)` opts every registered model into automatic
        // CloudKit sync against the app's own private database (no public account).
        let config = ModelConfiguration(cloudKitDatabase: .private("iCloud.com.josephwoods.GardenPlanner"))
        do {
            return ContainerSetup(
                container: try ModelContainer(
                    for: Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
                    SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
                    HarvestRecord.self, PlanBlock.self,
                    configurations: config
                ),
                cloudKitDegraded: false,
                storageDegraded: false
            )
        } catch {
            // Never crash-loop at launch (audit 2026-12-16 §3.2). Degrade to a
            // local-only store: iCloud sync stops working, but the app keeps
            // running and local data is intact for when sync is fixed.
            // GUI #18: surface the fallback instead of failing silently — the
            // Gardens tab banner and Settings → Sync read this flag.
            NSLog("GardenPlanner: CloudKit container failed (\(error.localizedDescription)) — falling back to local-only storage")
            do {
                return ContainerSetup(
                    container: try ModelContainer(
                        for: Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
                        SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
                        HarvestRecord.self, PlanBlock.self
                    ),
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
                NSLog("GardenPlanner: default store unusable (\(error.localizedDescription)) — creating isolated fallback store")
                do {
                    return ContainerSetup(
                        container: try ModelContainer(
                            for: Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
                            SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
                            HarvestRecord.self, PlanBlock.self,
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
                    NSLog("GardenPlanner: local stores unusable (\(error.localizedDescription)) — falling back to in-memory storage; data will NOT persist")
                    do {
                        return ContainerSetup(
                            container: try ModelContainer(
                                for: Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
                                SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
                                HarvestRecord.self, PlanBlock.self,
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
    }()

    static let modelContainer: ModelContainer = containerSetup.container
}
