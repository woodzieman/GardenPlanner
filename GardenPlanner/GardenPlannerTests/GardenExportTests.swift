import XCTest
@testable import GardenPlanner

/// Export/import round trips: zone membership (audit §4.1) and legacy v1 compatibility.
final class GardenExportTests: XCTestCase {

    /// A garden exercising the tricky cases: three zones (only two plantable),
    /// a plant in the *last* zone (the case v1 flattened), and a zone-less plant.
    private func sampleGarden() -> Garden {
        let garden = Garden(name: "Backyard", details: "Test garden")
        garden.profile?.units = .imperial

        let bed = SurfaceZone(name: "Bed", surfaceType: .gardenBed, polygonPoints: [[0, 0], [1, 0], [1, 1], [0, 1]])
        let path = SurfaceZone(name: "Path", surfaceType: .path)
        let raised = SurfaceZone(name: "Raised", surfaceType: .raisedBed)
        garden.surfaceZones.append(contentsOf: [bed, path, raised])

        let tomato = PlantInstance(varietyName: "Tomatoes", quantity: 3)
        tomato.zone = raised   // index 2 — the case v1 flattened to the first zone
        let basil = PlantInstance(varietyName: "Basil", quantity: 2)
        basil.zone = bed       // index 0
        let loose = PlantInstance(varietyName: "Dandelion", quantity: 1)  // no zone
        garden.plantInstances.append(contentsOf: [tomato, basil, loose])
        return garden
    }

    func testCurrentVersionIs2() {
        XCTAssertEqual(GardenExport.currentVersion, 2)
    }

    func testEncodeDecodeRoundTripPreservesFields() throws {
        let garden = sampleGarden()
        let data = try XCTUnwrap(GardenExportService.encode(garden))
        let export = try XCTUnwrap(GardenExportService.decode(data))

        XCTAssertEqual(export.version, 2)
        XCTAssertEqual(export.name, "Backyard")
        XCTAssertEqual(export.units, .imperial)
        XCTAssertEqual(export.zones.count, 3)
        XCTAssertEqual(export.plants.count, 3)
    }

    func testZoneIndexSurvivesRoundTrip() throws {
        let garden = sampleGarden()
        let data = try XCTUnwrap(GardenExportService.encode(garden))
        let export = try XCTUnwrap(GardenExportService.decode(data))

        // The export records each plant's zone by index.
        let tomato = try XCTUnwrap(export.plants.first { $0.varietyName == "Tomatoes" })
        let basil = try XCTUnwrap(export.plants.first { $0.varietyName == "Basil" })
        let loose = try XCTUnwrap(export.plants.first { $0.varietyName == "Dandelion" })
        XCTAssertEqual(tomato.zoneIndex, 2)  // Raised Bed
        XCTAssertEqual(basil.zoneIndex, 0)   // Garden Bed
        XCTAssertNil(loose.zoneIndex)

        // Re-import preserves zone membership instead of flattening (audit §4.1).
        let imported = GardenExportService.makeGarden(from: export)
        let importedTomato = try XCTUnwrap(imported.plantInstances.first { $0.varietyName == "Tomatoes" })
        let importedBasil = try XCTUnwrap(imported.plantInstances.first { $0.varietyName == "Basil" })
        let importedLoose = try XCTUnwrap(imported.plantInstances.first { $0.varietyName == "Dandelion" })
        XCTAssertEqual(importedTomato.zone?.name, "Raised")
        XCTAssertEqual(importedBasil.zone?.name, "Bed")
        // Zone-less plant falls back to the first *plantable* zone.
        XCTAssertEqual(importedLoose.zone?.name, "Bed")
    }

    func testLegacyV1ExportWithoutZoneIndexFallsBackToFirstPlantableZone() throws {
        // A v1 export has no `zoneIndex` key at all, and its first zone is a
        // non-plantable path — the fallback must skip it.
        let json = """
        {"version":1,"exportedAt":"2026-01-01T00:00:00Z","name":"Old","details":"",\
        "usdaZone":"5","householdSize":1,"units":"Metric (m, cm)",\
        "zones":[{"name":"Path","surfaceType":"Foot Path","polygonPoints":[],\
        "elevation":0,"lightLevel":50,"wetness":"Moderate","notes":""},\
        {"name":"Bed","surfaceType":"Garden Bed","polygonPoints":[],"elevation":0,\
        "lightLevel":50,"wetness":"Moderate","notes":""}],\
        "plants":[{"varietyName":"Kale","quantity":2,"status":"Planted","notes":""}]}
        """
        let export = try XCTUnwrap(GardenExportService.decode(Data(json.utf8)))
        XCTAssertEqual(export.version, 1)
        XCTAssertNil(export.plants.first?.zoneIndex)

        let imported = GardenExportService.makeGarden(from: export)
        XCTAssertEqual(imported.plantInstances.first?.zone?.name, "Bed")
    }

    func testDecodeGarbageReturnsNil() {
        XCTAssertNil(GardenExportService.decode(Data("not json".utf8)))
    }
}
