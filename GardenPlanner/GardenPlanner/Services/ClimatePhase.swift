import Foundation

// MARK: - Climate phase (ENSO)

/// Coarse ENSO (El Niño–Southern Oscillation) setting that shifts the frost
/// dates every reminder is built from.
///
/// These shifts are continental-US averages, not a forecast: El Niño winters
/// run mild and wet across the north, so the last spring frost usually lands
/// about a week early and the first fall frost about a week late — a longer
/// season, so sowing moves earlier. La Niña flips that (cool, stormy springs,
/// early falls). The user's own frost dates (Settings → Edit Profile) always
/// win; the fine-tune stepper on the Reminders screen covers local quirks.
enum ClimatePhase: String, CaseIterable, Identifiable, Codable {
    case normal
    case elNino
    case laNina

    var id: String { rawValue }

    var label: String {
        switch self {
        case .normal: return "Normal"
        case .elNino: return "El Niño"
        case .laNina: return "La Niña"
        }
    }

    var icon: String {
        switch self {
        case .normal: return "cloud.sun"
        case .elNino: return "thermometer.sun"
        case .laNina: return "snowflake"
        }
    }

    /// Days added to the last-spring-frost date (negative = frost earlier).
    var lastFrostShiftDays: Int {
        switch self {
        case .normal: return 0
        case .elNino: return -7
        case .laNina: return 7
        }
    }

    /// Days added to the first-fall-frost date (negative = frost earlier).
    var firstFrostShiftDays: Int {
        switch self {
        case .normal: return 0
        case .elNino: return 7
        case .laNina: return -7
        }
    }

    /// Extra caution (°C) layered on top of frost-protection thresholds:
    /// La Niña springs run colder/stormier than average, El Niño springs milder.
    var protectionCushionC: Double {
        switch self {
        case .normal: return 0
        case .elNino: return -0.5
        case .laNina: return 1
        }
    }

    /// One-line explanation shown under the toggle.
    var summary: String {
        switch self {
        case .normal:
            return "Planning against your frost dates as they are."
        case .elNino:
            return "Warm, wet winter: spring frost usually arrives ~1 week earlier and fall frost ~1 week later — a longer season, so sow and transplant earlier."
        case .laNina:
            return "Cool, stormy spring: frost lingers ~1 week later and arrives ~1 week earlier in fall — a shorter season, so hold tender plants back."
        }
    }
}

// MARK: - Per-plant weather thresholds

/// Weather gates are per frost-tolerance class: a tomato and a kale plant are
/// not "outside when it's warm" in the same way. Values follow the usual
/// extension-service guidance (tender = nights above 10 °C / 50 °F).
extension FrostTolerance {
    /// Coldest overnight air (°C) this plant tolerates outside unaided.
    var outdoorNightMinC: Double {
        switch self {
        case .tender: return 10
        case .lightFrost: return 5
        case .moderateFrost: return 2
        case .hardy: return -2
        }
    }

    /// Night temperature below which cover / bring-in is needed.
    var protectionNightMinC: Double {
        switch self {
        case .tender: return 5
        case .lightFrost: return 1
        case .moderateFrost: return -1
        case .hardy: return -4
        }
    }

    /// Warmest daytime temperature that makes a hardening-off step worthwhile.
    var hardenOffMinDayC: Double {
        switch self {
        case .tender: return 12
        case .lightFrost: return 9
        case .moderateFrost: return 6
        case .hardy: return 3
        }
    }

    /// Gust ceiling (km/h) for a hardening-off step — wind shreds tender
    /// seedlings even on a warm day.
    var hardenOffMaxGustKph: Double {
        switch self {
        case .tender: return 25
        case .lightFrost: return 35
        case .moderateFrost: return 45
        case .hardy: return 60
        }
    }

    /// Length of the gradual acclimation window, in days.
    var hardenOffDays: Int {
        switch self {
        case .tender: return 7
        case .lightFrost: return 5
        case .moderateFrost: return 4
        case .hardy: return 3
        }
    }

    /// Consecutive warm days required before transplanting out.
    var transplantWarmDays: Int {
        switch self {
        case .tender: return 3
        case .lightFrost: return 2
        case .moderateFrost: return 2
        case .hardy: return 1
        }
    }

    /// Seedling age (days from sowing) before it can take a full day outside.
    var minSeedlingAgeDays: Int {
        switch self {
        case .tender: return 28
        case .lightFrost: return 21
        case .moderateFrost: return 18
        case .hardy: return 14
        }
    }

    /// Plain-English cold limit, used in reminder copy ("damaged below 5 °C").
    var coldLimitCopy: String {
        switch self {
        case .tender: return "damaged below \(Int(protectionNightMinC)) °C"
        case .lightFrost: return "bruised below \(Int(protectionNightMinC)) °C"
        case .moderateFrost: return "only lightly nipped below \(Int(protectionNightMinC)) °C"
        case .hardy: return "fine down to \(Int(protectionNightMinC)) °C"
        }
    }
}
