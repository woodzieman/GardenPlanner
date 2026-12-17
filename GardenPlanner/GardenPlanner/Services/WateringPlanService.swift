import Foundation
import SwiftData
import CoreLocation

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

        var level: WeatherService.WateringAdvice.Level
        if rain3d >= t.rainSkipThresholdMM {
            level = .skip
        } else if dryAndHot {
            switch need {
            case .veryHigh, .high: level = .urgent
            case .moderate, .none: level = .normal
            case .low: level = .skip
            }
        } else if rain3d >= t.rainPartialSkipThresholdMM {
            level = .skip
        } else {
            level = (need == .low) ? .skip : ((need == .veryHigh || need == .high) ? .urgent : .normal)
        }

        // Per-zone wetness is the differentiator — nudge urgency with it.
        if wetness == .dry { level = adjust(level, by: 1) }
        if wetness == .saturated { level = adjust(level, by: -1) }
        return level
    }

    private static func adjust(_ level: WeatherService.WateringAdvice.Level, by delta: Int) -> WeatherService.WateringAdvice.Level {
        let order: [WeatherService.WateringAdvice.Level] = [.skip, .normal, .urgent]
        guard let index = order.firstIndex(of: level) else { return level }
        return order[min(max(0, index + delta), order.count - 1)]
    }

    static func message(for level: WeatherService.WateringAdvice.Level, rain3d: Double) -> String {
        switch level {
        case .skip:
            return rain3d >= WeatherService.WateringThresholds.rainPartialSkipThresholdMM
                ? "Rain expected — skip this bed."
                : "Low needs here — skip for now."
        case .normal:
            return "Little rain expected — water this bed on your usual schedule."
        case .urgent:
            return "Hot, dry stretch — water deeply today; check again tomorrow."
        }
    }

    /// Perimeter of a zone polygon, in meters (scan coordinates are metric).
    static func perimeter(_ zone: SurfaceZone) -> Double? {
        guard zone.polygonPoints.count >= 2 else { return nil }
        var sum = 0.0
        let pts = zone.polygonPoints
        for i in 0..<pts.count {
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
            .filter { $0.isPlantable }
            .sorted { ($0.name ?? "") < ($1.name ?? "") }
            .compactMap { zone -> ZoneWateringPlan? in
                let active = (zone.plantInstances ?? []).filter { $0.status != .dead && $0.status != .harvested }
                guard !active.isEmpty else { return nil }

                let needs = active.compactMap { plant -> WaterNeed? in
                    plant.variety?.waterNeed ?? db.first { $0.name == plant.varietyName }?.waterNeed
                }
                let need = needs.max { $0.urgencyRank < $1.urgencyRank }
                let level = zoneLevel(need: need, wetness: zone.wetness, rain3d: rain3d, maxTemp: maxTemp, minHumidity: minHumidity)
                let perim = perimeter(zone)

                return ZoneWateringPlan(
                    zoneName: zone.name ?? "Unnamed bed",
                    level: level,
                    message: message(for: level, rain3d: rain3d),
                    plantCount: active.reduce(0) { $0 + $1.quantity },
                    dripLineMeters: perim.map { ($0 * 1.2).rounded() },
                    rainBarrelHint: level == .urgent && zone.area >= 4
                )
            }
    }
}

// MARK: - Geocoding (shared by feature views)

extension WeatherService {
    /// Geocode a profile location (city name or US ZIP) with CLGeocoder —
    /// Apple, keyless. Falls back to a small city table like WeatherView does.
    /// Returns nil when nothing matches so callers can say so explicitly.
    static func geocode(_ location: String) async -> (Double, Double)? {
        let placemarks = try? await CLGeocoder().geocodeAddressString(location)
        if let first = placemarks?.first?.location {
            return (first.coordinate.latitude, first.coordinate.longitude)
        }

        let cityMap: [String: (Double, Double)] = [
            "kansas": (39.0, -98.5), "wichita": (37.7, -97.3), "denver": (39.7, -104.9),
            "chicago": (41.9, -87.6), "new york": (40.7, -74.0), "los angeles": (34.1, -118.2),
            "seattle": (47.6, -122.3), "portland": (45.5, -122.7), "phoenix": (33.5, -112.1),
            "austin": (30.3, -97.7), "dallas": (32.8, -96.8), "houston": (29.8, -95.4),
            "atlanta": (33.7, -84.4), "miami": (25.8, -80.2), "boston": (42.4, -71.1),
            "minneapolis": (45.0, -93.3), "milwaukee": (43.0, -87.9), "omaha": (41.3, -95.9),
            "lincoln": (40.8, -96.7)
        ]
        let lower = location.lowercased()
        for (key, coords) in cityMap where lower.contains(key) {
            return coords
        }
        return nil
    }
}
