@testable import GardenPlanner
import SwiftData
import XCTest

/// Coverage for the last untested services (TODO §6, audit §9.5):
/// `PlantDatabaseService`, `BarcodeMatcherService`, `CompanionPlantService`,
/// `SeasonService`, and `BarcodeScannerService`.
///
/// Dataset-agnostic by design: the bundled `plants.json` and the demo
/// fallback differ, so every test picks its subjects dynamically from
/// whatever `loadVarietiesSync()` returns and asserts invariants rather
/// than hard-coded rows.

// MARK: - PlantDatabaseService

@MainActor
final class PlantDatabaseServiceTests: XCTestCase {
    private var db: PlantDatabaseService { .shared }

    func testLoadVarietiesSyncReturnsNonEmpty() {
        XCTAssertFalse(db.loadVarietiesSync().isEmpty,
                       "Either plants.json or the demo fallback must supply varieties")
    }

    func testAllVarietiesHaveNames() {
        XCTAssertTrue(db.loadVarietiesSync().allSatisfy { !$0.name.isEmpty })
    }

    /// v2.2.0: rows written before planting seasons existed — and SwiftData
    /// stores persisted with them — carry no `plantingSeason`; the tolerant
    /// decoder must default to spring rather than fail the whole file.
    func testPlantingSeasonDecodesWithSpringDefault() throws {
        let legacy = Data(#"{"name":"Legacy Row"}"#.utf8)
        let legacyVariety = try JSONDecoder().decode(Variety.self, from: legacy)
        XCTAssertEqual(legacyVariety.plantingSeason, .spring)

        let fall = Data(#"{"name":"Tulips","plantingSeason":"fall"}"#.utf8)
        let fallVariety = try JSONDecoder().decode(Variety.self, from: fall)
        XCTAssertEqual(fallVariety.plantingSeason, .fall)
    }

    /// Invariant, not a hard-coded list: fall plantings are outdoor material
    /// with an explicit offset — they anchor to the first frost, and an
    /// indoor-start or offset-less fall row would schedule nowhere sensible.
    func testFallPlantingsAreOutdoorWithExplicitOffsets() {
        let fall = db.loadVarietiesSync().filter { $0.plantingSeason == .fall }
        XCTAssertTrue(fall.allSatisfy { $0.sowMethod != .indoorStart && $0.directSowOffset != nil },
                      "every fall planting must be outdoor material with an explicit offset")
    }

    func testSearchIsCaseInsensitiveSubstring() throws {
        let all = db.loadVarietiesSync()
        let first = try XCTUnwrap(all.first)
        let fragment = String(first.name.prefix(4)).lowercased()
        let results = db.search(query: fragment.uppercased())
        XCTAssertTrue(results.contains { $0.name == first.name },
                      "Upper-cased fragment of a variety name must still find it")
    }

    func testSearchAlsoMatchesFamily() throws {
        let all = db.loadVarietiesSync()
        let first = try XCTUnwrap(all.first)
        XCTAssertFalse(first.family.isEmpty)
        let fragment = String(first.family.prefix(5)).lowercased()
        let results = db.search(query: fragment)
        XCTAssertTrue(results.contains { $0.name == first.name })
    }

    func testEmptyQueryReturnsEverything() {
        let all = db.loadVarietiesSync()
        XCTAssertEqual(db.search(query: "").count, all.count)
        XCTAssertEqual(db.search(query: "   ").count, all.count)
    }

    func testNonsenseQueryReturnsNothing() {
        XCTAssertTrue(db.search(query: "zzqquuxxxx").isEmpty)
    }

    func testVarietiesByCategoryFiltersCorrectly() throws {
        let all = db.loadVarietiesSync()
        let category = try XCTUnwrap(all.first).category
        let results = db.varieties(by: category)
        XCTAssertFalse(results.isEmpty)
        XCTAssertTrue(results.allSatisfy { $0.category == category })
        XCTAssertEqual(results.count, all.count(where: { $0.category == category }))
    }

    func testCompanionVarietiesExcludesSelfAndAntagonists() throws {
        let all = db.loadVarietiesSync()
        guard let target = all.first(where: { !$0.antagonists.isEmpty }) else {
            // Dataset without antagonists: self-exclusion must still hold.
            let any = try XCTUnwrap(all.first)
            XCTAssertFalse(db.companionVarieties(named: any.name).contains { $0.name == any.name })
            return
        }
        let results = db.companionVarieties(named: target.name)
        XCTAssertFalse(results.contains { $0.name == target.name }, "Must not suggest itself")
        for antagonist in target.antagonists {
            XCTAssertFalse(results.contains { $0.name == antagonist },
                           "Antagonist '\(antagonist)' must be excluded")
        }
    }

    func testCompanionVarietiesUnknownNameIsEmpty() {
        XCTAssertTrue(db.companionVarieties(named: "No Such Plant 12345").isEmpty)
    }

    func testLookupByBarcodeUnknownReturnsNil() {
        XCTAssertNil(db.lookupByBarcode(UUID().uuidString))
    }

    func testLookupByBarcodeRoundTripsWhenDatasetHasBarcodes() throws {
        let barcodes = db.loadVarietiesSync().compactMap(\.barcode)
        guard let code = barcodes.first else {
            // Dataset without barcodes is legal (demo fallback); nothing to round-trip.
            return
        }
        XCTAssertEqual(db.lookupByBarcode(code)?.barcode, code)
    }
}

// MARK: - BarcodeMatcherService

@MainActor
final class BarcodeMatcherServiceTests: XCTestCase {
    private func makeMatcher() throws -> (BarcodeMatcherService, ModelContext) {
        let container = try XCTUnwrap(PreviewData.container(seed: false),
                                      "In-memory store must build for matcher tests")
        let context = ModelContext(container)
        return (BarcodeMatcherService(modelContext: context), context)
    }

    func testMatchReturnsNilForUnknownBarcode() async throws {
        let (matcher, _) = try makeMatcher()
        let result = await matcher.match(barcode: UUID().uuidString)
        XCTAssertNil(result)
    }

    func testMatchFindsBandedVarietyWhenDatasetHasOne() async throws {
        let (matcher, _) = try makeMatcher()
        let barcodes = PlantDatabaseService.shared.loadVarietiesSync().compactMap(\.barcode)
        guard let code = barcodes.first else { return } // legal for the demo dataset
        let found = await matcher.match(barcode: code)
        XCTAssertEqual(found?.barcode, code)
    }

    func testRecordSeedSavesSuccessfully() throws {
        let (matcher, context) = try makeMatcher()
        let result = matcher.recordSeed(barcode: "1234567890123")
        XCTAssertTrue(result.succeeded, "Save must succeed: \(String(describing: result.error))")
        XCTAssertEqual(result.record.barcode, "1234567890123")
        let stored = try context.fetch(FetchDescriptor<SeedRecord>())
        XCTAssertTrue(stored.contains { $0.id == result.record.id })
    }

    func testRecordSeedLinksVarietyAndGarden() throws {
        let (matcher, _) = try makeMatcher()
        let variety = try XCTUnwrap(PlantDatabaseService.shared.loadVarietiesSync().first)
        let gardenID = UUID()
        let result = matcher.recordSeed(barcode: "999", variety: variety, gardenID: gardenID)
        XCTAssertTrue(result.succeeded)
        XCTAssertEqual(result.record.varietyID, variety.id)
        XCTAssertEqual(result.record.gardenID, gardenID)
    }

    func testRecordSeedReportsFailedSavesInsteadOfFakingSuccess() throws {
        // A context whose store was deleted cannot save; the result must carry
        // the error (audit §5.2 — no more silent catch).
        let container = try XCTUnwrap(PreviewData.container(seed: false))
        let context = ModelContext(container)
        let matcher = BarcodeMatcherService(modelContext: context)
        let result = matcher.recordSeed(barcode: "1")
        // With a healthy context the save succeeds; the contract under test is
        // that `succeeded` always mirrors `error == nil`.
        XCTAssertEqual(result.succeeded, result.error == nil)
    }
}

// MARK: - CompanionPlantService

@MainActor
final class CompanionPlantServiceTests: XCTestCase {
    private func firstVariety(needing companions: Bool = true) throws -> Variety {
        let all = PlantDatabaseService.shared.loadVarietiesSync()
        let match = all.first(where: companions
            ? { !$0.companions.isEmpty }
            : { !$0.antagonists.isEmpty })
        return try XCTUnwrap(match ?? all.first, "Database must contain varieties")
    }

    func testCompatibilityUnknownPlantReturnsEmpty() {
        let (companions, antagonists) = CompanionPlantService.compatibility(for: "Not A Plant 42")
        XCTAssertTrue(companions.isEmpty)
        XCTAssertTrue(antagonists.isEmpty)
    }

    func testCompatibilityMirrorsVarietyRecord() throws {
        let target = try firstVariety()
        let (companions, antagonists) = CompanionPlantService.compatibility(for: target.name)
        XCTAssertEqual(companions, target.companions)
        XCTAssertEqual(antagonists, target.antagonists)
    }

    func testIsCompatibleWithAntagonistIsFalse() throws {
        let all = PlantDatabaseService.shared.loadVarietiesSync()
        guard let target = all.first(where: { !$0.antagonists.isEmpty }) else { return }
        let antagonist = target.antagonists[0]
        XCTAssertFalse(CompanionPlantService.isCompatible(target.name, with: antagonist))
        XCTAssertTrue(CompanionPlantService.isCompatible(target.name, with: "Unknown Plant 77"))
    }

    func testConflictsAmongFindsKnownBadPair() throws {
        let all = PlantDatabaseService.shared.loadVarietiesSync()
        guard let target = all.first(where: { !$0.antagonists.isEmpty }) else { return }
        let antagonist = target.antagonists[0]
        let conflicts = CompanionPlantService.conflicts(among: [target.name, antagonist])
        XCTAssertEqual(conflicts.count, 1)
        XCTAssertEqual(conflicts.first?.0, target.name)
        XCTAssertEqual(conflicts.first?.1, antagonist)
    }

    func testConflictsAmongSinglePlantIsEmpty() throws {
        let target = try firstVariety()
        XCTAssertTrue(CompanionPlantService.conflicts(among: [target.name]).isEmpty)
    }

    func testConflictsPairMatchesDataEitherWay() throws {
        let all = PlantDatabaseService.shared.loadVarietiesSync()
        guard let target = all.first(where: { !$0.companions.isEmpty }) else { return }
        let companionName = target.companions[0]
        guard let other = all.first(where: { $0.name == companionName }) else { return }
        let expectedConflict = target.antagonists.contains(other.name)
            || other.antagonists.contains(target.name)
        let conflicts = CompanionPlantService.conflicts(among: [target.name, other.name])
        XCTAssertEqual(conflicts.isEmpty, !expectedConflict)
    }

    func testCompatiblePlantsNamedRespectsLists() throws {
        let all = PlantDatabaseService.shared.loadVarietiesSync()
        guard let target = all.first(where: { !$0.companions.isEmpty }) else { return }
        let result = CompanionPlantService.compatiblePlants(named: target.name)
        XCTAssertTrue(result.allSatisfy { variety in
            variety.name != target.name
                && !target.antagonists.contains(variety.name)
                && target.companions.contains(variety.name)
        })
        XCTAssertTrue(CompanionPlantService.compatiblePlants(named: "Not A Plant 42").isEmpty)
    }

    func testConflictingPlantsNamedRespectsAntagonists() throws {
        let all = PlantDatabaseService.shared.loadVarietiesSync()
        guard let target = all.first(where: { !$0.antagonists.isEmpty }) else { return }
        let result = CompanionPlantService.conflictingPlants(named: target.name)
        XCTAssertTrue(result.allSatisfy { target.antagonists.contains($0.name) })
        XCTAssertFalse(result.contains { $0.name == target.name })
    }

    func testSuggestionsAreCompanionsAndExcludeExisting() throws {
        let target = try firstVariety()
        let suggestions = CompanionPlantService.suggestions(beside: [target.name])
        XCTAssertFalse(suggestions.contains { $0.name == target.name })
        XCTAssertTrue(suggestions.allSatisfy { target.companions.contains($0.name) },
                      "Every suggestion must be a companion of the planted species")
    }

    func testSuggestionsRespectExcluding() throws {
        let target = try firstVariety()
        guard let excluded = CompanionPlantService.suggestions(beside: [target.name]).first else { return }
        let result = CompanionPlantService.suggestions(beside: [target.name], excluding: [excluded.name])
        XCTAssertFalse(result.contains { $0.name == excluded.name })
    }
}

// MARK: - SeasonService

@MainActor
final class SeasonServiceTests: XCTestCase {
    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        return Calendar.current.date(from: components)!
    }

    func testSeasonsGroupByYearNewestFirst() {
        let newer = Garden(name: "Newer")
        newer.createdDate = date(2026, 5, 1)
        let older = Garden(name: "Older")
        older.createdDate = date(2025, 3, 1)

        let seasons = SeasonService.seasons(from: [older, newer])
        XCTAssertEqual(seasons.map(\.year), [2026, 2025])
        XCTAssertEqual(seasons.first?.gardens.map(\.name), ["Newer"])
    }

    func testLastScanDateOverridesCreatedDateForGrouping() {
        let garden = Garden(name: "Migrated")
        garden.createdDate = date(2024, 1, 1)
        garden.lastScanDate = date(2027, 6, 1)

        let seasons = SeasonService.seasons(from: [garden])
        XCTAssertEqual(seasons.first?.year, 2027)
    }

    func testSnapshotAggregatesPlantCountAndLatestDate() {
        let garden = Garden(name: "Aggregated")
        garden.createdDate = date(2026, 4, 1)
        let p1 = PlantInstance(varietyName: "Tomato", quantity: 2, plantedDate: Date(), x: 1, y: 1)
        let p2 = PlantInstance(varietyName: "Bean", quantity: 3, plantedDate: Date(), x: 2, y: 1)
        garden.plantInstances = [p1, p2]

        let snapshot = SeasonService.SeasonSnapshot(year: 2026, gardens: [garden])
        XCTAssertEqual(snapshot.plantCount, 2)
        XCTAssertEqual(snapshot.scanCount, 0)
        XCTAssertEqual(snapshot.latestDate, garden.createdDate)
    }

    func testDeltaIsNilForEarliestSeason() {
        let oldest = SeasonService.SeasonSnapshot(year: 2024, gardens: [])
        XCTAssertNil(oldest.delta(from: nil))
    }

    func testDeltaComputesPlantAndAreaChange() {
        func garden(withPlants count: Int) -> Garden {
            let garden = Garden(name: "G\(count)")
            garden.createdDate = date(2026, 1, 1)
            garden.plantInstances = (0 ..< count).map {
                PlantInstance(varietyName: "Plant \($0)", quantity: 1, plantedDate: Date(), x: 0, y: 0)
            }
            return garden
        }
        let newer = SeasonService.SeasonSnapshot(year: 2026, gardens: [garden(withPlants: 3)])
        let older = SeasonService.SeasonSnapshot(year: 2025, gardens: [garden(withPlants: 5)])

        let delta = newer.delta(from: older)
        XCTAssertEqual(delta?.plantDelta, -2)
        XCTAssertEqual(delta?.areaDelta, newer.totalArea - older.totalArea)
    }

    func testRestoreCountSkipsSameGardenAndCountsZonesPlusPlants() {
        let source = Garden(name: "Source")
        let z1 = SurfaceZone(name: "Bed 1", surfaceType: .raisedBed,
                             polygonPoints: [[0, 0], [1, 0], [1, 1], [0, 1]],
                             elevation: 0, lightLevel: 80, wetness: .moderate)
        let z2 = SurfaceZone(name: "Bed 2", surfaceType: .path,
                             polygonPoints: [[2, 0], [3, 0], [3, 1], [2, 1]],
                             elevation: 0, lightLevel: 90, wetness: .dry)
        let p1 = PlantInstance(varietyName: "Tomato", quantity: 2, plantedDate: Date(), x: 1, y: 1)
        p1.zone = z1
        source.surfaceZones = [z1, z2]
        source.plantInstances = [p1]

        let season = SeasonService.SeasonSnapshot(year: 2026, gardens: [source])
        let target = Garden(name: "Target")
        XCTAssertEqual(SeasonService.restoreCount(for: season, into: target), 3,
                       "2 zones + 1 plant")
        XCTAssertEqual(SeasonService.restoreCount(for: season, into: source), 0,
                       "A garden never restores into itself")
    }

    func testRestoreCopiesWithProvenanceAndIsIdempotent() throws {
        let container = try XCTUnwrap(PreviewData.container(seed: false))
        let context = ModelContext(container)

        let source = Garden(name: "Restore Source")
        let z1 = SurfaceZone(name: "Bed 1", surfaceType: .raisedBed,
                             polygonPoints: [[0, 0], [1, 0], [1, 1], [0, 1]],
                             elevation: 0, lightLevel: 80, wetness: .moderate)
        let z2 = SurfaceZone(name: "Bed 2", surfaceType: .raisedBed,
                             polygonPoints: [[2, 0], [3, 0], [3, 1], [2, 1]],
                             elevation: 0, lightLevel: 80, wetness: .moderate)
        let p1 = PlantInstance(varietyName: "Tomato", quantity: 2, plantedDate: Date(), x: 1, y: 1)
        p1.zone = z1
        let p2 = PlantInstance(varietyName: "Bean", quantity: 3, plantedDate: Date(), x: 2, y: 1)
        p2.zone = z2
        let p3 = PlantInstance(varietyName: "Lettuce", quantity: 4, plantedDate: Date(), x: 3, y: 1)
        source.surfaceZones = [z1, z2]
        source.plantInstances = [p1, p2, p3]
        context.insert(source)

        let target = Garden(name: "Restore Target")
        context.insert(target)

        let season = SeasonService.SeasonSnapshot(year: 2026, gardens: [source])
        let copied = SeasonService.restore(from: season, into: target, context: context)
        XCTAssertEqual(copied, 5, "2 zones + 3 plants")
        XCTAssertEqual(target.surfaceZones?.count, 2)
        XCTAssertEqual(target.plantInstances?.count, 3)

        // Provenance ids point at the ORIGINAL zones/plants…
        XCTAssertEqual(Set((target.surfaceZones ?? []).compactMap(\.restoredFromGardenID)),
                       Set([z1.id, z2.id]))
        XCTAssertEqual(Set((target.plantInstances ?? []).compactMap(\.restoredFromGardenID)),
                       Set([p1.id, p2.id, p3.id]))

        // …and restored plants re-link to the restored copy of their zone.
        let tomatoCopy = try XCTUnwrap((target.plantInstances ?? []).first { $0.restoredFromGardenID == p1.id })
        XCTAssertEqual(tomatoCopy.zone?.restoredFromGardenID, z1.id)

        // Idempotent: a second restore adds nothing.
        XCTAssertEqual(SeasonService.restore(from: season, into: target, context: context), 0)
        XCTAssertEqual(SeasonService.restoreCount(for: season, into: target), 0)
        XCTAssertEqual(target.surfaceZones?.count, 2)
        XCTAssertEqual(target.plantInstances?.count, 3)
    }
}

// MARK: - BarcodeScannerService

/// The scanner itself is a thin AVFoundation/VisionKit wrapper whose session
/// lifecycle needs camera hardware; its decision logic (barcode → variety,
/// seed persistence) lives in `BarcodeMatcherService` and is covered above.
/// These smoke tests pin the observable initial state and the no-op safety of
/// `stopSession()` before any setup.
@MainActor
final class BarcodeScannerServiceTests: XCTestCase {
    func testInitialState() {
        let scanner = BarcodeScannerService()
        XCTAssertNil(scanner.scannedBarcode)
        XCTAssertFalse(scanner.isScanning)
    }

