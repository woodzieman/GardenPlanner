@testable import GardenPlanner
import SwiftData
import XCTest

/// Today dashboard core: task buckets, frost from the cached outlook, and
/// harvest readiness — all with an injected `now` so the tests are
/// deterministic regardless of when they run.
final class TodayServiceTests: XCTestCase {
    private let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/Chicago") ?? .current
        return cal
    }()

    /// Fixed “now”: Wednesday 2026-06-10, 09:00 Chicago time.
    private var now: Date {
        var components = DateComponents()
        components.year = 2026; components.month = 6; components.day = 10
        components.hour = 9; components.minute = 0
        return calendar.date(from: components)!
    }

    private func day(_ offset: Int, hour: Int = 9) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now))!
            .addingTimeInterval(TimeInterval(hour * 3600))
    }

    // MARK: - Task buckets

    func testOverdueExcludesCompletedAndDueToday() {
        let overdue = TaskItem(title: "Overdue", dueDate: day(-1))
        let dueToday = TaskItem(title: "Today", dueDate: day(0))
        let done = TaskItem(title: "Done", dueDate: day(-3), completed: true)
        let future = TaskItem(title: "Future", dueDate: day(2))
        let result = TodayService.overdueTasks([done, future, dueToday, overdue], now: now, calendar: calendar)
        XCTAssertEqual(result.map(\.title), ["Overdue"])
    }

    func testDueTodayOnly() {
        let morning = TaskItem(title: "Morning", dueDate: day(0, hour: 8))
        let evening = TaskItem(title: "Evening", dueDate: day(0, hour: 19))
        let tomorrow = TaskItem(title: "Tomorrow", dueDate: day(1))
        let result = TodayService.dueTodayTasks([tomorrow, evening, morning], now: now, calendar: calendar)
        XCTAssertEqual(result.map(\.title), ["Morning", "Evening"])
    }

    func testUpcomingIncludesTodayWithinWindowExcludesOverdue() {
        let overdue = TaskItem(title: "Old", dueDate: day(-1))
        let edge = TaskItem(title: "Edge", dueDate: day(7))
        let beyond = TaskItem(title: "Beyond", dueDate: day(8))
        let result = TodayService.upcomingTasks([overdue, beyond, edge], now: now, withinDays: 7, calendar: calendar)
        XCTAssertEqual(result.map(\.title), ["Edge"])
    }

    // MARK: - Frost

    private func forecastDay(_ offset: Int, minC: Double) -> WeatherService.DailyForecast {
        WeatherService.DailyForecast(
            date: day(offset), minC: minC, maxC: minC + 8,
            precipitationMM: 0, windKph: 10, gustKph: 15
        )
    }

    func testFrostAlertsNextThreeDaysOnly() {
        let days = [
            forecastDay(0, minC: -2),
            forecastDay(1, minC: 3),
            forecastDay(2, minC: 10),
            forecastDay(3, minC: -5),
        ]
        let alerts = TodayService.frostAlerts(from: days, now: now, calendar: calendar)
        XCTAssertEqual(alerts.count, 2)
        XCTAssertEqual(alerts[0].severity, .warning)
        XCTAssertEqual(alerts[1].severity, .watch)
    }

    func testFrostAlertsMildWeekIsEmpty() {
        let days = (0 ..< 7).map { forecastDay($0, minC: 8) }
        XCTAssertTrue(TodayService.frostAlerts(from: days, now: now, calendar: calendar).isEmpty)
    }

    func testFrostAlertsThresholdIsStrict() {
        // 4 °C exactly is not a risk (matches WateringThresholds); 3.9 °C is.
        XCTAssertTrue(TodayService.frostAlerts(from: [forecastDay(0, minC: 4.0)], now: now, calendar: calendar).isEmpty)
        XCTAssertEqual(
            TodayService.frostAlerts(from: [forecastDay(0, minC: 3.9)], now: now, calendar: calendar).count,
            1
        )
    }

    // MARK: - Harvest readiness

    private func variety(name: String = "Test Crop", daysToMature: Int) -> Variety {
        Variety(name: name, family: "Testaceae", category: .vegetable,
                spacing: 30, depth: 2, daysToMature: daysToMature,
                sunReq: .fullSun, moistureReq: .moderate, frostTolerance: .tender,
                waterNeed: .moderate, sowOffset: 45, transplantOffset: 0,
                harvestWindow: 30, sfgPerSquare: 4)
    }

    func testHarvestItemsReadyAndThisWeek() {
        let ready = PlantInstance(varietyName: "Ready Crop", plantedDate: day(-60))
        ready.variety = variety(name: "Ready Crop", daysToMature: 60)
        let soon = PlantInstance(varietyName: "Soon Crop", plantedDate: day(-55))
        soon.variety = variety(name: "Soon Crop", daysToMature: 60)
        let later = PlantInstance(varietyName: "Later Crop", plantedDate: day(-10))
        later.variety = variety(daysToMature: 60)
        let items = TodayService.harvestItems(from: [later, soon, ready], now: now, calendar: calendar)
        XCTAssertEqual(TodayService.readyNow(items).map(\.name), ["Ready Crop"])
        XCTAssertEqual(TodayService.thisWeek(items).map(\.name), ["Soon Crop"])
        XCTAssertEqual(items.first?.daysOut, 0)
    }

    func testHarvestItemsSkipDeadHarvestedAndUndated() {
        let dead = PlantInstance(varietyName: "Dead", plantedDate: day(-60), status: .dead)
        dead.variety = variety(daysToMature: 60)
        let undated = PlantInstance(varietyName: "Undated")
        undated.variety = variety(daysToMature: 60)
        XCTAssertTrue(TodayService.harvestItems(from: [dead, undated], now: now, calendar: calendar).isEmpty)
    }

    // MARK: - Health recommendations

    @MainActor
    func testRecommendationsEmptyForCleanInputs() {
        XCTAssertTrue(GardenHealthService.recommendations(from: .init()).isEmpty)
    }

    @MainActor
    func testRecommendationsCoverEveryProblemClass() {
        var inputs = GardenHealthService.Inputs()
        inputs.mismatches = [(name: "Kale", problem: "wants full sun")]
        inputs.companionConflicts = [(a: "Tomatoes", b: "Onions")]
        inputs.crowdedZones = [(zone: "Bed A", detail: "~30% over")]
        inputs.rotationRepeats = [(plant: "Corn", zone: "Bed B")]
        inputs.overdueHarvests = [(name: "Peas", daysOver: 4)]
        let recs = GardenHealthService.recommendations(from: inputs)
        XCTAssertEqual(recs.count, 5)
        XCTAssertTrue(recs.contains { $0.title.contains("Harvest") && $0.isUrgent })
        XCTAssertTrue(recs.allSatisfy { !$0.title.isEmpty && !$0.detail.isEmpty })
    }

    // MARK: - Watering task dedupe

    func testNewWateringTasksDropsExistingIncompleteSameDay() {
        let existing = TaskItem(title: "Water Bed A", dueDate: day(0), isManual: true)
        let candidate = TaskItem(title: "Water Bed A", dueDate: day(0), isManual: true)
        let other = TaskItem(title: "Water Bed B", dueDate: day(0), isManual: true)
        XCTAssertEqual(
            WateringPlanService.newWateringTasks(
                existing: [existing],
                candidates: [candidate, other],
                calendar: calendar
            ).map(\.title),
            ["Water Bed B"]
        )
    }

    func testNewWateringTasksCompletedExistingDoesNotBlock() {
        let done = TaskItem(title: "Water Bed A", dueDate: day(0), completed: true, isManual: true)
        let candidate = TaskItem(title: "Water Bed A", dueDate: day(0), isManual: true)
        XCTAssertEqual(
            WateringPlanService.newWateringTasks(existing: [done], candidates: [candidate], calendar: calendar).count, 1
        )
    }
}
