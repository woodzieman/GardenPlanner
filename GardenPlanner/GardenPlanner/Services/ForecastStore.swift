import CoreLocation
import Foundation
import Observation

/// Daily forecast poll + on-device cache.
///
/// "Polled daily" means: refresh whenever the app is opened or returns to the
/// foreground and the cache is older than `maxCacheAge`, plus pull-to-refresh
/// and the manual button on the Reminders screen. Results are cached in a
/// file under Caches/ so the Reminders screen, the frost copy, and the
/// scheduled notifications all keep working offline and survive a relaunch —
/// without putting the user's garden location into the prefs plist, which is
/// backed up by default and never evicted (audit §6.3). A cache miss is only
/// ever a re-poll away.
///
/// (True background polling would need the Background Modes capability plus a
/// `BGTaskSchedulerPermittedIdentifiers` entry, which the generated Info.plist
/// can't express — until that's added, the app polls on every launch/foreground
/// and pre-schedules notifications up to `horizonDays` ahead, so reminders
/// still arrive when the app is closed.)
/// `@Observable` (audit §4.2/§8.1): readers in a view body track only the
/// properties they actually use.
@MainActor
@Observable
final class ForecastStore {
    static let shared = ForecastStore()

    /// A day is 24 h; 12 h keeps the cache fresh across two app opens a day.
    static let maxCacheAge: TimeInterval = 12 * 60 * 60

    /// Cache lives under Caches/ (audit §6.3): evictable, excluded from
    /// device backups, and no longer mixing user data into the prefs plist.
    /// `nonisolated` because it is a pure path computation used as an init
    /// default argument (evaluated off the main actor).
    nonisolated static var defaultCacheFileURL: URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return dir.appendingPathComponent("forecast.dailyCache.v1.json")
    }

    /// Pre-§6.3 location of the same blob; migrated once, then deleted.
    private static let legacyDefaultsKey = "forecast.dailyCache.v1"

    private let cacheFileURL: URL

    private(set) var days: [WeatherService.DailyForecast] = []
    private(set) var lastUpdated: Date?
    private(set) var lastError: String?
    private(set) var isRefreshing = false
    /// Location the cached outlook belongs to (so a profile change is visible).
    private(set) var cachedLocation: String?

    /// `cacheFileURL` is injectable so tests can use a temporary directory
    /// instead of the app's real Caches folder.
    init(cacheFileURL: URL = ForecastStore.defaultCacheFileURL) {
        self.cacheFileURL = cacheFileURL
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
           cachedLocation.caseInsensitiveCompare(trimmed) == .orderedSame
        {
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
        // Clock skew / a restored cache from the "future" reads as just now,
        // not as a negative age.
        if seconds < 60 { return "updated just now" }
        if seconds < 3600 { return "updated \(max(1, Int(seconds / 60))) min ago" }
        if seconds < 48 * 3600 { return "updated \(Int(seconds / 3600)) h ago" }
        return "updated \(Int(seconds / 86400)) d ago"
    }

    // MARK: - Cache

    /// One-shot read at launch. The payload is ~16 days of numbers (a few KB)
    /// and this runs exactly once per process start, so the synchronous decode
    /// on the main actor is accepted here (audit §7.3); every *write* goes off
    /// the main actor instead.
    private func restoreCache() {
        if let blob = Self.readBlob(from: cacheFileURL) {
            apply(blob)
            return
        }
        // Migrate the pre-§6.3 UserDefaults copy, then remove it from prefs.
        if let data = UserDefaults.standard.data(forKey: Self.legacyDefaultsKey),
           let blob = try? JSONDecoder().decode(CacheBlob.self, from: data)
        {
            UserDefaults.standard.removeObject(forKey: Self.legacyDefaultsKey)
            apply(blob)
            let url = cacheFileURL
            Task.detached(priority: .utility) {
                if let data = try? JSONEncoder().encode(blob) {
                    try? data.write(to: url, options: .atomic)
                }
            }
        }
    }

    private func apply(_ blob: CacheBlob) {
        days = blob.days
        lastUpdated = blob.fetchedAt
        cachedLocation = blob.location
    }

    private func saveCache(location: String, days: [WeatherService.DailyForecast], fetchedAt: Date) {
        let blob = CacheBlob(location: location, days: days, fetchedAt: fetchedAt)
        let url = cacheFileURL
        // Encode + write off the main actor (audit §7.3): this runs right
        // after a network fetch, potentially while the UI is mid-scroll.
        Task.detached(priority: .utility) {
            guard let data = try? JSONEncoder().encode(blob) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }

    private nonisolated static func readBlob(from url: URL) -> CacheBlob? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(CacheBlob.self, from: data)
    }

    /// Internal (not private) so `ForecastStoreTests` can construct cache
    /// blobs directly instead of going through the network.
    struct CacheBlob: Codable, Sendable {
        let location: String
        let days: [WeatherService.DailyForecast]
        let fetchedAt: Date
    }
}