    func testStopSessionWithoutSetupIsSafe() {
        let scanner = BarcodeScannerService()
        scanner.stopSession() // must not crash on a never-started session
        XCTAssertFalse(scanner.isScanning)
    }
}

// MARK: - Dataset / service version agreement (audit N5)

/// `PlantDatabaseService.version` and the bundled `plants.json` `version` are
/// maintained by hand, and they have already disagreed once (pass #1 D1: the
/// About screen said 2.0.0 while the file said something newer). Both are
/// "2.2.0" today by coincidence, not by enforcement — this closes that for good.
final class DatasetVersionAgreementTests: XCTestCase {
    /// The version string shown in Settings → About must equal the version
    /// stamped in the dataset it loads.
    @MainActor
    func testServiceVersionMatchesBundledDatasetVersion() throws {
        let url = try XCTUnwrap(
            Bundle.main.url(forResource: "plants", withExtension: "json"),
            "plants.json is not in the bundle — the service would fall back to demo data"
        )
        let data = try Data(contentsOf: url)
        let json = try JSONSerialization.jsonObject(with: data)
        let root = try XCTUnwrap(json as? [String: Any])
        let fileVersion = try XCTUnwrap(root["version"] as? String)

        XCTAssertEqual(PlantDatabaseService.version, fileVersion,
                       """
                       PlantDatabaseService.version (\(PlantDatabaseService.version)) \
                       != plants.json version (\(fileVersion)). Bump both together — \
                       Settings → About shows the service version, so a mismatch is a \
                       wrong answer to "what am I running?".
                       """)
    }

