import Foundation

// MARK: - Reminder kinds

enum ReminderKind: String, Codable, CaseIterable, Identifiable {
    case startSeeds        // sow indoors under lights
    case directSow         // sow straight into the ground
    case hardenOff         // tempering seedlings to outdoor conditions
    case transplantOutside // move seedlings into the garden
    case frostProtection   // cover / bring in ahead of a cold night

    var id: String { rawValue }

    var label: String {
        switch self {
        case .startSeeds: return "Start seeds"
        case .directSow: return "Sow outside"
        case .hardenOff: return "Harden off"
        case .transplantOutside: return "Transplant out"
        case .frostProtection: return "Frost protection"
        }
    }

    var icon: String {
        switch self {
        case .startSeeds: return "leaf.fill"
        case .directSow: return "arrow.down.circle.fill"
        case .hardenOff: return "wind"
        case .transplantOutside: return "seedling"
        case .frostProtection: return "snowflake"
        }
    }

    /// Section header in the Reminders list.
    var sectionTitle: String {
        switch self {
        case .startSeeds, .directSow: return "Sowing"
        case .hardenOff, .transplantOutside: return "Getting outside"
        case .frostProtection: return "Protecting"
        }
    }

    /// Frost warnings are worth interrupting for; the rest are not.
    var isTimeSensitive: Bool { self == .frostProtection }
}

// MARK: - Reminder model

/// A single actionable nudge. Pure value type — no SwiftData, no network — so
/// the whole engine is unit-testable and the UI can render it offline.
struct GardenReminder: Identifiable, Equatable {
    /// Stable key: kind + crop + target date. Repeated polls produce the same
    /// id, so notifications never pile up and dismissals survive a refresh.
    let id: String
    let kind: ReminderKind
    let title: String
    let detail: String
    /// The day the action belongs on.
    let date: Date
    /// Crop / plant name (also used to group duplicates).
    let crop: String
    /// When to fire the local notification, or nil for in-app-only planning
    /// items that are too far out to nag about yet.
    let notifiesOn: Date?
    /// Supporting weather line ("Nights 11–13 °C, gusts 18 km/h").
    var weatherNote: String?

    static func key(_ kind: ReminderKind, _ crop: String, _ date: Date, calendar: Calendar = .current) -> String {
        let day = WeatherService.DailyForecast.dayKey(date, calendar: calendar)
        return "\(kind.rawValue)|\(crop.lowercased())|\(day)"
    }
}

/// Where a plant currently lives, which decides which reminders apply.
enum PlantStage: String {
    case indoors   // seedling under lights, waiting for weather
    case outdoors  // already in the ground / pot outside
}

/// Weather-relevant slice of a planted crop. Built from `PlantInstance` by the
/// adapter at the bottom of this file, but deliberately not a SwiftData type.
struct ReminderPlant: Identifiable {
    let id: UUID
    let name: String
    let variety: Variety?
    let stage: PlantStage
    /// When seeds went in (indoors) — used for seedling-age gating.
    let sownDate: Date?
    /// When it went into the ground, or was planned to.
    let plantedDate: Date?
    let windExposure: WindExposure?
    let zoneName: String?
    let quantity: Int
}

/// Everything the engine needs for one pass.
struct ReminderContext {
    var today: Date = Date()
    /// Last-spring frost BEFORE the ENSO shift (profile value or zone average).
    var lastFrost: Date?
    /// First-fall frost BEFORE the ENSO shift.
    var firstFrost: Date?
    var phase: ClimatePhase = .normal
    /// User fine-tune in days (added to both frost dates).
    var extraShiftDays: Int = 0
    /// Polled daily outlook (16 days from Open-Meteo), cached on device.
    var forecast: [WeatherService.DailyForecast] = []
    /// Days before the target date that a reminder becomes actionable.
    var leadDays: Int = 4
    /// Days past the target date a sowing window stays useful.
    var graceDays: Int = 7
    var calendar: Calendar = .current

    /// Total shift applied to the spring frost date (climate phase + user fine-tune).
    var totalShiftDays: Int { phase.lastFrostShiftDays + extraShiftDays }

    /// The user's fine-tune applies to both frost dates, exactly as the
    /// `extraShiftDays` doc above promises — and exactly as `frostPhrase`
    /// already claims when it quotes `totalShiftDays`.
    var adjustedLastFrost: Date? { shifted(lastFrost, by: totalShiftDays) }
    var adjustedFirstFrost: Date? { shifted(firstFrost, by: phase.firstFrostShiftDays + extraShiftDays) }

    private func shifted(_ date: Date?, by days: Int) -> Date? {
        guard let date else { return nil }
        return calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: date))
    }

    /// Outlook from today onward, sorted, de-duplicated by calendar day.
    var outlook: [WeatherService.DailyForecast] {
        let start = calendar.startOfDay(for: today)
        var seen = Set<String>()
        return forecast
            .filter { calendar.startOfDay(for: $0.date) >= start }
            .sorted { $0.date < $1.date }
            .filter { seen.insert($0.id).inserted }
    }
}

/// Engine output: the reminders plus explanatory notes for the gaps (a crop
/// with no warm window yet is worth saying out loud rather than staying quiet).
struct ReminderSet {
    let reminders: [GardenReminder]
    let notes: [String]

    /// Reminders due today or earlier (badge count).
    var dueTodayCount: Int {
        reminders.filter { ReminderEngine.dayGap(from: $0.date, to: Date()) <= 0 }.count
    }
}

