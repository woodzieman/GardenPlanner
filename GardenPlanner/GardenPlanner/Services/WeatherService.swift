import Foundation
import CoreLocation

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
    
    // MARK: - Open-Meteo client (shared; audit §9.2)
    
    /// The single Open-Meteo endpoint. Named once (audit §9.7) so a base-URL
    /// change is a one-line edit.
    private static let baseURL = "https://api.open-meteo.com/v1/forecast"
    
    /// Cached "yyyy-MM-dd" formatter (audit §7.1). `DateFormatter` is
    /// expensive to construct, and the identity it powers runs per day × per
    /// garden × per reminder evaluation on the main actor. The current-timezone
    /// instance is cached; a different timezone gets a fresh one (never mutate a
    /// shared instance, so there is no cross-call state).
    private static let currentZoneDayKeyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    
    /// "yyyy-MM-dd" formatter pinned to a specific timezone (used when parsing
    /// Open-Meteo's local-date strings back into `Date`s).
    private static func dayKeyFormatter(in timeZone: TimeZone) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = "yyyy-MM-dd"
        return f
    }
    
    /// One raw Open-Meteo daily row plus the location's timezone. The single
    /// place the JSON is turned into Swift, so the 7-day and 16-day paths
    /// share one parser (audit §9.2) and a fix or a retry/timeout lands once.
    struct OpenMeteoDay {
        let date: Date
        let minC: Double
        let maxC: Double
        let precipitationMM: Double
        let windKph: Double
        let gustKph: Double
        let humidityPercent: Double
        
        /// Element-wise optional read (Open-Meteo returns NSNull for missing
        /// days, so a null temperature means "the model has nothing to say"
        /// about that day rather than a fake zero).
        static func value(at index: Int, in array: [Any]) -> Double? {
            guard array.indices.contains(index) else { return nil }
            return (array[index] as? NSNumber)?.doubleValue
        }
    }
    
    /// Fetch and decode the daily arrays for `days` days. `includeHumidity`
    /// and `includeGusts` select the extra fields each caller needs; the
    /// request always asks for the full superset and unused values are simply
    /// ignored, which keeps one endpoint contract for both call sites.
    static func fetchOpenMeteo(
        latitude: Double,
        longitude: Double,
        days: Int,
        includeHumidity: Bool,
        includeGusts: Bool
    ) async throws -> [OpenMeteoDay] {
        let dayCount = min(max(1, days), 16)
        var fields = [
            "temperature_2m_min", "temperature_2m_max",
            "precipitation_sum", "wind_speed_10m_max"
        ]
        if includeHumidity { fields.append("relative_humidity_2m_min") }
        if includeGusts { fields.append("wind_gusts_10m_max") }
        let query = "daily=\(fields.joined(separator: ","))&timezone=auto&forecast_days=\(dayCount)"
        guard let url = URL(string: "\(baseURL)?latitude=\(latitude)&longitude=\(longitude)&\(query)") else {
            throw WeatherError.invalidResponse
        }
        
        let (data, _) = try await URLSession.shared.data(from: url)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let daily = json["daily"] as? [String: Any],
              let rawDates = daily["time"] as? [String],
              let mins = daily["temperature_2m_min"] as? [Any],
              let maxes = daily["temperature_2m_max"] as? [Any],
              let precip = daily["precipitation_sum"] as? [Any],
              let winds = daily["wind_speed_10m_max"] as? [Any] else {
            throw WeatherError.invalidResponse
        }
        
        // Open-Meteo reports the location's own timezone; parse in it so a day
        // boundary means the same thing to us as it does to the forecast.
        let timeZone = (json["timezone"] as? String).flatMap { TimeZone(identifier: $0) } ?? .current
        let formatter = dayKeyFormatter(in: timeZone)
        
        let gusts = includeGusts ? (daily["wind_gusts_10m_max"] as? [Any] ?? []) : []
        let humidities = includeHumidity ? (daily["relative_humidity_2m_min"] as? [Any] ?? []) : []
        
        var results: [OpenMeteoDay] = []
        for (index, raw) in rawDates.enumerated() {
            guard let date = formatter.date(from: raw),
                  let minC = OpenMeteoDay.value(at: index, in: mins),
                  let maxC = OpenMeteoDay.value(at: index, in: maxes) else {
                continue
            }
            results.append(OpenMeteoDay(
                date: Calendar.current.startOfDay(for: date),
                minC: minC,
                maxC: maxC,
                precipitationMM: OpenMeteoDay.value(at: index, in: precip) ?? 0,
                windKph: OpenMeteoDay.value(at: index, in: winds) ?? 0,
                gustKph: includeGusts ? (OpenMeteoDay.value(at: index, in: gusts) ?? 0) : 0,
                humidityPercent: OpenMeteoDay.value(at: index, in: humidities) ?? 50
            ))
        }
        return results
    }
    
    /// Get a 7-day forecast for coordinates.
    static func forecast(latitude: Double, longitude: Double) async throws -> [Forecast] {
        let days = try await fetchOpenMeteo(
            latitude: latitude, longitude: longitude, days: 7,
            includeHumidity: true, includeGusts: false
        )
        return days.map { Forecast(
            temperature: $0.minC,
            temperatureMax: $0.maxC,
            precipitation: $0.precipitationMM,
            windSpeed: $0.windKph,
            humidity: $0.humidityPercent
        ) }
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

// MARK: - Multi-day outlook (daily polling)

extension WeatherService {
    /// One calendar day of the longer outlook.
    ///
    /// `Forecast` above is index-based and 7 days only; the reminder engine
    /// needs real dates plus gusts to line sow / harden-off / transplant dates
    /// up with actual weather, so this type carries them explicitly.
    struct DailyForecast: Identifiable, Codable, Equatable, Hashable {
        let date: Date
        let minC: Double
        let maxC: Double
        let precipitationMM: Double
        let windKph: Double
        let gustKph: Double

        /// `yyyy-MM-dd` — stable identity for caching, dedupe and reminder keys.
        var id: String { Self.dayKey(date) }

        var isFrost: Bool { minC < 0 }

        static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
            // The common case (current zone) hits a cached formatter; any other
            // zone builds one. Never mutate a shared instance.
            let formatter = calendar.timeZone == .current
                ? WeatherService.currentZoneDayKeyFormatter
                : WeatherService.dayKeyFormatter(in: calendar.timeZone)
            return formatter.string(from: date)
        }
    }

    /// Up to 16 days of daily weather (Open-Meteo's cap) with parsed dates.
    ///
    /// Polled once a day and cached on device (see `ForecastStore`) so the app
    /// keeps working offline and can schedule notifications without a network.
    static func dailyForecast(latitude: Double, longitude: Double, days: Int = 16) async throws -> [DailyForecast] {
        let days = try await fetchOpenMeteo(
            latitude: latitude, longitude: longitude, days: days,
            includeHumidity: false, includeGusts: true
        )
        return days.map { DailyForecast(
            date: $0.date,
            minC: $0.minC,
            maxC: $0.maxC,
            precipitationMM: $0.precipitationMM,
            windKph: $0.windKph,
            gustKph: $0.gustKph
        ) }
    }
}

enum WeatherError: Error {
    case invalidResponse
    case networkError
    case invalidCoordinates
}

// MARK: - Geocoding

extension WeatherService {
    /// Geocode a profile location (city name or US ZIP) with CLGeocoder —
    /// Apple, keyless. Falls back to a small city table so a recognized city
    /// still resolves. Returns nil when nothing matches, so callers can say so
    /// explicitly. This is the single source of truth (audit §9.1): the
    /// copies that used to live in WateringPlanService and WeatherView are gone.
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

// MARK: - Double extension for convenience

extension Double {
    var days: Double { self / 86400.0 }
}