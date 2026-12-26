@testable import GardenPlanner
import XCTest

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
        let day: Double = 86400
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
        let day: Double = 86400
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

    private func window(for variety: Variety, lastFrost: String? = "Apr 15",
                        firstFrost: String? = nil) -> PlantingWindow
    {
        PlantingWindow(
            variety: variety, usdaZone: "5",
            lastFrostDate: lastFrost, firstFrostDate: firstFrost,
            lightLevel: 50, zoneType: .gardenBed
        )
    }

    func testIndoorStartWindow() throws {
        let variety = makeVariety() // no sow hints → indoorStart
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
        XCTAssertNil(w.transplantDate) // outdoor material — no transplant step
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
        XCTAssertEqual(variety.directSowBuffer, 0) // tender → at/after last frost

        let lastFrost = try XCTUnwrap(w.lastFrost)
        XCTAssertEqual(w.sowDate, lastFrost)
        XCTAssertNil(w.transplantDate)
        XCTAssertEqual(w.directSowDate, lastFrost)
    }

    func testHardyDirectSowWindow() throws {
        let variety = makeVariety(plantingType: "direct sow", frostTolerance: .hardy, sowOffset: 10)
        let w = window(for: variety)
        XCTAssertEqual(variety.directSowBuffer, -10) // hardy → before last frost

        let lastFrost = try XCTUnwrap(w.lastFrost)
        XCTAssertEqual(w.sowDate, Calendar.current.date(byAdding: .day, value: -10, to: lastFrost))
    }

    func testCustomFrostDateOverridesZone() throws {
        let w = window(for: makeVariety(), lastFrost: "Mar 1")
        let expected = try XCTUnwrap(FrostDateService.parseFrostDate("Mar 1", calendar: .current))
        XCTAssertEqual(w.lastFrost, expected)
    }
}

// MARK: - USDA zone parsing (audit N3)

/// The zone field is free text. `Int(zone) ?? 5` handled every bad input badly:
/// "99" produced frost dates in 2022 and 2029 with no feedback at all.
final class USDAZoneParsingTests: XCTestCase {
    func testPlainZonesParse() {
        for zone in 3 ... 10 {
            XCTAssertEqual(FrostDateService.parseZone("\(zone)"), zone)
        }
    }

    func testHalfZonesResolveToTheirIntegerZone() {
        // The real-world input: people type "5b", "8a", "9b".
        XCTAssertEqual(FrostDateService.parseZone("5b"), 5)
        XCTAssertEqual(FrostDateService.parseZone("8A"), 8)
        XCTAssertEqual(FrostDateService.parseZone(" 7a "), 7)
    }

    func testTwoDigitZoneIsNotTruncatedToOne() {
        // A leading-digit-only parse would read "10" as "1" and clamp to 3.
        XCTAssertEqual(FrostDateService.parseZone("10"), 10)
    }

    func testOutOfRangeZonesAreClamped() {
        XCTAssertEqual(FrostDateService.parseZone("99"), 10, "must clamp, not produce a 2029 frost date")
        XCTAssertEqual(FrostDateService.parseZone("1"), 3)
        XCTAssertEqual(FrostDateService.parseZone("0"), 3)
        XCTAssertEqual(FrostDateService.parseZone("999"), 10)
    }

    func testNonNumericInputReturnsNil() {
        XCTAssertNil(FrostDateService.parseZone("abc"))
        XCTAssertNil(FrostDateService.parseZone(""))
        XCTAssertNil(FrostDateService.parseZone("   "))
        XCTAssertNil(FrostDateService.parseZone("zone five"))
    }

    func testEffectiveZoneFallsBackToDefault() {
        XCTAssertEqual(FrostDateService.effectiveZone("abc"), FrostDateService.defaultZone)
        XCTAssertEqual(FrostDateService.effectiveZone(""), FrostDateService.defaultZone)
        XCTAssertEqual(FrostDateService.effectiveZone("5b"), 5)
    }

    // MARK: Frost dates stay in a sane year

    /// The bug that started this: zone "99" gave a first frost of
    /// Sep 15 + 1,344 days (~2029) and a last frost in 2022 — absurd dates with
    /// no feedback. Whatever is typed, the result must be a date near *now*.
    ///
    /// This deliberately does **not** assert last-frost-before-first-frost: the
    /// two describe the upcoming growing season, so in December the "last spring
    /// frost" is next April while the "first fall frost" is this December —
    /// correctly so. An earlier version asserted that ordering and failed on
    /// exactly it; the test was wrong, not the service.
    func testFrostDatesStayWithinASaneWindowForAnyInput() throws {
        let calendar = Calendar.current
        let thisYear = calendar.component(.year, from: Date())

        for input in ["3", "5", "5b", "10", "99", "abc", "", "1"] {
            let spring = try XCTUnwrap(FrostDateService.lastSpringFrostDate(for: input))
            let fall = try XCTUnwrap(FrostDateService.firstFallFrostDate(for: input))

            let springYear = calendar.component(.year, from: spring)
            let fallYear = calendar.component(.year, from: fall)

            // Within a year of now, either side — the original bug was years out.
            XCTAssertLessThan(abs(springYear - thisYear), 2,
                              "last frost for \(input) landed in \(springYear)")
            XCTAssertLessThan(abs(fallYear - thisYear), 2,
                              "first frost for \(input) landed in \(fallYear)")

            // The pair is one growing season or one winter apart depending on
            // which side of the year "now" falls on. In December the two dates
            // are ~46 days apart (this December → next February), which is the
            // *winter*, not a short season. Bound the span rather than assume
            // which of the two it is — an earlier version demanded 120…300 and
            // failed on exactly that.
            let gapDays = abs(calendar.dateComponents([.day], from: spring, to: fall).day ?? 0)
            XCTAssertGreaterThan(gapDays, 30, "frost dates implausibly close for \(input)")
            XCTAssertLessThan(gapDays, 330, "frost dates implausibly far apart for \(input)")
        }
    }

    /// The doc comments used to claim zone 5 first frost = Oct 15 while the
    /// formula produced Oct 13 (and zone 10: Jan 1 vs Dec 22). These pin the
    /// table in the comments to the formula, so they can't drift again.
    func testDocumentedFrostTableMatchesTheFormula() {
        let calendar = Calendar.current
        /// Tuples aren't `Equatable`, so compare as "M/D" strings.
        func monthDay(_ date: Date) -> String {
            let c = calendar.dateComponents([.month, .day], from: date)
            return "\(c.month ?? 0)/\(c.day ?? 0)"
        }

        // Last spring frost, from the table on `lastSpringFrostDate`.
        let spring: [Int: String] = [3: "5/15", 4: "5/1", 5: "4/17", 6: "4/3",
                                     7: "3/20", 8: "3/6", 9: "2/20", 10: "2/6"]
        for (zone, expected) in spring {
            let date = FrostDateService.lastSpringFrostDate(for: "\(zone)")!
            XCTAssertEqual(monthDay(date), expected, "zone \(zone) last frost")
        }

        // First fall frost, from the table on `firstFallFrostDate`.
        let fall: [Int: String] = [3: "9/15", 4: "9/29", 5: "10/13", 6: "10/27",
                                   7: "11/10", 8: "11/24", 9: "12/8", 10: "12/22"]
        for (zone, expected) in fall {
            let date = FrostDateService.firstFallFrostDate(for: "\(zone)")!
            XCTAssertEqual(monthDay(date), expected, "zone \(zone) first frost")
        }
    }
}
