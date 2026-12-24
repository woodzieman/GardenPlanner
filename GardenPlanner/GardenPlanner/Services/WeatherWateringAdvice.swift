import Foundation
import CoreLocation

// MARK: - Watering advice

extension WeatherService {
    /// Advice on whether to water, derived from the forecast we already fetch
    /// (precipitation + heat + humidity from keyless Open-Meteo) combined
    /// with each plant's water need and its zone's wetness. No extra service
    /// or API — WeatherKit was evaluated and deferred (see HANDOFF).
    struct WateringAdvice: Identifiable {
        enum Level {
            case skip
            case normal
            case urgent
        }
        
        let id = UUID()
        let target: String
        let level: Level
        let message: String
    }
    
    /// One advice row per planted variety (harvested/dead plants are skipped).
    static func wateringAdvice(
        forecast: [Forecast],
        plants: [PlantInstance]
    ) -> [WateringAdvice] {
        guard forecast.count >= 2 else { return [] }
        
        let active = plants.filter { $0.status != .harvested && $0.status != .dead }
        guard !active.isEmpty else { return [] }
        
        let window = forecast.prefix(3)
        let rain3d = window.reduce(0) { $0 + $1.precipitation }
        // Heat stress keys off the daily MAX, not the min.
        let maxTemp = window.map(\.temperatureMax).max() ?? 0
        let minHumidity = window.map(\.humidity).min() ?? 50
        
        let byVariety = Dictionary(grouping: active) { $0.variety?.name ?? $0.varietyName }

        // Sorted pairs, not `keys.sorted()` + `byVariety[name]!`: the lookup is
        // safe by construction today, but a force unwrap on a dictionary read
        // is a crash waiting for the next refactor (audit E3 residue).
        return byVariety.sorted { $0.key < $1.key }.map { name, plants in
            advice(
                for: name,
                plants: plants,
                rain3d: rain3d,
                maxTemp: maxTemp,
                minHumidity: minHumidity
            )
        }
    }
    
    /// Named thresholds for watering/frost logic — single source of truth.
    struct WateringThresholds {
        static let hotTemperatureCelsius: Double = 26.0
        static let lowHumidityPercent: Double = 35.0
        static let rainSkipThresholdMM: Double = 20.0
        static let rainPartialSkipThresholdMM: Double = 8.0
        static let frostRiskTemperatureCelsius: Double = 4.0
    }
    
    private static func advice(
        for name: String,
        plants: [PlantInstance],
        rain3d: Double,
        maxTemp: Double,
        minHumidity: Double
    ) -> WateringAdvice {
        let count = plants.map(\.quantity).reduce(0, +)
        let label = count > 1 ? "\(name) (×\(count))" : name
        let need = plants.compactMap { $0.variety?.waterNeed }
            .max { $0.urgencyRank < $1.urgencyRank } ?? .moderate
        let dryAndHot = maxTemp >= WateringThresholds.hotTemperatureCelsius || minHumidity <= WateringThresholds.lowHumidityPercent
        
        // 1. Coming rain does the work.
        // 2. Hot/dry spells: thirsty plants go first.
        // 3. Otherwise the plant's base water need decides.
        var level: WateringAdvice.Level
        if rain3d >= WateringThresholds.rainSkipThresholdMM {
            level = .skip
        } else if dryAndHot {
            switch need {
            case .veryHigh, .high: level = .urgent
            case .moderate: level = .normal
            case .low: level = .skip
            }
        } else if rain3d >= WateringThresholds.rainPartialSkipThresholdMM {
            level = .skip
        } else {
            level = need == .low ? .skip : (need == .veryHigh || need == .high ? .urgent : .normal)
        }
        
        // Per-zone wetness is the app's differentiator — nudge urgency with it.
        let wetnesses = plants.compactMap { $0.zone?.wetness }
        if wetnesses.contains(.dry) { level = adjust(level, by: 1) }
        if wetnesses.contains(.saturated) { level = adjust(level, by: -1) }
        
        let message: String
        switch level {
        case .skip:
            message = rain3d >= WateringThresholds.rainPartialSkipThresholdMM ? "Rain expected — no need to water." : "Low water needs — skip for now."
        case .normal:
            message = dryAndHot ? "Warm stretch coming — water on your usual schedule." : "Little rain expected — water on your usual schedule."
        case .urgent:
            message = "Hot, dry conditions — water today and check daily."
        }
        
        return WateringAdvice(target: label, level: level, message: message)
    }
    
    private static func adjust(_ level: WateringAdvice.Level, by delta: Int) -> WateringAdvice.Level {
        let order: [WateringAdvice.Level] = [.skip, .normal, .urgent]
        guard let index = order.firstIndex(of: level) else { return level }
        return order[min(max(0, index + delta), order.count - 1)]
    }
}

