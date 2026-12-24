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
    // Internal (not private): WeatherOutlook.swift's `DailyForecast.dayKey`
    // reuses these formatters from a separate extension file.
    static let currentZoneDayKeyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    
    /// "yyyy-MM-dd" formatter pinned to a specific timezone (used when parsing
    /// Open-Meteo's local-date strings back into `Date`s).
    static func dayKeyFormatter(in timeZone: TimeZone) -> DateFormatter {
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
                // Only *upcoming* frosts: the old `<= 14` with no lower
                // bound kept firing "frost expected soon" for months
                // after the frost had already passed.
                if daysUntilFrost <= 14 && daysUntilFrost >= 0 {
                    alerts.append("Bring in \(variety.name) — frost expected soon")
                }
            }
        }
        // One alert per message, in case the variety list repeats a crop.
        return Array(Set(alerts))
    }
}

