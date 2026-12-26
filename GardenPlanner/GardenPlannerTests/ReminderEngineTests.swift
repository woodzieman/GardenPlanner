@testable import GardenPlanner
import XCTest

/// Weather-driven reminder engine: ENSO shifts, per-plant weather gates,
/// transplant windows, and the stable keys that keep notifications from
/// piling up across daily polls.
final class ReminderEngineTests: XCTestCase {
    // MARK: - Helpers

    private var calendar: Calendar { .current }

    /// A fixed "today" so every assertion is deterministic.
    private let today = Calendar.current.date(from: DateComponents(year: 2027, month: 3, day: 1))!

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day))!
    }

    /// A forecast day `offset` days after `today`.
    ///
    /// `minC`/`maxC` default to a mild, calm day so callers that only need the
    /// day's identity (`.id`) or date (`.date`) can write `day(offset)` without
    /// spelling out temperatures they don't care about.
    private func day(
        _ offset: Int,
        minC: Double = 10,
        maxC: Double = 16,
        gustKph: Double = 10,
        precipMM: Double = 0
    ) -> WeatherService.DailyForecast {
        let base = Calendar.current.date(byAdding: .day, value: offset, to: today)!
        return WeatherService.DailyForecast(
            date: Calendar.current.startOfDay(for: base),
            minC: minC, maxC: maxC,
            precipitationMM: precipMM, windKph: gustKph / 2, gustKph: gustKph
        )
    }

    private func variety(
        _ name: String,
        tolerance: FrostTolerance = .tender,
        sowOffset: Int = 60,
        transplantOffset: Int = 0,
        directSowOffset: Int? = nil,
        plantingSeason: PlantingSeason = .spring,
        sowStart: String? = "Start indoors 6-8 weeks before last frost",
        plantingType: String? = "Transplant"
    ) -> Variety {
        Variety(
            name: name, family: "", category: .vegetable,
            spacing: 20, depth: 2, daysToMature: 70,
            sunReq: .fullSun, moistureReq: .moderate,
            frostTolerance: tolerance, waterNeed: .moderate,
            sowOffset: sowOffset, directSowOffset: directSowOffset,
            transplantOffset: transplantOffset, plantingSeason: plantingSeason,
            harvestWindow: 70, sfgPerSquare: 1,
            sowStart: sowStart, plantingType: plantingType
        )
    }

    private func context(
        on day: Date? = nil,
        lastFrost: Date? = nil,
        phase: ClimatePhase = .normal,
        forecast: [WeatherService.DailyForecast] = [],
        extraShiftDays: Int = 0
    ) -> ReminderContext {
        ReminderContext(
            today: day ?? self.today,
            lastFrost: lastFrost ?? date(2027, 4, 15),
            firstFrost: date(2027, 10, 15),
            phase: phase,
            extraShiftDays: extraShiftDays,
            forecast: forecast
        )
    }

    private func plant(
        _ name: String,
        variety: Variety?,
        status: PlantStatus = .seedling,
        sown: Date? = nil,
        exposure: WindExposure? = nil,
        zone: String? = nil,
        quantity: Int = 1
    ) -> ReminderPlant {
        ReminderPlant(
            id: UUID(), name: name, variety: variety,
            stage: ReminderEngine.stage(for: status) ?? .indoors,
            sownDate: sown, plantedDate: sown,
            windExposure: exposure, zoneName: zone, quantity: quantity
        )
    }

    // MARK: - Climate phase

    func testClimatePhaseShiftsFrostDatesInOppositeDirections() {
        let base = date(2027, 4, 15)
        let firstFrost = date(2027, 10, 15)

        let normal = ReminderContext(today: today, lastFrost: base, firstFrost: firstFrost, phase: .normal)
        XCTAssertEqual(normal.adjustedLastFrost, base)
        XCTAssertEqual(normal.totalShiftDays, 0)

        let elNino = ReminderContext(today: today, lastFrost: base, firstFrost: firstFrost, phase: .elNino)
        XCTAssertEqual(elNino.adjustedLastFrost, date(2027, 4, 8)) // spring frost a week early
        XCTAssertEqual(elNino.adjustedFirstFrost, date(2027, 10, 22)) // fall frost a week late
        XCTAssertEqual(elNino.totalShiftDays, -7)

        let laNina = ReminderContext(today: today, lastFrost: base, firstFrost: firstFrost, phase: .laNina)
        XCTAssertEqual(laNina.adjustedLastFrost, date(2027, 4, 22))
        XCTAssertEqual(laNina.adjustedFirstFrost, date(2027, 10, 8))
        XCTAssertEqual(laNina.totalShiftDays, 7)
    }

    func testExtraShiftStacksWithClimatePhase() {
        let ctx = context(phase: .laNina, extraShiftDays: 5)
        XCTAssertEqual(ctx.totalShiftDays, 12)
        XCTAssertEqual(ctx.adjustedLastFrost, date(2027, 4, 27))
    }

    // MARK: - Sowing dates

    func testIndoorStartSowTargetIsSowOffsetBeforeAdjustedLastFrost() {
        let tomatoes = variety("Tomatoes")
        XCTAssertEqual(tomatoes.sowMethod, .indoorStart)

        XCTAssertEqual(ReminderEngine.sowTarget(for: tomatoes, context: context()), date(2027, 2, 14))
        XCTAssertEqual(
            ReminderEngine.sowTarget(for: tomatoes, context: context(phase: .elNino)),
            date(2027, 2, 7) // a week earlier in an El Niño year
        )
        XCTAssertEqual(
            ReminderEngine.sowTarget(for: tomatoes, context: context(phase: .laNina)),
            date(2027, 2, 21)
        )
    }

    func testDirectSowHardyCropGoesInBeforeLastFrost() {
        let carrots = variety(
            "Carrots", tolerance: .hardy, sowOffset: 30,
            sowStart: "Direct sow, succession plant every 2-3 weeks", plantingType: "Seeded directly"
        )
        XCTAssertEqual(carrots.sowMethod, .directSow)
        XCTAssertEqual(carrots.directSowBuffer, -30)
        XCTAssertEqual(ReminderEngine.sowTarget(for: carrots, context: context()), date(2027, 3, 16))
    }

    // MARK: - Planting seasons (v2.2.0)

    /// The point of the fix: fall plantings target the FIRST frost, so the app
    /// stops telling people to plant garlic at the last spring frost.
    func testFallSowTargetAnchorsToFirstFrost() throws {
        let garlic = variety("Garlic", tolerance: .hardy, sowOffset: 0,
                             directSowOffset: -30, plantingSeason: .fall,
                             sowStart: "Plant cloves 4-5 weeks before ground freezes (fall)",
                             plantingType: "Sets (cloves)")
        XCTAssertEqual(garlic.sowMethod, .plantMaterial)
        // Context: last frost Apr 15 2027, first frost Oct 15 2027.
        XCTAssertEqual(
            ReminderEngine.sowTarget(for: garlic, context: context()),
            date(2027, 9, 15) // Oct 15 − 30 days, NOT Apr 15 − 30
        )
    }

    /// The user's fine-tune and the ENSO phase apply to the fall frost too —
    /// La Niña pulls the first frost a week earlier.
    func testFallTargetHonoursFirstFrostShift() throws {
        let garlic = variety("Garlic", tolerance: .hardy, sowOffset: 0,
                             directSowOffset: -30, plantingSeason: .fall,
                             sowStart: "Plant cloves in fall", plantingType: "Sets (cloves)")
        let ctx = context(phase: .laNina, extraShiftDays: 3)
        // Oct 15 − 7 (La Niña) − 3 (fine-tune) − 30 (buffer)
        XCTAssertEqual(
            ReminderEngine.sowTarget(for: garlic, context: ctx),
            date(2027, 9, 11)
        )
    }

    /// No first frost in the context → a fall crop degrades to the last-frost
    /// anchor instead of vanishing from the reminder list.
    func testFallSowTargetFallsBackToLastFrostWithoutFirstFrost() throws {
        let garlic = variety("Garlic", tolerance: .hardy, sowOffset: 0,
                             directSowOffset: -30, plantingSeason: .fall,
                             sowStart: "Plant cloves in fall", plantingType: "Sets (cloves)")
        let ctx = ReminderContext(today: today, lastFrost: date(2027, 4, 15), firstFrost: nil)
        XCTAssertEqual(
            ReminderEngine.sowTarget(for: garlic, context: ctx),
            date(2027, 3, 16) // Apr 15 − 30
        )
    }

    /// "Spring or fall" perennials schedule from spring like everything else.
    func testEvergreenSowTargetMatchesSpring() throws {
        let hosta = variety("Hostas", tolerance: .hardy,
                            directSowOffset: -7, plantingSeason: .evergreen,
                            sowStart: "Plant division in spring or fall",
                            plantingType: "Transplant (division)")
        XCTAssertEqual(
            ReminderEngine.sowTarget(for: hosta, context: context()),
            date(2027, 4, 8) // Apr 15 − 7
        )
    }

    /// The fall nudge speaks autumn: "Plant" (not "Sow") and first-frost copy —
    /// the exact bug that made tulip reminders useless in April.
    func testFallSeedReminderUsesFirstFrostCopy() throws {
        let garlic = variety("Garlic", tolerance: .hardy, sowOffset: 0,
                             directSowOffset: -30, plantingSeason: .fall,
                             sowStart: "Plant cloves 4-5 weeks before ground freezes (fall)",
                             plantingType: "Sets (cloves)")
        // Sep 1 2027 → inside the 30-day look-ahead of the Sep 15 target.
        let set = ReminderEngine.reminders(plants: [], seeds: [garlic], context: context(on: date(2027, 9, 1)))
        let reminder = try XCTUnwrap(set.reminders.first)
        XCTAssertTrue(reminder.title.hasPrefix("Plant Garlic"), reminder.title)
        XCTAssertTrue(reminder.detail.contains("first frost"), reminder.detail)
        XCTAssertTrue(reminder.detail.contains("Plant in the garden"), reminder.detail)
        XCTAssertFalse(reminder.detail.contains("last frost"), reminder.detail)
    }

    func testSeedReminderAppearsInsideWindowAndGoesOverdue() {
        let tomatoes = variety("Tomatoes") // sow target Feb 14 in a normal year

        // Two days before the target → actionable, with a notification date.
        let ahead = ReminderEngine.reminders(
            plants: [], seeds: [tomatoes], context: context(on: date(2027, 2, 12))
        )
        XCTAssertEqual(ahead.reminders.count, 1)
        XCTAssertEqual(ahead.reminders.first?.kind, .startSeeds)
        XCTAssertNotNil(ahead.reminders.first?.notifiesOn)

        // Six weeks out → too far ahead to nag about.
        let farOff = ReminderEngine.reminders(
            plants: [], seeds: [tomatoes], context: context(on: date(2027, 1, 1))
        )
        XCTAssertTrue(farOff.reminders.isEmpty)

        // Five days past the target but inside the grace period → flagged late.
        let late = ReminderEngine.reminders(
            plants: [], seeds: [tomatoes], context: context(on: date(2027, 2, 19))
        )
        XCTAssertEqual(late.reminders.count, 1)
        XCTAssertTrue(late.reminders.first?.title.contains("running late") == true)

        // Well past the grace period → this window has closed.
        let missed = ReminderEngine.reminders(
            plants: [], seeds: [tomatoes], context: context(on: date(2027, 3, 1))
        )
        XCTAssertTrue(missed.reminders.isEmpty)
    }

    // MARK: - Weather gates

    func testHardenOffDayNeedsWarmCalmNightAboveFreezing() {
        let tender = FrostTolerance.tender
        XCTAssertTrue(ReminderEngine.isHardenOffDay(day(0, minC: 6, maxC: 16), tolerance: tender))
        XCTAssertFalse(ReminderEngine.isHardenOffDay(day(0, minC: 6, maxC: 10), tolerance: tender)) // too cold
        XCTAssertFalse(ReminderEngine.isHardenOffDay(
            day(0, minC: 2, maxC: 16),
            tolerance: tender
        )) // near-freezing night
        XCTAssertFalse(ReminderEngine.isHardenOffDay(
            day(0, minC: 6, maxC: 16, gustKph: 40),
            tolerance: tender
        )) // too gusty
        // A hardy crop is fine on that same cold, gusty day.
        XCTAssertTrue(ReminderEngine.isHardenOffDay(day(0, minC: 2, maxC: 16, gustKph: 40), tolerance: .hardy))
    }

    func testExposedBedTightensTheGustLimit() {
        XCTAssertEqual(ReminderEngine.gustLimit(tolerance: .tender, exposure: nil), 25, accuracy: 0.01)
        XCTAssertEqual(ReminderEngine.gustLimit(tolerance: .tender, exposure: .exposed), 17.5, accuracy: 0.01)
        XCTAssertEqual(ReminderEngine.gustLimit(tolerance: .tender, exposure: .coastal), 17.5, accuracy: 0.01)
        XCTAssertEqual(ReminderEngine.gustLimit(tolerance: .tender, exposure: .sheltered), 30, accuracy: 0.01)
    }

    func testPlantingDayUsesPerToleranceNightThreshold() {
        // 9 °C nights: fine for light-frost crops, not for tender ones.
        let mild = day(0, minC: 9, maxC: 18)
        XCTAssertTrue(ReminderEngine.isPlantingDay(mild, tolerance: .lightFrost))
        XCTAssertFalse(ReminderEngine.isPlantingDay(mild, tolerance: .tender))
        XCTAssertTrue(ReminderEngine.isPlantingDay(mild, tolerance: .moderateFrost))
    }

    // MARK: - Transplant windows

    func testTransplantWindowNeedsConsecutiveWarmDays() {
        let days = [
            day(0, minC: 8, maxC: 15), // too cold
            day(1, minC: 11, maxC: 17),
            day(2, minC: 12, maxC: 18),
            day(3, minC: 11, maxC: 17),
            day(4, minC: 6, maxC: 14),
        ]
        let window = ReminderEngine.firstTransplantWindow(in: days, tolerance: .tender)
        XCTAssertEqual(window?.id, day(1).id)
    }

    func testTenderCropsSkipAWindowFollowedByFrost() {
        let days = [
            day(0, minC: 11, maxC: 17),
            day(1, minC: 12, maxC: 18),
            day(2, minC: 11, maxC: 17),
            day(3, minC: 9, maxC: 16),
            day(4, minC: -1, maxC: 8), // freeze inside the following week
            day(5, minC: 10, maxC: 16),
        ]
        XCTAssertNil(ReminderEngine.firstTransplantWindow(in: days, tolerance: .tender))
        // Hardy crops don't care about a late freeze.
        XCTAssertNotNil(ReminderEngine.firstTransplantWindow(in: days, tolerance: .hardy))
    }

    func testTransplantWindowRespectsEarliestDate() {
        let days = (0 ..< 6).map { day($0, minC: 12, maxC: 18) }
        let window = ReminderEngine.firstTransplantWindow(
            in: days, tolerance: .tender, earliest: date(2027, 3, 4) // today + 3
        )
        XCTAssertEqual(window?.id, day(3).id)
    }

    // MARK: - Frost protection

    func testFrostRiskDaysUseToleranceAndPhaseCushion() {
        let days = [day(0, minC: 3, maxC: 12), day(1, minC: 7, maxC: 15)]

        XCTAssertEqual(ReminderEngine.frostRiskDays(in: days, tolerance: .tender).count, 1) // 3 < 5
        XCTAssertTrue(ReminderEngine.frostRiskDays(in: days, tolerance: .hardy).isEmpty) // 3 > −4

        // La Niña adds a degree of caution; El Niño takes a little off.
        let borderline = [day(0, minC: 5, maxC: 12)]
        XCTAssertEqual(ReminderEngine.frostRiskDays(in: borderline, tolerance: .tender, phase: .laNina).count, 1)
        XCTAssertTrue(ReminderEngine.frostRiskDays(in: borderline, tolerance: .tender, phase: .elNino).isEmpty)
    }

    func testFrostProtectionReminderFiresOncePerColdNightRun() {
        let tomatoes = variety("Tomatoes")
        let days = [day(2, minC: 1, maxC: 12), day(3, minC: 0, maxC: 11), day(4, minC: 8, maxC: 18)]
        let plants = [plant("Tomatoes", variety: tomatoes, status: .planted)]

        let set = ReminderEngine.reminders(
            plants: plants, seeds: [], context: context(forecast: days)
        )
        let protection = set.reminders.filter { $0.kind == .frostProtection }
        XCTAssertEqual(protection.count, 1)
        XCTAssertEqual(protection.first?.date, day(2).date)
        XCTAssertTrue(protection.first?.detail.contains("2 cold nights") == true)
    }

    // MARK: - Seedling stage reminders

    func testSeedlingsGetHardeningOffStepsOnlyOnFeasibleDays() {
        let tomatoes = variety("Tomatoes") // tender → 7-day harden-off window
        let days = (0 ..< 10).map { day($0, minC: 7, maxC: 17) } // Mar 1–10, warm and calm
        let seedling = plant("Tomatoes", variety: tomatoes, status: .seedling, sown: date(2027, 1, 20))

        let set = ReminderEngine.reminders(
            plants: [seedling], seeds: [],
            context: context(lastFrost: date(2027, 3, 10), forecast: days)
        )
        let hardening = set.reminders.filter { $0.kind == .hardenOff }
        // Transplant Mar 10 − 6 days = Mar 4 start, and the outlook covers it.
        XCTAssertEqual(hardening.count, 7)
        XCTAssertTrue(hardening.first?.title.contains("day 1 of 7") == true)
        XCTAssertTrue(hardening.last?.title.contains("day 7 of 7") == true)
    }

    func testGustyForecastSkipsHardeningOffDays() {
        let tomatoes = variety("Tomatoes")
        var days = (0 ..< 10).map { day($0, minC: 7, maxC: 17) }
        // The window opens Mar 4 (last frost Mar 10 − 6 days), so gales on its
        // first three days must skip those steps entirely.
        days[3] = day(3, minC: 7, maxC: 17, gustKph: 55)
        days[4] = day(4, minC: 7, maxC: 17, gustKph: 55)
        days[5] = day(5, minC: 7, maxC: 17, gustKph: 55)

        let set = ReminderEngine.reminders(
            plants: [plant("Tomatoes", variety: tomatoes, status: .seedling, sown: date(2027, 1, 20))],
            seeds: [],
            context: context(lastFrost: date(2027, 3, 10), forecast: days)
        )
        let hardening = set.reminders.filter { $0.kind == .hardenOff }
        // Mar 4–6 were gales: the first feasible step is Mar 7, "day 4 of 7".
        XCTAssertEqual(hardening.count, 4) // Mar 7–10 only
        XCTAssertEqual(hardening.first?.date, day(6).date)
        XCTAssertTrue(hardening.first?.title.contains("day 4 of 7") == true)
        XCTAssertTrue(hardening.last?.title.contains("day 7 of 7") == true)
    }

    func testTransplantReminderWaitsForSeedlingAge() {
        let tomatoes = variety("Tomatoes") // tender → 28 days from sowing
        // Warm stretch from Mar 20, but sown Feb 25 → not big enough until Mar 25.
        let days = (19 ..< 27).map { day($0, minC: 12, maxC: 19) }
        let seedling = plant("Tomatoes", variety: tomatoes, status: .seedling, sown: date(2027, 2, 25))

        let set = ReminderEngine.reminders(
            plants: [seedling], seeds: [],
            context: context(lastFrost: date(2027, 3, 20), forecast: days)
        )
        let transplant = set.reminders.first { $0.kind == .transplantOutside }
        XCTAssertNotNil(transplant)
        XCTAssertEqual(transplant?.date, date(2027, 3, 25)) // age gate wins over weather
        XCTAssertTrue(transplant?.detail.contains("hold until then") == true)
    }

    // MARK: - Dedupe / identity

    func testReminderKeysAreStableAcrossPolls() {
        let tomatoes = variety("Tomatoes")
        // Feb 12 sits inside the sow window (target Feb 14, 7-day grace), so
        // both polls actually produce a reminder whose key can be compared.
        let on = date(2027, 2, 12)
        let first = ReminderEngine.reminders(plants: [], seeds: [tomatoes], context: context(on: on))
        let second = ReminderEngine.reminders(plants: [], seeds: [tomatoes], context: context(on: on))
        XCTAssertEqual(first.reminders.map(\.id), second.reminders.map(\.id))

        // Flipping the ENSO toggle moves the date, so the key changes and the
        // old notification is replaced rather than duplicated.
        let elNino = ReminderEngine.reminders(
            plants: [], seeds: [tomatoes], context: context(on: on, phase: .elNino)
        )
        XCTAssertNotEqual(first.reminders.first?.id, elNino.reminders.first?.id)
    }

    func testDuplicatePlantsOfOneCropCollapseIntoASingleReminder() {
        let kale = variety("Kale", tolerance: .hardy, sowOffset: 60)
        let plants = [
            plant("Kale", variety: kale, status: .planted),
            plant("Kale", variety: kale, status: .maturing, quantity: 3),
        ]
        let set = ReminderEngine.reminders(
            plants: plants, seeds: [], context: context(forecast: [day(1, minC: -6, maxC: 4)])
        )
        let protection = set.reminders.filter { $0.kind == .frostProtection }
        XCTAssertEqual(protection.count, 1)
        XCTAssertTrue(protection.first?.title.contains("Kale") == true)
    }

    func testSameCropInDifferentBedsGetsSeparateReminders() {
        let kale = variety("Kale", tolerance: .hardy, sowOffset: 60)
        let plants = [
            plant("Kale", variety: kale, status: .planted, zone: "North bed"),
            plant("Kale", variety: kale, status: .planted, zone: "South bed"),
        ]
        let set = ReminderEngine.reminders(
            plants: plants, seeds: [], context: context(forecast: [day(1, minC: -6, maxC: 4)])
        )
        XCTAssertEqual(set.reminders.count(where: { $0.kind == .frostProtection }), 2)
    }

    func testUnmatchedPlantProducesANoteInsteadOfSilence() {
        let orphan = plant("Mystery Seed", variety: nil, status: .planted)
        let set = ReminderEngine.reminders(plants: [orphan], seeds: [], context: context())
        XCTAssertTrue(set.reminders.isEmpty)
        XCTAssertTrue(set.notes.contains { $0.contains("No plant-database match") })
    }

    // MARK: - Stage mapping

    func testPlantStatusMapsToStage() {
        XCTAssertEqual(ReminderEngine.stage(for: .seedling), .indoors)
        XCTAssertEqual(ReminderEngine.stage(for: .germinating), .indoors)
        XCTAssertEqual(ReminderEngine.stage(for: .planted), .outdoors)
        XCTAssertEqual(ReminderEngine.stage(for: .harvesting), .outdoors)
        XCTAssertNil(ReminderEngine.stage(for: .harvested))
        XCTAssertNil(ReminderEngine.stage(for: .dead))
    }

    // MARK: - Seed packet dedupe

    func testSeedVarietiesDeduplicateByName() {
        let tomatoes = variety("Tomatoes")
        let recordA = SeedRecord(barcode: "1", varietyID: tomatoes.id)
        recordA.variety = tomatoes
        let recordB = SeedRecord(barcode: "2", varietyID: tomatoes.id)
        recordB.variety = tomatoes
        let unmatched = SeedRecord(barcode: "3")

        let seeds = ReminderEngine.seedVarieties(from: [recordA, recordB, unmatched])
        XCTAssertEqual(seeds.count, 1)
        XCTAssertEqual(seeds.first?.name, "Tomatoes")
    }

    // MARK: - Settings persistence

    func testReminderSettingsRoundTripAndClamp() {
        let originalPhase = ReminderSettings.climatePhase
        let originalShift = ReminderSettings.extraShiftDays
        defer {
            ReminderSettings.climatePhase = originalPhase
            ReminderSettings.extraShiftDays = originalShift
        }

        ReminderSettings.climatePhase = .laNina
        XCTAssertEqual(ReminderSettings.climatePhase, .laNina)

        ReminderSettings.extraShiftDays = 99 // clamped
        XCTAssertEqual(ReminderSettings.extraShiftDays, 30)
        ReminderSettings.extraShiftDays = -99
        XCTAssertEqual(ReminderSettings.extraShiftDays, -30)
    }

    func testDismissAndSnoozeHideReminders() {
        let id = "startSeeds|tomatoes|2027-02-14"
        ReminderSettings.unhide(id)
        XCTAssertFalse(ReminderSettings.isHidden(id))

        ReminderSettings.dismiss(id)
        XCTAssertTrue(ReminderSettings.isHidden(id))

        ReminderSettings.unhide(id)
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date())!
        ReminderSettings.snooze(id, until: tomorrow)
        XCTAssertTrue(ReminderSettings.isHidden(id))
        XCTAssertFalse(ReminderSettings.isHidden(id, now: tomorrow.addingTimeInterval(60)))

        ReminderSettings.unhide(id)
        XCTAssertFalse(ReminderSettings.isHidden(id))
    }
}
