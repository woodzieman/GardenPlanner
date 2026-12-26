import Foundation
import Observation
import SwiftData
import UIKit
import UserNotifications

// MARK: - Preferences

/// User-facing reminder settings. UserDefaults-backed (not SwiftData) so they
/// never touch the CloudKit schema and stay @AppStorage-compatible.
enum ReminderSettings {
    // `UserDefaults.standard` is a thread-safe singleton (Apple-documented);
    // Swift 6 just doesn't model that, so the unsafe annotation records the
    // contract instead of forcing every caller (including tests) onto the
    // main actor for a prefs read.
    private nonisolated(unsafe) static let defaults = UserDefaults.standard

    // MARK: Climate / timing

    static var climatePhase: ClimatePhase {
        get { ClimatePhase(rawValue: defaults.string(forKey: "reminder.climatePhase") ?? "") ?? .normal }
        set { defaults.set(newValue.rawValue, forKey: "reminder.climatePhase") }
    }

    /// Manual ± days added to both frost dates (local knowledge beats averages).
    static var extraShiftDays: Int {
        get { defaults.object(forKey: "reminder.extraShiftDays") as? Int ?? 0 }
        set { defaults.set(min(max(newValue, -30), 30), forKey: "reminder.extraShiftDays") }
    }

    static var notificationsEnabled: Bool {
        get { defaults.object(forKey: "reminder.notificationsEnabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "reminder.notificationsEnabled") }
    }

    /// Hour of day notifications fire at (morning = act on it the same day).
    static var reminderHour: Int {
        get { defaults.object(forKey: "reminder.hour") as? Int ?? 8 }
        set { defaults.set(min(max(newValue, 6), 21), forKey: "reminder.hour") }
    }

    /// Days ahead of the target date that a reminder becomes actionable.
    static var leadDays: Int {
        get { defaults.object(forKey: "reminder.leadDays") as? Int ?? 4 }
        set { defaults.set(min(max(newValue, 0), 14), forKey: "reminder.leadDays") }
    }

    /// How far ahead notifications are scheduled. The app re-polls daily, so
    /// anything beyond this is recomputed anyway.
    static var horizonDays: Int {
        get { defaults.object(forKey: "reminder.horizonDays") as? Int ?? 10 }
        set { defaults.set(min(max(newValue, 1), 16), forKey: "reminder.horizonDays") }
    }

    // MARK: Dismiss / snooze

    private static let dismissedKey = "reminder.dismissed.v1"
    private static let snoozedKey = "reminder.snoozed.v1"
    /// Entries older than this are pruned (a season is longer than 60 days).
    private static let retention: TimeInterval = 60 * 24 * 60 * 60

    private static func dictionary(_ key: String) -> [String: Double] {
        defaults.dictionary(forKey: key) as? [String: Double] ?? [:]
    }

    private static func store(_ map: [String: Double], forKey key: String) {
        let cutoff = Date().timeIntervalSinceReferenceDate - retention
        let pruned = map.filter { $0.value > cutoff }
        defaults.set(pruned, forKey: key)
    }

    /// True when the user dismissed the reminder, or snoozed it past `now`.
    static func isHidden(_ id: String, now: Date = Date()) -> Bool {
        if dictionary(dismissedKey)[id] != nil { return true }
        if let until = dictionary(snoozedKey)[id], until > now.timeIntervalSinceReferenceDate {
            return true
        }
        return false
    }

    static func dismiss(_ id: String) {
        var dismissed = dictionary(dismissedKey)
        dismissed[id] = Date().timeIntervalSinceReferenceDate
        store(dismissed, forKey: dismissedKey)
        // Dismissing is stronger than snoozing: drop any pending snooze for
        // this reminder so it stays hidden until the user explicitly un-hides
        // it. (Calling `unhide` here would delete the entry just written and
        // make dismiss a no-op.)
        var snoozed = dictionary(snoozedKey)
        snoozed.removeValue(forKey: id)
        store(snoozed, forKey: snoozedKey)
    }

    static func snooze(_ id: String, until: Date) {
        var map = dictionary(snoozedKey)
        map[id] = until.timeIntervalSinceReferenceDate
        store(map, forKey: snoozedKey)
    }

    static func unhide(_ id: String) {
        var dismissed = dictionary(dismissedKey)
        dismissed.removeValue(forKey: id)
        store(dismissed, forKey: dismissedKey)
        var snoozed = dictionary(snoozedKey)
        snoozed.removeValue(forKey: id)
        store(snoozed, forKey: snoozedKey)
    }

    /// Wipe every stored preference (used by Settings → Reset App Data).
    static func reset() {
        for key in ["reminder.climatePhase", "reminder.extraShiftDays", "reminder.notificationsEnabled",
                    "reminder.hour", "reminder.leadDays", "reminder.horizonDays",
                    dismissedKey, snoozedKey]
        {
            defaults.removeObject(forKey: key)
        }
    }
}

// MARK: - Notifications

/// Turns reminders into local notifications. Identifiers are the reminder keys,
/// so a re-poll replaces rather than duplicates, and a dismissed reminder is
/// never re-fired.
@MainActor
enum ReminderScheduler {
    /// Hard cap so a big garden can't flood the notification centre.
    static let maxScheduled = 24

    /// The user's current notification authorization, so the UI can tell
    /// "not yet asked" apart from "permanently denied" and show the right
    /// recovery path (audit §5.3).
    static var status: UNAuthorizationStatus {
        get async {
            await withCheckedContinuation { continuation in
                UNUserNotificationCenter.current().getNotificationSettings { settings in
                    continuation.resume(returning: settings.authorizationStatus)
                }
            }
        }
    }

    /// True when the user has granted (or provisionally granted) notification
    /// permission. Mirrors `status == .authorized || .provisional`.
    static var isAuthorized: Bool {
        get async {
            await withCheckedContinuation { continuation in
                UNUserNotificationCenter.current().getNotificationSettings { settings in
                    continuation.resume(returning: settings.authorizationStatus == .authorized
                        || settings.authorizationStatus == .provisional)
                }
            }
        }
    }

    /// Ask for permission (call from a user gesture — the Reminders screen button).
    static func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            // Release-visible (audit §5.3): a silent `return false` hid the
            // failure; log it so a denied/throwing prompt is diagnosable.
            NSLog("GardenPlanner: notification authorization request failed")
            return false
        }
    }

