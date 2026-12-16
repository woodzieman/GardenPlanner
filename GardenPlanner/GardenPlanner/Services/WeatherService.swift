import Foundation

/// Free, keyless weather API wrapper (Open-Meteo).
/// No API key required, no server — pure client-side.
/// Provides forecasts + frost alerts + planting window calculations.

struct WeatherService {
    
    struct Forecast {
        let temperature: Double       // daily MIN, Celsius
        let temperatureMax: Double    // daily MAX, Celsius
        let precipitation: Double     // mm
        let windSpeed: Double         // km/h
        let humidity: Double          // % (daily minimum)
    }
    
    struct FrostAlert: Identifiable {
        let id = UUID()
        let isFrostRisk: Bool
        let minTemperature: Double
        let alertDate: Date
        let severity: FrostSeverity
    }
    
    enum FrostSeverity {
        case none
        case watch    // temp 0-4°C
        case warning  // temp < 0°C
    }
    
    /// Get a 7-day forecast for coordinates.
    ///
    /// NOTE: `sunrise`/`sunset` are deliberately NOT requested. Open-Meteo
    /// returns them as "yyyy-MM-dd'T'HH:mm" (no seconds, no timezone), which
    /// `ISO8601DateFormatter` cannot parse — the old code `continue`d past
    /// every day on the parse failure and silently returned an empty forecast
    /// (audit 2026-12-16 §3.1). Nothing in the UI displayed them.
    static func forecast(latitude: Double, longitude: Double) async throws -> [Forecast] {
        let query = "daily=temperature_2m_min,temperature_2m_max,precipitation_sum,wind_speed_10m_max,relative_humidity_2m_min&timezone=auto&forecast_days=7"
        guard let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(latitude)&longitude=\(longitude)&\(query)") else {
            throw WeatherError.invalidResponse
        }
        
        let (data, _) = try await URLSession.shared.data(from: url)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        
        guard let daily = json?["daily"] as? [String: Any],
              let dates = daily["time"] as? [String],
              let temps = daily["temperature_2m_min"] as? [Double],
              let tempMaxes = daily["temperature_2m_max"] as? [Double],
              let precip = daily["precipitation_sum"] as? [Double],
              let winds = daily["wind_speed_10m_max"] as? [Double],
              let humidities = daily["relative_humidity_2m_min"] as? [Double]
        else {
            throw WeatherError.invalidResponse
        }
        
        var results: [Forecast] = []
        let count = min(dates.count, temps.count, tempMaxes.count, precip.count, winds.count, humidities.count)
        for i in 0..<count {
            results.append(Forecast(
                temperature: temps[i],
                temperatureMax: tempMaxes[i],
                precipitation: precip[i],
                windSpeed: winds[i],
                humidity: humidities[i]
            ))
        }
        return results
    }
    
    /// Check for frost risk in the next 3 days (fetches its own forecast).
    static func checkFrostRisk(latitude: Double, longitude: Double) async throws -> [FrostAlert] {
        let forecast = try await forecast(latitude: latitude, longitude: longitude)
        return frostAlerts(from: forecast)
    }
    
    /// Derive frost alerts from an already-fetched forecast — no extra network
    /// round trip (the old `checkFrostRisk` re-fetched the same 7 days).
    static func frostAlerts(from forecast: [Forecast]) -> [FrostAlert] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        
        return forecast.prefix(3).enumerated()
            .compactMap { index, day in
                guard day.temperature < WateringThresholds.frostRiskTemperatureCelsius else { return nil }
                let alertDate = calendar.date(byAdding: .day, value: index, to: today) ?? today
                return FrostAlert(
                    isFrostRisk: true,
                    minTemperature: day.temperature,
                    alertDate: alertDate,
                    severity: day.temperature < 0 ? .warning : .watch
                )
            }
    }
    
    /// Get planting window alerts (when it's time to sow/transplant).
    /// Uses the user's custom frost dates when provided, otherwise the USDA zone approximation.
    static func plantingAlerts(frostDates: (last: String?, first: String?), usdaZone: String = "5", varieties: [Variety]) -> [String] {
        let calendar = Calendar.current
        let today = Date()
        var alerts: [String] = []
        
        let lastFrost = FrostDateService.parseFrostDate(frostDates.last ?? "", calendar: calendar)
            ?? FrostDateService.lastSpringFrostDate(for: usdaZone)
        let firstFrost = FrostDateService.parseFrostDate(frostDates.first ?? "", calendar: calendar)
            ?? FrostDateService.firstFallFrostDate(for: usdaZone)
        
        guard let lastFrost = lastFrost else { return [] }
        
        for variety in varieties {
            let sowWindow = calendar.date(byAdding: .day, value: -variety.sowOffset, to: lastFrost)
            if let sowWindow = sowWindow {
                let daysUntilSow = Int(sowWindow.timeIntervalSince(today).days)
                if daysUntilSow <= 7 && daysUntilSow >= 0 {
                    alerts.append("Time to sow \(variety.name)")
                }
            }
            
            if let firstFrost = firstFrost, variety.frostTolerance == .tender {
                let daysUntilFrost = Int(firstFrost.timeIntervalSince(today).days)
                if daysUntilFrost <= 14 {
                    alerts.append("Bring in \(variety.name) — frost expected soon")
                }
            }
        }
        
        return alerts
    }
}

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
        
        return byVariety.keys.sorted().map { name in
            advice(
                for: name,
                plants: byVariety[name]!,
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

enum WeatherError: Error {
    case invalidResponse
    case networkError
    case invalidCoordinates
}

// MARK: - Double extension for convenience

extension Double {
    var days: Double { self / 86400.0 }
}
