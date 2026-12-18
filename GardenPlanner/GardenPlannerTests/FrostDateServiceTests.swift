import XCTest
@testable import GardenPlanner

/// Frost-date parsing, USDA-zone approximations, and PlantingWindow date math.
final class FrostDateServiceTests: XCTestCase {

    // MARK: - parseFrostDate

    func testParseFrostDateValidMonthDay() throws {
        let parsed = try XCTUnwrap(FrostDateService.parseFrostDate("Apr 15", calendar: .current))
        let comps = Calendar.current.dateComponents([.month, .day], from: parsed)
        XCTAssertEqual(comps.month, 4)
        XCTAssertEqual(comps.day, 15)
        // Season rolls forward: this year's date if still ahead, else next year's —
        // either way it must not be in the past.
        XCTAssertGreaterThanOrEqual(parsed, Date().addingTimeInterval(-60))
    }

    func testParseFrostDateFullMonthName() throws {
        let parsed = try XCTUnwrap(FrostDateService.parseFrostDate("December 31", calendar: .current))
        let comps = Calendar.current.dateComponents([.month, .day], from: parsed)
        XCTAssertEqual(comps.month, 12)
        XCTAssertEqual(comps.day, 31)
    }

    func testParseFrostDateInvalidInputs() {
        XCTAssertNil(FrostDateService.parseFrostDate("", calendar: .current))
        XCTAssertNil(FrostDateService.parseFrostDate("banana", calendar: .current))
        XCTAssertNil(FrostDateService.parseFrostDate("Apr", calendar: .current))
        XCTAssertNil(FrostDateService.parseFrostDate("xyz 15", calendar: .current))
    }

    // MARK: - USDA zone approximations

    func testLastSpringFrostZoneSpacing() throws {
        let z3 = try XCTUnwrap(FrostDateService.lastSpringFrostDate(for: "3"))
        let z4 = try XCTUnwrap(FrostDateService.lastSpringFrostDate(for: "4"))
        let z9 = try XCTUnwrap(FrostDateService.lastSpringFrostDate(for: "9"))
        let day: Double = 86_400
        // Warmer zones see last frost earlier; ~14 days per zone step.
        // Tolerance absorbs DST transitions between the computed dates.
        XCTAssertEqual(z4.timeIntervalSince(z3), -14 * day, accuracy: 7200)
        XCTAssertEqual(z9.timeIntervalSince(z3), -84 * day, accuracy: 7200)
    }

    func testLastSpringFrostInvalidZoneFallsBackToZone5() throws {
        let fallback = try XCTUnwrap(FrostDateService.lastSpringFrostDate(for: "abc"))
        let z5 = try XCTUnwrap(FrostDateService.lastSpringFrostDate(for: "5"))
        XCTAssertEqual(fallback, z5)
    }

    func testFirstFallFrostZoneSpacing() throws {
        let z3 = try XCTUnwrap(FrostDateService.firstFallFrostDate(for: "3"))
        let z5 = try XCTUnwrap(FrostDateService.firstFallFrostDate(for: "5"))
        let z9 = try XCTUnwrap(FrostDateService.firstFallFrostDate(for: "9"))
        let day: Double = 86_400
        XCTAssertEqual(z5.timeIntervalSince(z3), 28 * day, accuracy: 7200)
        XCTAssertEqual(z9.timeIntervalSince(z3), 84 * day, accuracy: 7200)
    }

    // MARK: - PlantingWindow date math

    private func makeVariety(
        sowStart: String? = nil,
        plantingType: String? = nil,
        frostTolerance: FrostTolerance = .hardy,
        sowOffset: Int = 14,
        directSowOffset: Int? = nil,
        transplantOffset: Int = 7,
        plantingSeason: PlantingSeason = .spring,
        daysToMature: Int = 60
    ) -> Variety {
        Variety(
            name: "Test Crop", family: "Test", category: .vegetable,
            spacing: 10, depth: 1, daysToMature: daysToMature,
            sunReq: .fullSun, moistureReq: .moderate,
            frostTolerance: frostTolerance, waterNeed: .moderate,
            sowOffset: sowOffset, directSowOffset: directSowOffset,
            transplantOffset: transplantOffset, plantingSeason: plantingSeason,
            harvestWindow: 30, sfgPerSquare: 1,
            sowStart: sowStart, plantingType: plantingType
        )
    }

    private func window(for variety: Variety, lastFrost: String? = "Apr 15", firstFrost: String? = nil) -> PlantingWindow {
        PlantingWindow(
            variety: variety, usdaZone: "5",
            lastFrostDate: lastFrost, firstFrostDate: firstFrost,
            lightLevel: 50, zoneType: .gardenBed
        )
    }

