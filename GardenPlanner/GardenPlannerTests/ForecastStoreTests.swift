@testable import GardenPlanner
import XCTest

/// Coverage for the reminders data layer added after the 2026-12-16 audit
/// (TODO §6): the Caches-backed forecast store (audit §6.3), the
/// UserDefaults-backed `ReminderSettings` knobs (clamping + dismiss / snooze /
/// unhide), and `ReminderScheduler.scheduledTriggers` — the pure planning
/// step behind notification scheduling.
final class ForecastStoreTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ForecastStoreTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        ReminderSettings.reset()
    }

    override func tearDownWithError() throws {
        ReminderSettings.reset()
        try? FileManager.default.removeItem(at: tempDir)
    }

    // MARK: - Helpers

    private func cacheFile(named name: String = "forecast.json") -> URL {
        tempDir.appendingPathComponent(name)
    }

    private func sampleBlob(fetchedAt: Date = Date()) -> ForecastStore.CacheBlob {
        let calendar = Calendar.current
        let days = (0 ..< 3).map { offset in
            WeatherService.DailyForecast(
                date: calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: Date()))!,
                minC: Double(offset), maxC: Double(offset) + 5,
                precipitationMM: 1, windKph: 10, gustKph: 20
            )
        }
        return ForecastStore.CacheBlob(location: "Kansas City", days: days, fetchedAt: fetchedAt)
    }

    private func writeCacheFile(_ blob: ForecastStore.CacheBlob, to url: URL) throws {
        let data = try JSONEncoder().encode(blob)
        try data.write(to: url, options: .atomic)
    }

    // MARK: - Cache file round trip (audit §6.3)

    @MainActor
    func testInitRestoresFromCacheFile() throws {
        let url = cacheFile()
        let blob = sampleBlob()
        try writeCacheFile(blob, to: url)

        let store = ForecastStore(cacheFileURL: url)

        XCTAssertEqual(store.days, blob.days)
        XCTAssertEqual(store.cachedLocation, "Kansas City")
        XCTAssertEqual(store.lastUpdated, blob.fetchedAt)
        XCTAssertNil(store.lastError)
        XCTAssertFalse(store.isStale)
    }

    @MainActor
    func testMissingCacheFileStartsEmptyAndStale() {
        let store = ForecastStore(cacheFileURL: cacheFile(named: "does-not-exist.json"))

        XCTAssertTrue(store.days.isEmpty)
        XCTAssertNil(store.lastUpdated)
        XCTAssertNil(store.cachedLocation)
        XCTAssertTrue(store.isStale)
    }

    @MainActor
    func testCorruptCacheFileIsIgnored() throws {
        let url = cacheFile()
        try Data("not json".utf8).write(to: url)

        let store = ForecastStore(cacheFileURL: url)

        XCTAssertTrue(store.days.isEmpty)
        XCTAssertNil(store.lastError) // a bad cache is silently re-polled, not an error state
    }

    // MARK: - Legacy UserDefaults migration

    @MainActor
    func testMigratesLegacyUserDefaultsCacheAndRemovesIt() throws {
        let blob = sampleBlob()
        let legacyData = try JSONEncoder().encode(blob)
        UserDefaults.standard.set(legacyData, forKey: "forecast.dailyCache.v1")
        defer { UserDefaults.standard.removeObject(forKey: "forecast.dailyCache.v1") }

        let store = ForecastStore(cacheFileURL: cacheFile())

        XCTAssertEqual(store.days, blob.days)
        XCTAssertEqual(store.cachedLocation, "Kansas City")
        // The prefs copy is removed on migration so garden data stops living
        // in the backed-up plist.
        XCTAssertNil(UserDefaults.standard.data(forKey: "forecast.dailyCache.v1"))
    }

    // MARK: - Staleness

    @MainActor
    func testOlderThanMaxCacheAgeIsStale() throws {
        let old = Date().addingTimeInterval(-ForecastStore.maxCacheAge - 60)
        try writeCacheFile(sampleBlob(fetchedAt: old), to: cacheFile())

        let store = ForecastStore(cacheFileURL: cacheFile())

        XCTAssertTrue(store.isStale)
    }

    // MARK: - refreshIfNeeded guards (no network in tests)

    @MainActor
    func testRefreshIfNeededSkipsMissingOrAutoLocation() async {
        let store = ForecastStore(cacheFileURL: cacheFile())

        await store.refreshIfNeeded(location: nil)
        await store.refreshIfNeeded(location: "   ")
        await store.refreshIfNeeded(location: "auto")
        await store.refreshIfNeeded(location: "AUTO")

        // All early-return: nothing to fetch, and no error surfaced.
        XCTAssertNil(store.lastError)
        XCTAssertTrue(store.days.isEmpty)
        XCTAssertFalse(store.isRefreshing)
    }

    // MARK: - ReminderSettings knobs (exposed in RemindersView)

    func testReminderSettingsClampValues() {
        ReminderSettings.reminderHour = 3
        XCTAssertEqual(ReminderSettings.reminderHour, 6)
        ReminderSettings.reminderHour = 25
        XCTAssertEqual(ReminderSettings.reminderHour, 21)

        ReminderSettings.leadDays = -5
        XCTAssertEqual(ReminderSettings.leadDays, 0)
        ReminderSettings.leadDays = 30
        XCTAssertEqual(ReminderSettings.leadDays, 14)

        ReminderSettings.horizonDays = 0
        XCTAssertEqual(ReminderSettings.horizonDays, 1)
        ReminderSettings.horizonDays = 99
        XCTAssertEqual(ReminderSettings.horizonDays, 16)

        ReminderSettings.extraShiftDays = -100
        XCTAssertEqual(ReminderSettings.extraShiftDays, -30)
        ReminderSettings.extraShiftDays = 100
        XCTAssertEqual(ReminderSettings.extraShiftDays, 30)
    }

    func testReminderSettingsDefaults() {
        XCTAssertEqual(ReminderSettings.reminderHour, 8)
        XCTAssertEqual(ReminderSettings.leadDays, 4)
        XCTAssertEqual(ReminderSettings.horizonDays, 10)
        XCTAssertEqual(ReminderSettings.extraShiftDays, 0)
        XCTAssertTrue(ReminderSettings.notificationsEnabled)
        XCTAssertEqual(ReminderSettings.climatePhase, .normal)
    }

    // MARK: - Dismiss / snooze / unhide

    func testDismissHidesAndUnhideRestores() {
        let id = "test-reminder-dismiss"
        XCTAssertFalse(ReminderSettings.isHidden(id))

        ReminderSettings.dismiss(id)
        XCTAssertTrue(ReminderSettings.isHidden(id))

        ReminderSettings.unhide(id)
        XCTAssertFalse(ReminderSettings.isHidden(id))
    }

    func testSnoozeHidesOnlyUntilDeadline() {
        let id = "test-reminder-snooze"
        let now = Date()

        ReminderSettings.snooze(id, until: now.addingTimeInterval(3600))
        XCTAssertTrue(ReminderSettings.isHidden(id))
        XCTAssertFalse(ReminderSettings.isHidden(id, now: now.addingTimeInterval(7200)))

        ReminderSettings.unhide(id)
        ReminderSettings.snooze(id, until: now.addingTimeInterval(-1))
        XCTAssertFalse(ReminderSettings.isHidden(id))
    }

    func testDismissBeatsSnooze() {
        let id = "test-reminder-both"
        let now = Date()

        ReminderSettings.snooze(id, until: now.addingTimeInterval(3600))
        ReminderSettings.dismiss(id)

        // Dismissing is stronger than snoozing: the reminder stays hidden
        // (dismissals are permanent until un-hidden), and the snooze entry is
        // dropped — so un-hiding shows it immediately instead of waiting for
        // the old snooze deadline.
        XCTAssertTrue(ReminderSettings.isHidden(id))
        XCTAssertTrue(ReminderSettings.isHidden(id, now: now.addingTimeInterval(7200)))

        ReminderSettings.unhide(id)
        XCTAssertFalse(ReminderSettings.isHidden(id, now: now))
    }

    func testResetClearsEverything() {
        ReminderSettings.dismiss("a")
        ReminderSettings.snooze("b", until: Date().addingTimeInterval(3600))
        ReminderSettings.reminderHour = 12

        ReminderSettings.reset()

        XCTAssertEqual(ReminderSettings.reminderHour, 8) // back to default
        XCTAssertFalse(ReminderSettings.isHidden("a"))
        XCTAssertFalse(ReminderSettings.isHidden("b"))
    }

    // MARK: - ReminderScheduler scheduling plan (pure logic)

    private func makeReminder(id: String, date: Date, notifiesOn: Date? = nil) -> GardenReminder {
        GardenReminder(
            id: id, kind: .frostProtection, title: "Protect \(id)", detail: "d",
            date: date, crop: "tomato", notifiesOn: notifiesOn ?? date
        )
    }

    @MainActor
    func testScheduledTriggersFiresAtReminderHourAndSkipsPast() {
        let calendar = Calendar.current
        let now = Date()
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!

        let plan = ReminderScheduler.scheduledTriggers(
            reminders: [
                makeReminder(id: "future", date: tomorrow),
                makeReminder(id: "past", date: yesterday),
            ],
            now: now, calendar: calendar
        )

        XCTAssertEqual(plan.map(\.id), ["future"])
        let components = calendar.dateComponents([.hour, .minute, .second], from: plan[0].fireDate)
        XCTAssertEqual(components.hour, ReminderSettings.reminderHour)
        XCTAssertEqual(components.minute, 0)
        XCTAssertEqual(components.second, 0)
    }

    @MainActor
    func testScheduledTriggersSkipsHiddenReminders() {
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1,
                                     to: calendar.startOfDay(for: Date()))!
        ReminderSettings.dismiss("snoozed-away")

        let plan = ReminderScheduler.scheduledTriggers(
            reminders: [makeReminder(id: "snoozed-away", date: tomorrow)],
            now: Date(), calendar: calendar
        )

        XCTAssertTrue(plan.isEmpty)
    }

    @MainActor
    func testScheduledTriggersRespectsHorizonAndCap() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        let beyondHorizon = calendar.date(byAdding: .day, value: ReminderSettings.horizonDays + 5, to: today)!

        // Beyond the scheduling horizon → dropped.
        let farPlan = ReminderScheduler.scheduledTriggers(
            reminders: [makeReminder(id: "far", date: beyondHorizon)],
            now: Date(), calendar: calendar
        )
        XCTAssertTrue(farPlan.isEmpty)

        // A big garden is capped so the notification centre can't flood.
        let many = (0 ..< (ReminderScheduler.maxScheduled + 10)).map {
            makeReminder(id: "r\($0)", date: tomorrow)
        }
        let capped = ReminderScheduler.scheduledTriggers(reminders: many, now: Date(), calendar: calendar)
        XCTAssertEqual(capped.count, ReminderScheduler.maxScheduled)
    }

    @MainActor
    func testScheduledTriggersSkipsInAppOnlyItems() {
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1,
                                     to: calendar.startOfDay(for: Date()))!

        // notifiesOn == nil means "planning item, don't nag" — never scheduled.
        // (Constructed directly: the helper's `notifiesOn ?? date` can't express
        // an explicit nil.)
        let quiet = GardenReminder(
            id: "quiet", kind: .frostProtection, title: "Quiet", detail: "d",
            date: tomorrow, crop: "tomato", notifiesOn: nil
        )
        let plan = ReminderScheduler.scheduledTriggers(
            reminders: [quiet], now: Date(), calendar: calendar
        )

        XCTAssertTrue(plan.isEmpty)
    }
}