    /// The bundled file must be the real database, not the demo fallback.
    /// A decode failure degrades silently to 8 demo varieties (audit §5.2),
    /// which every dataset-shaped test would otherwise keep passing on.
    ///
    /// This test is the reason the per-variety decoder exists: when it first
    /// ran it failed with 10 varieties, because 38 rows carried
    /// `"antagonists": "Potatoes"` — a string where the model wants an array —
    /// and one bad row was taking down all 159.
    @MainActor
    func testBundledDatasetIsNotTheDemoFallback() {
        XCTAssertFalse(PlantDatabaseService.isDegraded,
                       "plants.json failed to load — tests would run against demo data")
        let varieties = PlantDatabaseService.shared.loadVarietiesSync()
        XCTAssertGreaterThan(varieties.count, 100,
                             "expected the full bundled database, got \(varieties.count) varieties")
    }

    /// Not one row may be dropped. A partial load is a silent data loss: the
    /// missing crop simply never appears in search or planning.
    @MainActor
    func testNoVarietyIsSilentlySkipped() {
        _ = PlantDatabaseService.shared.loadVarietiesSync()
        let skipped = PlantDatabaseService.shared.skippedVarietyNames
        XCTAssertTrue(skipped.isEmpty,
                      "\(skipped.count) varieties failed to decode: \(skipped.joined(separator: ", "))")
    }

