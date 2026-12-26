import Foundation
import SwiftUI // LocalizedStringKey for `summary` — both call sites are Text(...)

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
        case .normal: "Normal"
        case .elNino: "El Niño"
        case .laNina: "La Niña"
        }
    }

    var icon: String {
        switch self {
        case .normal: "cloud.sun"
        case .elNino: "thermometer.sun"
        case .laNina: "snowflake"
        }
    }

    /// Days added to the last-spring-frost date (negative = frost earlier).
    var lastFrostShiftDays: Int {
        switch self {
        case .normal: 0
        case .elNino: -7
        case .laNina: 7
        }
    }

    /// Days added to the first-fall-frost date (negative = frost earlier).
    var firstFrostShiftDays: Int {
        switch self {
        case .normal: 0
        case .elNino: 7
        case .laNina: -7
        }
    }

    /// Extra caution (°C) layered on top of frost-protection thresholds:
    /// La Niña springs run colder/stormier than average, El Niño springs milder.
    var protectionCushionC: Double {
        switch self {
        case .normal: 0
        case .elNino: -0.5
        case .laNina: 1
        }
    }

    /// One-line explanation shown under the toggle. Returns a localization
    /// key (not a String) so the catalog can translate it; `label` stays a
    /// plain String on purpose — "Normal"/"El Niño"/"La Niña" are identical
    /// in Spanish, and reminder bodies interpolate it into String copy.
    var summary: LocalizedStringKey {
        switch self {
        case .normal:
            "Planning against your frost dates as they are."
        case .elNino:
            "Warm, wet winter: spring frost usually arrives ~1 week earlier and fall frost ~1 week later — a longer season, so sow and transplant earlier."
        case .laNina:
            "Cool, stormy spring: frost lingers ~1 week later and arrives ~1 week earlier in fall — a shorter season, so hold tender plants back."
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
        case .tender: 10
        case .lightFrost: 5
        case .moderateFrost: 2
        case .hardy: -2
        }
    }

    /// Night temperature below which cover / bring-in is needed.
    var protectionNightMinC: Double {
        switch self {
        case .tender: 5
        case .lightFrost: 1
        case .moderateFrost: -1
        case .hardy: -4
        }
    }

    /// Warmest daytime temperature that makes a hardening-off step worthwhile.
    var hardenOffMinDayC: Double {
        switch self {
        case .tender: 12
        case .lightFrost: 9
        case .moderateFrost: 6
        case .hardy: 3
        }
    }

    /// Gust ceiling (km/h) for a hardening-off step — wind shreds tender
    /// seedlings even on a warm day.
    var hardenOffMaxGustKph: Double {
        switch self {
        case .tender: 25
        case .lightFrost: 35
        case .moderateFrost: 45
        case .hardy: 60
        }
    }

    /// Length of the gradual acclimation window, in days.
    var hardenOffDays: Int {
        switch self {
        case .tender: 7
        case .lightFrost: 5
        case .moderateFrost: 4
        case .hardy: 3
        }
    }

    /// Consecutive warm days required before transplanting out.
    var transplantWarmDays: Int {
        switch self {
        case .tender: 3
        case .lightFrost: 2
        case .moderateFrost: 2
        case .hardy: 1
        }
    }

    /// Seedling age (days from sowing) before it can take a full day outside.
    var minSeedlingAgeDays: Int {
        switch self {
        case .tender: 28
        case .lightFrost: 21
        case .moderateFrost: 18
        case .hardy: 14
        }
    }

    /// Plain-English cold limit, used in reminder copy ("damaged below 5 °C").
    var coldLimitCopy: String {
        switch self {
        case .tender: "damaged below \(Int(protectionNightMinC)) °C"
        case .lightFrost: "bruised below \(Int(protectionNightMinC)) °C"
        case .moderateFrost: "only lightly nipped below \(Int(protectionNightMinC)) °C"
        case .hardy: "fine down to \(Int(protectionNightMinC)) °C"
        }
    }
}