    /// Open this app's page in the iOS Settings app. Once permission is denied
    /// the system never re-prompts, so the Settings app is the only recovery
    /// path (audit §5.3).
    static func openNotificationSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    /// Replace every pending reminder notification with the current set.
    static func sync(reminders: [GardenReminder], calendar: Calendar = .current) async {
        let center = UNUserNotificationCenter.current()

        guard ReminderSettings.notificationsEnabled else {
            center.removeAllPendingNotificationRequests()
            return
        }
        guard await isAuthorized else { return }

        let now = Date()

        // Pure decision step first (TODO §6): unit-tested without a
        // notification center, then mapped to UNNotificationRequests here.
        let plan = Self.scheduledTriggers(reminders: reminders, now: now, calendar: calendar)
        let remindersByID = Dictionary(reminders.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        var requests: [UNNotificationRequest] = []
        for (id, triggerDate) in plan {
            guard let reminder = remindersByID[id] else { continue }

            let content = UNMutableNotificationContent()
            content.title = reminder.title
            content.body = [reminder.detail, reminder.weatherNote].compactMap(\.self).joined(separator: " ")
            content.userInfo = ["reminderId": reminder.id, "kind": reminder.kind.rawValue]
            content.threadIdentifier = "garden-reminders"
            content.interruptionLevel = reminder.kind.isTimeSensitive ? .timeSensitive : .active

            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: triggerDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            requests.append(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        }

        // There is no plural add API (audit §5.1), so schedule one at a time
        // through the async alternative and log each failure rather than
        // letting it pass silently. The async form also avoids capturing a
        // non-Sendable request in a callback closure.
        //
        // Order matters (audit §5.4): add the new set FIRST — `add` replaces
        // any pending request with the same identifier — and only then prune
        // the leftovers. A process kill mid-sync can therefore leave a stale
        // notification behind, but it can never wipe the whole set the way
        // remove-all-then-add did.
        for request in requests {
            do {
                try await center.add(request)
            } catch {
                NSLog(
                    "GardenPlanner: failed to schedule notification \(request.identifier): \(error.localizedDescription)"
                )
            }
        }

        let freshIDs = Set(requests.map(\.identifier))
        let pending = await center.pendingNotificationRequests()
        let stale = pending.map(\.identifier).filter { !freshIDs.contains($0) }
        if !stale.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: stale)
        }
    }

