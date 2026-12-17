import Foundation
import SwiftData

/// Outcome of a `recordSeed` attempt, so the caller can tell the user when a
/// seed record could not be saved instead of faking success (audit §5.2).
struct SeedRecordSaveResult {
    let record: SeedRecord
    /// The error from `ModelContext.save()`, or nil when the save succeeded.
    let error: Error?

    var succeeded: Bool { error == nil }
}

/// Service to map scanned barcodes to plant varieties.
@MainActor
class BarcodeMatcherService {
    private let modelContext: ModelContext
    
    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }
    
    /// Attempts to find a variety that matches the scanned barcode.
    func match(barcode: String) async -> Variety? {
        // In the MVP, we use the plant database for the lookup.
        return PlantDatabaseService.shared.lookupByBarcode(barcode)
    }
    
    /// Scans and saves a new seed record.
    ///
    /// Returns the saved record together with any save error. A DEBUG-only
    /// `print` used to hide a failed save in release builds (audit §5.2) — the
    /// failure is now reported through the result *and* logged via `NSLog`,
    /// which is visible in every configuration.
    func recordSeed(barcode: String, variety: Variety? = nil, gardenID: UUID? = nil) -> SeedRecordSaveResult {
        let newRecord = SeedRecord(
            barcode: barcode,
            varietyID: variety?.id,
            gardenID: gardenID
        )
        modelContext.insert(newRecord)
        do {
            try modelContext.save()
            return SeedRecordSaveResult(record: newRecord, error: nil)
        } catch {
            // Release-visible (audit §5.2): a silent catch hid save failures.
            NSLog("GardenPlanner: failed to save seed record: \(error.localizedDescription)")
            return SeedRecordSaveResult(record: newRecord, error: error)
        }
    }
}
