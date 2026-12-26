import CoreLocation
import Foundation
import SwiftData

/// Watering Plan (idea #4 from the 2026-12-16 brainstorm).
///
/// WeatherView already gives per-*plant* watering advice; this upgrades the
/// idea to per-*bed* plans — the app's differentiator. Each plantable zone
/// gets a skip/normal/urgent verdict derived from its wetness setting, its
/// plants' water needs, and the 3-day rain forecast, plus a rough drip-line
/// length estimate from the bed's polygon geometry.
///
/// The level logic is a pure function so it is unit-testable; `plan(for:forecast:)`
/// adapts a Garden.
struct ZoneWateringPlan: Identifiable {
    let id = UUID()
    let zoneName: String
    let level: WeatherService.WateringAdvice.Level
    let message: String
    let plantCount: Int
    /// Rough drip-line length for the bed, in meters (nil if no polygon).
    let dripLineMeters: Double?
    let rainBarrelHint: Bool
}

enum WateringPlanService {
    /// Drip-line length is estimated from the bed perimeter plus a waste
    /// allowance for fittings, corners and returns to the faucet (audit §9.7 —
    /// named so the factor is tunable in one place).
    static let dripLineWasteFactor = 1.2

    // MARK: - Pure level logic (mirrors WeatherService's per-plant rules)

    static func zoneLevel(
        need: WaterNeed?,
        wetness: WetnessLevel?,
        rain3d: Double,
        maxTemp: Double,
        minHumidity: Double
    ) -> WeatherService.WateringAdvice.Level {
        let t = WeatherService.WateringThresholds.self
        let dryAndHot = maxTemp >= t.hotTemperatureCelsius || minHumidity <= t.lowHumidityPercent

        var level: WeatherService.WateringAdvice.Level = if rain3d >= t.rainSkipThresholdMM {
            .skip
        } else if dryAndHot {
            switch need {
            case .veryHigh, .high: .urgent
            case .moderate, .none: .normal
            case .low: .skip
            }
        } else if rain3d >= t.rainPartialSkipThresholdMM {
            .skip
        } else {
            (need == .low) ? .skip : ((need == .veryHigh || need == .high) ? .urgent : .normal)
        }

        // Per-zone wetness is the differentiator — nudge urgency with it.
        if wetness == .dry { level = adjust(level, by: 1) }
        if wetness == .saturated { level = adjust(level, by: -1) }
        return level
    }

    private static func adjust(_ level: WeatherService.WateringAdvice.Level, by delta: Int) -> WeatherService
        .WateringAdvice.Level
    {
        let order: [WeatherService.WateringAdvice.Level] = [.skip, .normal, .urgent]
        guard let index = order.firstIndex(of: level) else { return level }
        return order[min(max(0, index + delta), order.count - 1)]
    }

    static func message(for level: WeatherService.WateringAdvice.Level, rain3d: Double) -> String {
        switch level {
        case .skip:
            rain3d >= WeatherService.WateringThresholds.rainPartialSkipThresholdMM
                ? "Rain expected — skip this bed."
                : "Low needs here — skip for now."
        case .normal:
            "Little rain expected — water this bed on your usual schedule."
        case .urgent:
            "Hot, dry stretch — water deeply today; check again tomorrow."
        }
    }

    /// Perimeter of a zone polygon, in meters (scan coordinates are metric).
    /// Malformed vertices (fewer than 2 coordinates, or non-finite) are
    /// skipped — the previous version subscripted them and crashed.
    static func perimeter(_ zone: SurfaceZone) -> Double? {
        let pts = zone.polygonPoints.filter { $0.count >= 2 && $0[0].isFinite && $0[1].isFinite }
        guard pts.count >= 2 else { return nil }
        var sum = 0.0
        for i in 0 ..< pts.count {
            let a = pts[i]
            let b = pts[(i + 1) % pts.count]
            let dx = a[0] - b[0]
            let dy = a[1] - b[1]
            sum += (dx * dx + dy * dy).squareRoot()
        }
        return sum
    }

    // MARK: - Garden adapter

    @MainActor
    static func plan(for garden: Garden, forecast: [WeatherService.Forecast]) -> [ZoneWateringPlan] {
        guard forecast.count >= 2 else { return [] }

        let window = forecast.prefix(3)
        let rain3d = window.reduce(0) { $0 + $1.precipitation }
        let maxTemp = window.map(\.temperatureMax).max() ?? 0
        let minHumidity = window.map(\.humidity).min() ?? 50
        let db = PlantDatabaseService.shared.loadVarietiesSync()

        return (garden.surfaceZones ?? [])
            .filter(\.isPlantable)
            .sorted { ($0.name ?? "") < ($1.name ?? "") }
            .compactMap { zone -> ZoneWateringPlan? in
                let active = (zone.plantInstances ?? []).filter { $0.status != .dead && $0.status != .harvested }
                guard !active.isEmpty else { return nil }

                let needs = active.compactMap { plant -> WaterNeed? in
                    plant.variety?.waterNeed ?? db.first { $0.name == plant.varietyName }?.waterNeed
                }
                let need = needs.max { $0.urgencyRank < $1.urgencyRank }
                let level = zoneLevel(
                    need: need,
                    wetness: zone.wetness,
                    rain3d: rain3d,
                    maxTemp: maxTemp,
                    minHumidity: minHumidity
                )
                let perim = perimeter(zone)

                return ZoneWateringPlan(
                    zoneName: zone.name ?? "Unnamed bed",
                    level: level,
                    message: message(for: level, rain3d: rain3d),
                    plantCount: active.reduce(0) { $0 + $1.quantity },
                    dripLineMeters: perim.map { ($0 * dripLineWasteFactor).rounded() },
                    rainBarrelHint: level == .urgent && zone.area >= 4
                )
            }
    }

    // MARK: - Per-bed watering reminders

    /// One manual task per *urgent* bed, due today. Normal beds stay as
    /// plan-only advice (they'd flood the task list every refresh), and
    /// skipped beds need nothing. The caller persists the result — this is
    /// deliberately a pure mapping over `plan(for:forecast:)`, so the
    /// dedupe rule below is testable without a model context.
    @MainActor
    static func wateringTasks(
        for garden: Garden,
        forecast: [WeatherService.Forecast],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [TaskItem] {
        plan(for: garden, forecast: forecast)
            .filter { $0.level == .urgent }
            .map { plan in
                TaskItem(
                    title: "Water \(plan.zoneName)",
                    dueDate: calendar.startOfDay(for: now),
                    isManual: true
                )
            }
    }

    /// Drop candidates that already exist as an incomplete task with the
    /// same title due on the same day — refreshing the plan twice in one
    /// morning must not create two “Water Raised Bed A” tasks. Completed
    /// copies don't block a fresh one (the bed may need water again).
    static func newWateringTasks(
        existing: [TaskItem],
        candidates: [TaskItem],
        calendar: Calendar = .current
    ) -> [TaskItem] {
        candidates.filter { candidate in
            !existing.contains { existingTask in
                !existingTask.completed
                    && existingTask.title == candidate.title
                    && calendar.isDate(existingTask.dueDate, inSameDayAs: candidate.dueDate)
            }
        }
    }
}