    static func cancelAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }

    /// Pure planning step: which reminders get a notification, and when.
    /// Extracted from `sync` so the filtering rules (hidden / past / horizon /
    /// cap / reminder hour) are unit-testable without a notification center
    /// (TODO §6 — audit's top test-coverage addition).
    static func scheduledTriggers(
        reminders: [GardenReminder],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [(id: String, fireDate: Date)] {
        let today = calendar.startOfDay(for: now)
        let horizon = calendar.date(byAdding: .day, value: ReminderSettings.horizonDays, to: today) ?? now

        var plan: [(id: String, fireDate: Date)] = []
        var seen = Set<String>()
        for reminder in reminders {
            guard plan.count < maxScheduled else { break }
            // One trigger per reminder id — a duplicated input row would
            // otherwise schedule the same identifier twice.
            guard seen.insert(reminder.id).inserted else { continue }
            guard let fireDate = reminder.notifiesOn else { continue }
            guard !ReminderSettings.isHidden(reminder.id, now: now) else { continue }
            guard let triggerDate = calendar.date(bySettingHour: ReminderSettings.reminderHour,
                                                  minute: 0, second: 0, of: fireDate) else { continue }
            // Never schedule into the past; anything older is already handled
            // (or missed) and will be recomputed on the next poll.
            guard triggerDate > now, triggerDate <= horizon else { continue }
            plan.append((reminder.id, triggerDate))
        }
        return plan
    }
}

// MARK: - Status

/// Lightweight observable that the Track hub row and the tab badge read, so
/// they can show "3 due" without recomputing the engine themselves.
///
/// `@Observable` (audit §4.2/§8.1): views that read these properties in their
/// body track them automatically — no `@Published`/`@ObservedObject` plumbing.
@MainActor
@Observable
final class ReminderStatus {
    static let shared = ReminderStatus()

    private(set) var dueTodayCount = 0
    private(set) var totalCount = 0
    private(set) var lastRun: Date?

    private init() {}

    func update(with set: ReminderSet) {
        let today = Calendar.current.startOfDay(for: Date())
        dueTodayCount = set.reminders.count(where: {
            Calendar.current.startOfDay(for: $0.date) <= today
        })
        totalCount = set.reminders.count
        lastRun = Date()
    }

    func clear() {
        dueTodayCount = 0
        totalCount = 0
    }
}

// MARK: - Coordinator

/// One pass of the whole feature: poll the forecast when stale, rebuild the
/// reminder set from the garden + seed packets, and reschedule notifications.
/// Called on launch, on foreground, and from the Reminders screen.
@MainActor
enum ReminderCoordinator {
    struct Run {
        let set: ReminderSet
        let forecastDays: Int
        let lastUpdated: Date?
        let error: String?
    }

    static func run(
        modelContext: ModelContext,
        gardens: [Garden],
        force: Bool = false
    ) async -> Run {
        let garden = GardenSelection.load(in: gardens)
        let profile = garden?.profile

        // 1. Daily poll (cached; no-op when fresh).
        await ForecastStore.shared.refreshIfNeeded(location: profile?.location, force: force)

        // 2. Inputs.
        let plants = ReminderEngine.plants(
            from: garden?.plantInstances ?? [],
            varieties: PlantDatabaseService.shared.loadVarietiesSync()
        )
        let seeds = ReminderEngine.seedVarieties(
            from: (try? modelContext.fetch(FetchDescriptor<SeedRecord>())) ?? []
        )

        // 3. Compute.
        let context = ReminderContext(
            today: Date(),
            lastFrost: FrostDateService.parseFrostDate(profile?.lastFrostDate ?? "", calendar: .current)
                ?? FrostDateService.lastSpringFrostDate(for: profile?.usdaZone ?? "5"),
            firstFrost: FrostDateService.parseFrostDate(profile?.firstFrostDate ?? "", calendar: .current)
                ?? FrostDateService.firstFallFrostDate(for: profile?.usdaZone ?? "5"),
            phase: ReminderSettings.climatePhase,
            extraShiftDays: ReminderSettings.extraShiftDays,
            forecast: ForecastStore.shared.days,
            leadDays: ReminderSettings.leadDays
        )
        let set = ReminderEngine.reminders(plants: plants, seeds: seeds, context: context)

        // 4. Publish for badges, then schedule notifications.
        ReminderStatus.shared.update(with: set)
        await ReminderScheduler.sync(reminders: set.reminders)

        return Run(
            set: set,
            forecastDays: ForecastStore.shared.days.count,
            lastUpdated: ForecastStore.shared.lastUpdated,
            error: ForecastStore.shared.lastError
        )
    }
}
