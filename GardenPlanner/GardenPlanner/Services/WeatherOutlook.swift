import Foundation
import CoreLocation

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

