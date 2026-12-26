import Foundation

/// Today dashboard — the one-glance answer to “what needs me in the garden
/// right now?”. Pure logic over plain inputs (tasks, plants, the cached
/// forecast), so every bucket is unit-testable without SwiftData or a
/// network: the view feeds it `@Query` rows and `ForecastStore.shared.days`
/// (already polled on launch/foreground), and never fetches here.
enum TodayService {
    // MARK: - Types

    struct FrostAlert: Identifiable, Equatable {
        /// Stable per forecast day, so a re-poll doesn't duplicate alerts.
        let id: String
        let date: Date
        let minTemperatureCelsius: Double
        let severity: WeatherService.FrostSeverity

        var isWarning: Bool { severity == .warning }

        var summary: String {
            let temp = String(format: "%.0f°", minTemperatureCelsius)
            let when = Calendar.current.isDateInToday(date) ? "Tonight" : date
                .formatted(.dateTime.weekday(.abbreviated))
            return isWarning
                ? "Frost tonight — lows \(temp). Cover tender plants."
                : "Cold snap \(when) — lows \(temp). Check tender plants."
        }
    }

    struct HarvestItem: Identifiable, Equatable {
        let id: UUID
        let name: String
        let quantity: Int
        let zoneName: String?
        let harvestDate: Date
        /// Whole days from `now` (start-of-day) to the harvest date; ≤ 0 = ready.
        let daysOut: Int

        var isReadyNow: Bool { daysOut <= 0 }

        var readiness: String {
            if daysOut <= 0 { return "Ready now" }
            if daysOut == 1 { return "Tomorrow" }
            return "In \(daysOut) days"
        }
    }

    // MARK: - Tasks

    /// Past due and not done — the same definition `TaskItem.isOverdue` uses,
    /// with `now` injected so tests don't depend on the wall clock.
    static func overdueTasks(_ tasks: [TaskItem], now: Date = Date(), calendar: Calendar = .current) -> [TaskItem] {
        let today = calendar.startOfDay(for: now)
        return tasks
            .filter { !$0.completed && $0.dueDate < today }
            .sorted { $0.dueDate < $1.dueDate }
    }

    static func dueTodayTasks(_ tasks: [TaskItem], now: Date = Date(), calendar: Calendar = .current) -> [TaskItem] {
        tasks
            .filter { !$0.completed && calendar.isDate($0.dueDate, inSameDayAs: now) }
            .sorted { $0.dueDate < $1.dueDate }
    }

    /// Incomplete tasks due within `days` days (including today), for the
    /// “coming up” section. Overdue tasks are excluded — they have their own.
    static func upcomingTasks(
        _ tasks: [TaskItem],
        now: Date = Date(),
        withinDays days: Int = 7,
        calendar: Calendar = .current
    ) -> [TaskItem] {
        let today = calendar.startOfDay(for: now)
        guard let horizon = calendar.date(byAdding: .day, value: days, to: today) else { return [] }
        // Compare start-of-day so a task due at 09:00 on the horizon day
        // counts as “within 7 days” (a raw `dueDate <= horizon` dropped it,
        // since `horizon` is midnight).
        return tasks
            .filter {
                !$0.completed
                    && calendar.startOfDay(for: $0.dueDate) >= today
                    && calendar.startOfDay(for: $0.dueDate) <= horizon
            }
            .sorted { $0.dueDate < $1.dueDate }
    }

    // MARK: - Frost

    /// Frost risk over the next 3 days, from the cached outlook. Same
    /// thresholds as `WeatherService.frostAlerts(from:)` (< 4 °C = risk,
    /// < 0 °C = warning), but keyed on real forecast dates instead of array
    /// indices, so a stale cache can't shift an alert onto the wrong day.
    static func frostAlerts(
        from days: [WeatherService.DailyForecast],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [FrostAlert] {
        let today = calendar.startOfDay(for: now)
        guard let horizon = calendar.date(byAdding: .day, value: 2, to: today) else { return [] }
        return days
            .filter { $0.minC < WeatherService.WateringThresholds.frostRiskTemperatureCelsius }
            .filter { let d = calendar.startOfDay(for: $0.date); return d >= today && d <= horizon }
            .sorted { $0.date < $1.date }
            .map { day in
                FrostAlert(
                    id: WeatherService.DailyForecast.dayKey(day.date, calendar: calendar),
                    date: calendar.startOfDay(for: day.date),
                    minTemperatureCelsius: day.minC,
                    severity: day.minC < 0 ? .warning : .watch
                )
            }
    }

    // MARK: - Harvest readiness

    /// Active plants with a computable harvest date, soonest first. Plants
    /// without a planting date have no date to bucket on and are skipped —
    /// same rule as `HarvestForecastView`.
    static func harvestItems(
        from plants: [PlantInstance],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [HarvestItem] {
        plants
            .filter { $0.status != .dead && $0.status != .harvested }
            .compactMap { plant in
                guard let harvestDate = plant.harvestDate else { return nil }
                return HarvestItem(
                    id: plant.id,
                    name: plant.variety?.name ?? plant.varietyName,
                    quantity: plant.quantity,
                    zoneName: plant.zone?.name,
                    harvestDate: harvestDate,
                    daysOut: ReminderEngine.dayGap(from: now, to: harvestDate, calendar: calendar)
                )
            }
            .sorted { $0.daysOut < $1.daysOut }
    }

    static func readyNow(_ items: [HarvestItem]) -> [HarvestItem] {
        items.filter(\.isReadyNow)
    }

    static func thisWeek(_ items: [HarvestItem]) -> [HarvestItem] {
        items.filter { $0.daysOut > 0 && $0.daysOut <= 7 }
    }
}