    func testIndoorStartWindow() throws {
        let variety = makeVariety()  // no sow hints → indoorStart
        let w = window(for: variety)
        XCTAssertEqual(w.variety.sowMethod, .indoorStart)

        let lastFrost = try XCTUnwrap(w.lastFrost)
        let cal = Calendar.current
        // Replicate the implementation's exact op chain so DST can't skew equality.
        let expectedSow = try XCTUnwrap(cal.date(byAdding: .day, value: -14, to: lastFrost))
        XCTAssertEqual(w.sowDate, expectedSow)
        // transplantOffset is signed relative to the last frost: +7 sets out a
        // week AFTER it. The pre-2.1 math subtracted, which is why a data set
        // full of 0s pinned every transplant reminder to the frost date itself.
        XCTAssertEqual(w.transplantDate, cal.date(byAdding: .day, value: 7, to: lastFrost))
        XCTAssertEqual(w.harvestDate, cal.date(byAdding: .day, value: 60, to: expectedSow))
    }

    /// v2.1.0: an explicit directSowOffset overrides the frost-tolerance guess in
    /// both directions — hardy crops go in before the frost, tender crops after.
    func testExplicitDirectSowOffsetWinsOverHeuristic() throws {
        let early = makeVariety(plantingType: "Seed (direct sow)", frostTolerance: .tender,
                                sowOffset: 60, directSowOffset: -21)
        XCTAssertEqual(early.directSowBuffer, -21)

        let late = makeVariety(plantingType: "Seed (direct sow)", frostTolerance: .hardy,
                               sowOffset: 60, directSowOffset: 14)
        XCTAssertEqual(late.directSowBuffer, 14)

        let w = window(for: late)
        let lastFrost = try XCTUnwrap(w.lastFrost)
        XCTAssertEqual(w.sowDate, Calendar.current.date(byAdding: .day, value: 14, to: lastFrost))
    }

    // MARK: - Planting seasons (v2.2.0)

    /// Fall plantings anchor to the FIRST frost: garlic and the spring bulbs
    /// must be scheduled in autumn, never pinned to the spring last frost.
    func testFallVarietyWindowAnchorsToFirstFrost() throws {
        let variety = makeVariety(plantingType: "Bulbs (fall planted)", directSowOffset: -14,
                                  plantingSeason: .fall)
        let w = window(for: variety, firstFrost: "Oct 15")
        let firstFrost = try XCTUnwrap(w.firstFrost)
        let expected = Calendar.current.date(byAdding: .day, value: -14, to: firstFrost)
        XCTAssertEqual(w.sowDate, expected)
        XCTAssertEqual(w.directSowDate, expected)
        XCTAssertNil(w.transplantDate)  // outdoor material — no transplant step
    }

    /// No custom first frost in the profile → the USDA-zone first-fall-frost
    /// approximation takes over; the window still lands in autumn.
    func testFallVarietyUsesZoneFirstFrostWhenNoCustomDate() throws {
        let variety = makeVariety(plantingType: "Sets (cloves)", directSowOffset: -30,
                                  plantingSeason: .fall)
        let w = window(for: variety)
        let firstFrost = try XCTUnwrap(w.firstFrost)
        XCTAssertEqual(w.sowDate, Calendar.current.date(byAdding: .day, value: -30, to: firstFrost))
    }

    /// "Spring or fall" perennials schedule from the last frost like everything
    /// else — the autumn option lives in the sowing note.
    func testEvergreenVarietyAnchorsToLastFrost() throws {
        let variety = makeVariety(plantingType: "Transplant (divisions)", directSowOffset: -7,
                                  plantingSeason: .evergreen)
        let w = window(for: variety, firstFrost: "Oct 15")
        let lastFrost = try XCTUnwrap(w.lastFrost)
        XCTAssertEqual(w.sowDate, Calendar.current.date(byAdding: .day, value: -7, to: lastFrost))
    }

    func testTenderDirectSowWindow() throws {
        let variety = makeVariety(plantingType: "Seed (direct sow)", frostTolerance: .tender, sowOffset: 10)
        let w = window(for: variety)
        XCTAssertEqual(variety.sowMethod, .directSow)
        XCTAssertEqual(variety.directSowBuffer, 0)  // tender → at/after last frost

        let lastFrost = try XCTUnwrap(w.lastFrost)
        XCTAssertEqual(w.sowDate, lastFrost)
        XCTAssertNil(w.transplantDate)
        XCTAssertEqual(w.directSowDate, lastFrost)
    }

    func testHardyDirectSowWindow() throws {
        let variety = makeVariety(plantingType: "direct sow", frostTolerance: .hardy, sowOffset: 10)
        let w = window(for: variety)
        XCTAssertEqual(variety.directSowBuffer, -10)  // hardy → before last frost

        let lastFrost = try XCTUnwrap(w.lastFrost)
        XCTAssertEqual(w.sowDate, Calendar.current.date(byAdding: .day, value: -10, to: lastFrost))
    }

    func testCustomFrostDateOverridesZone() throws {
        let w = window(for: makeVariety(), lastFrost: "Mar 1")
        let expected = try XCTUnwrap(FrostDateService.parseFrostDate("Mar 1", calendar: .current))
        XCTAssertEqual(w.lastFrost, expected)
    }
}