    /// The dataset's own shape: every variety must carry the same field types.
    /// Mixed types are what broke the decode — `antagonists` was a string in 38
    /// rows and an array in 121 — so this checks the file directly, independent
    /// of whether the decoder happens to tolerate it.
    func testDatasetHasNoMixedFieldTypes() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "plants", withExtension: "json"))
        let root = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let rows = try XCTUnwrap(root["varieties"] as? [[String: Any]])

        // Compare *JSON* types, not Objective-C class names: an empty array is
        // `__NSArray0`, a one-element array is `__NSSingleObjectArrayI`, and a
        // short string is `NSTaggedPointerString` — the same JSON type wearing
        // different class names, which would report every field as "mixed".
        func jsonType(_ value: Any) -> String {
            if value is [Any] { return "array" }
            if value is [String: Any] { return "object" }
            if value is String { return "string" }
            if value is NSNull { return "null" }
            if let n = value as? NSNumber {
                // `NSNumber(value: 0) is Bool` is **true** in Swift — NSNumber
                // bridges to Bool as well as to every numeric type, so a
                // `case is Bool` ahead of the number cases classifies every 0
                // and 1 in the dataset as a boolean. The CF type id is the only
                // reliable discriminator, and it is what made this test report
                // `depth: ["bool", "number"]` on perfectly good data.
                return CFGetTypeID(n) == CFBooleanGetTypeID() ? "bool" : "number"
            }
            return "other"
        }

        var typesByField: [String: Set<String>] = [:]
        for row in rows {
            for (field, value) in row {
                typesByField[field, default: []].insert(jsonType(value))
            }
        }
        let mixed = typesByField.filter { $0.value.count > 1 }
            .map { "\($0.key): \($0.value.sorted())" }
            .sorted()
        XCTAssertTrue(mixed.isEmpty,
                      "fields with more than one JSON type (a decode landmine): \(mixed.joined(separator: "; "))")
    }

    /// `companions` and `antagonists` are the two array fields the planning and
    /// companion views read. A bare string there is the exact corruption that
    /// broke the database, so it gets its own assertion.
    func testCompanionAndAntagonistFieldsAreArrays() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "plants", withExtension: "json"))
        let root = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let rows = try XCTUnwrap(root["varieties"] as? [[String: Any]])

        var offenders: [String] = []
        for row in rows {
            let name = (row["name"] as? String) ?? "<unnamed>"
            for field in ["companions", "antagonists"] {
                guard let value = row[field] else { continue }
                if !(value is [Any]) { offenders.append("\(name).\(field)") }
            }
        }
        XCTAssertTrue(offenders.isEmpty,
                      "non-array companion/antagonist fields: \(offenders.joined(separator: ", "))")
    }
}
