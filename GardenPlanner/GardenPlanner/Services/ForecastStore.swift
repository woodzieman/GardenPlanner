import Foundation
import CoreLocation

/// Daily forecast poll + on-device cache.
///
/// "Polled daily" means: refresh whenever the app is opened or returns to the
/// foreground and the cache is older than `maxCacheAge`, plus pull-to-refresh
/// and the manual button on the Reminders screen. Results are cached in
/// UserDefaults so the Reminders screen, the frost copy, and the scheduled
/// notifications all keep working offline and survive a relaunch.
///
/// (True background polling would need the Background Modes capability plus a
/// `BGTaskSchedulerPermittedIdentifiers` entry, which the generated Info.plist
/// can't express — until that's added, the app polls on every launch/foreground
/// and pre-schedules notifications up to `horizonDays` ahead, so reminders
/// still arrive when the app is closed.)
@MainActor
final class ForecastStore: ObservableObject {
    static let shared = ForecastStore()

    /// A day is 24 h; 12 h keeps the cache fresh across two app opens a day.
    static let maxCacheAge: TimeInterval = 12 * 60 * 60

    private static let cacheKey = "forecast.dailyCache.v1"

    @Published private(set) var days: [WeatherService.DailyForecast] = []
    @Published private(set) var lastUpdated: Date?
    @Published private(set) var lastError: String?
    @Published private(set) var isRefreshing = false
    /// Location the cached outlook belongs to (so a profile change is visible).
    @Published private(set) var cachedLocation: String?

    private init() {
        restoreCache()
    }

    /// True when the cache is missing, from another location, or older than a day.
    var isStale: Bool {
        guard let lastUpdated else { return true }
        return Date().timeIntervalSince(lastUpdated) > Self.maxCacheAge
    }

    /// Refresh only when needed — used on launch and on foreground.
    func refreshIfNeeded(location: String?, force: Bool = false) async {
        let trimmed = (location ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        // No location in the profile: nothing to poll for (the UI says why).
        guard !trimmed.isEmpty, trimmed.lowercased() != "auto" else { return }

        if !force, !isStale, let cachedLocation,
           cachedLocation.caseInsensitiveCompare(trimmed) == .orderedSame {
            return // cache is fresh and belongs to this location
        }
        await refresh(location: location)
    }

    /// Fetch the 16-day outlook for the profile location and cache it.
    func refresh(location: String?) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        let trimmed = (location ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.lowercased() != "auto" else {
            lastError = "Add your city or ZIP in Settings → Edit Profile to get local weather."
            return
        }

        guard let (lat, lon) = await WeatherService.geocode(trimmed) else {
            lastError = "Couldn't find “\(trimmed)”. Check the city or ZIP in Settings → Edit Profile."
            return
        }

        do {
            let fresh = try await WeatherService.dailyForecast(latitude: lat, longitude: lon)
            guard !fresh.isEmpty else {
                lastError = "The weather service returned no days for “\(trimmed)”."
                return
            }
            days = fresh
            lastUpdated = Date()
            lastError = nil
            cachedLocation = trimmed
            saveCache(location: trimmed, days: fresh, fetchedAt: Date())
        } catch {
            // Keep the stale cache and say so — an old forecast still beats none.
            lastError = "Couldn't refresh the forecast: \(error.localizedDescription)"
        }
    }

    /// Human-readable cache age ("updated 3 h ago").
    var lastUpdatedCopy: String? {
        guard let lastUpdated else { return nil }
        let seconds = Date().timeIntervalSince(lastUpdated)
        if seconds < 3600 { return "updated \(max(1, Int(seconds / 60))) min ago" }
        if seconds < 48 * 3600 { return "updated \(Int(seconds / 3600)) h ago" }
        return "updated \(Int(seconds / 86400)) d ago"
    }

    // MARK: - Cache

    private func restoreCache() {
        guard let data = UserDefaults.standard.data(forKey: Self.cacheKey),
              let blob = try? JSONDecoder().decode(CacheBlob.self, from: data) else { return }
        days = blob.days
        lastUpdated = blob.fetchedAt
        cachedLocation = blob.location
    }

    private func saveCache(location: String, days: [WeatherService.DailyForecast], fetchedAt: Date) {
        let blob = CacheBlob(location: location, days: days, fetchedAt: fetchedAt)
        guard let data = try? JSONEncoder().encode(blob) else { return }
        UserDefaults.standard.set(data, forKey: Self.cacheKey)
    }

    private struct CacheBlob: Codable {
        let location: String
        let days: [WeatherService.DailyForecast]
        let fetchedAt: Date
    }
}
