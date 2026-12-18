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

// MARK: - Engine

/// Turns frost dates + an ENSO phase + a daily-polled forecast into concrete,
/// per-plant reminders. Every rule here is a pure function so it can be tested
/// without a device, a network, or a database.
enum ReminderEngine {

    // MARK: Calendar math

    /// Whole days between two dates (positive when `to` is after `from`).
    static func dayGap(from: Date, to: Date, calendar: Calendar = .current) -> Int {
        let a = calendar.startOfDay(for: from)
        let b = calendar.startOfDay(for: to)
        return calendar.dateComponents([.day], from: a, to: b).day ?? 0
    }

    /// The frost date a variety's offsets run from: the (adjusted) first fall
    /// frost for fall plantings — garlic, spring bulbs — the (adjusted) last
    /// spring frost for everything else. Falls back to the last frost when the
    /// context carries no first-frost date, so a fall crop degrades to spring
    /// timing instead of disappearing from the reminder list.
    static func anchorFrost(for variety: Variety, context: ReminderContext) -> Date? {
        if variety.plantingSeason.anchorsToFirstFrost, let first = context.adjustedFirstFrost {
            return first
        }
        return context.adjustedLastFrost
    }

    /// Target sowing date for a variety under the current climate phase.
    /// Indoor-start crops are sown `sowOffset` days before the anchor frost;
    /// outdoor crops land on the variety's frost buffer. The anchor is the
    /// first fall frost for fall plantings, the last spring frost otherwise.
    static func sowTarget(for variety: Variety, context: ReminderContext) -> Date? {
        guard let anchor = anchorFrost(for: variety, context: context) else { return nil }
        if variety.sowMethod == .indoorStart {
            return context.calendar.date(byAdding: .day, value: -variety.sowOffset, to: anchor)
        }
        return context.calendar.date(byAdding: .day, value: variety.directSowBuffer, to: anchor)
    }

    /// Target transplant date for an indoor-start variety (nil for outdoor
    /// crops). `transplantOffset` is signed relative to the anchor frost (see
    /// `anchorFrost`): positive lands after it, negative before.
    static func transplantTarget(for variety: Variety, context: ReminderContext) -> Date? {
        guard variety.sowMethod == .indoorStart, let anchor = anchorFrost(for: variety, context: context) else { return nil }
        return context.calendar.date(byAdding: .day, value: variety.transplantOffset, to: anchor)
    }

    /// First day of the gradual acclimation window.
    static func hardenOffStart(transplantDate: Date, days: Int, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: -(max(1, days) - 1), to: calendar.startOfDay(for: transplantDate))
            ?? transplantDate
    }

    // MARK: Weather gates

    /// Gust ceiling for a hardening-off step, tightened for exposed beds.
    static func gustLimit(tolerance: FrostTolerance, exposure: WindExposure?) -> Double {
        var limit = tolerance.hardenOffMaxGustKph
        switch exposure {
        case .exposed, .coastal: limit *= 0.7
        case .sheltered: limit *= 1.2
        default: break
        }
        return limit
    }

    /// Is this a day worth spending outside with the seedlings?
    static func isHardenOffDay(
        _ day: WeatherService.DailyForecast,
        tolerance: FrostTolerance,
        exposure: WindExposure? = nil
    ) -> Bool {
        guard day.maxC >= tolerance.hardenOffMinDayC else { return false }
        // A freezing night before the step undoes the progress.
        guard day.minC >= tolerance.protectionNightMinC - 1 else { return false }
        return day.gustKph <= gustLimit(tolerance: tolerance, exposure: exposure)
    }

    /// Is this a day warm *and* calm enough to put a plant in the ground?
    static func isPlantingDay(
        _ day: WeatherService.DailyForecast,
        tolerance: FrostTolerance,
        exposure: WindExposure? = nil
    ) -> Bool {
        guard day.minC >= tolerance.outdoorNightMinC else { return false }
        guard day.maxC >= tolerance.hardenOffMinDayC + 2 else { return false }
        return day.gustKph <= gustLimit(tolerance: tolerance, exposure: exposure)
    }

    /// First day in the outlook that opens a planting window: `transplantWarmDays`
    /// consecutive days above the plant's night threshold, and (for tender and
    /// light-frost crops) no freeze anywhere in the following week.
    static func firstTransplantWindow(
        in days: [WeatherService.DailyForecast],
        tolerance: FrostTolerance,
        exposure: WindExposure? = nil,
        earliest: Date? = nil,
        calendar: Calendar = .current
    ) -> WeatherService.DailyForecast? {
        let needed = max(1, tolerance.transplantWarmDays)
        guard days.count >= needed else { return nil }

        let earliestDay = earliest.map { calendar.startOfDay(for: $0) }
        for (index, day) in days.enumerated() {
            if let earliestDay, calendar.startOfDay(for: day.date) < earliestDay { continue }
            guard isPlantingDay(day, tolerance: tolerance, exposure: exposure) else { continue }

            let run = days[index ..< min(days.count, index + needed)]
            guard run.count == needed else { return nil }
            guard run.allSatisfy({ isPlantingDay($0, tolerance: tolerance, exposure: exposure) }) else { continue }

            if tolerance == .tender || tolerance == .lightFrost {
                let week = days[index ..< min(days.count, index + 8)]
                if week.contains(where: { $0.minC < 0 }) { continue }
            }
            return day
        }
        return nil
    }

    /// Nights in the outlook that fall below this plant's protection line.
    static func frostRiskDays(
        in days: [WeatherService.DailyForecast],
        tolerance: FrostTolerance,
        phase: ClimatePhase = .normal
    ) -> [WeatherService.DailyForecast] {
        let line = tolerance.protectionNightMinC + phase.protectionCushionC
        return days.filter { $0.minC < line }
    }

    // MARK: Copy helpers

    static func shortDate(_ date: Date, calendar: Calendar = .current) -> String {
        // The two-argument formatting API is the iOS 17-legal one used across
        // the app (see FrostDateService); the `.year(.omitted)` member of the
        // compositional API is iOS 18+ and broke the build (audit §4.1/§5.1).
        date.formatted(date: .abbreviated, time: .omitted)
    }

    static func temperature(_ value: Double) -> String {
        "\(Int(value.rounded())) °C"
    }

    private static func weatherLine(_ day: WeatherService.DailyForecast) -> String {
        "High \(temperature(day.maxC)), low \(temperature(day.minC)), gusts \(Int(day.gustKph.rounded())) km/h"
    }

    /// Hardening-off guidance for a given step through the window.
    private static func hardenOffStep(step: Int, of total: Int, isFinalDay: Bool) -> String {
        if isFinalDay {
            return "Last step — leave the tray out overnight, then it's ready for the ground."
        }
        let fraction = total > 1 ? Double(step) / Double(total) : 1
        switch fraction {
        case ..<0.2:
            return "Step \(step) of \(total): 1–2 hours in sheltered shade, then bring it back in."
        case ..<0.5:
            return "Step \(step) of \(total): 2–4 hours out of direct sun, out of the wind."
        case ..<0.85:
            return "Step \(step) of \(total): half a day outside in dappled light."
        default:
            return "Step \(step) of \(total): a full day outside, morning sun is fine now."
        }
    }

    // MARK: Main pass

    /// Build every reminder for the season.
    /// - Parameters:
    ///   - plants: crops already sown/planted in the garden.
    ///   - seeds: varieties whose seed packets the user has (Scan tab) — these
    ///     drive the "start seeds" nudges.
    ///   - context: frost dates, ENSO phase, and the daily-polled outlook.
    static func reminders(
        plants: [ReminderPlant],
        seeds: [Variety],
        context: ReminderContext
    ) -> ReminderSet {
        var collected: [GardenReminder] = []
        var notes: [String] = []
        let cal = context.calendar
        let today = cal.startOfDay(for: context.today)
        let outlook = context.outlook

        func add(_ reminder: GardenReminder) {
            // One reminder per kind + crop + day: repeated polls and duplicate
            // plantings of the same crop collapse into a single nudge.
            if !collected.contains(where: { $0.id == reminder.id }) {
                collected.append(reminder)
            }
        }

        // 1. Seeds on hand → sow indoors / sow outside.
        for variety in seeds.sorted(by: { $0.name.lowercased() < $1.name.lowercased() }) {
            guard let target = sowTarget(for: variety, context: context) else { continue }
            let gap = dayGap(from: today, to: target, calendar: cal)   // >0 = still ahead
            if gap > 30 { continue }                 // too far out to be useful yet
            if gap < -context.graceDays { continue } // this window has closed

            let isIndoor = variety.sowMethod == .indoorStart
            let kind: ReminderKind = isIndoor ? .startSeeds : .directSow
            // Sets, crowns and divisions are planted, not sown — the nudge should
            // not tell someone to sow an asparagus crown.
            let verb = (isIndoor || variety.sowMethod == .directSow) ? "Sow" : "Plant"
            // Nudge `leadDays` ahead of the target — but never in the past.
            let leadDate = cal.date(byAdding: .day, value: -max(0, context.leadDays), to: target) ?? target
            let notifyDate = max(today, leadDate)
            let overdue = gap < 0

            let title: String
            if isIndoor {
                title = overdue ? "Start \(variety.name) seeds — running late" : "Start \(variety.name) seeds"
            } else {
                title = "\(verb) \(variety.name) outside"
            }

            var detail: String
            if isIndoor {
                let weeks = max(1, Int((Double(variety.sowOffset) / 7).rounded()))
                let frostCopy = frostPhrase(context: context, for: variety)
                detail = "Sow indoors by \(shortDate(target, calendar: cal)) — about \(weeks) week\(weeks == 1 ? "" : "s") before \(frostCopy)."
                if let transplant = transplantTarget(for: variety, context: context) {
                    let toHarvest = cal.date(byAdding: .day, value: variety.daysToMature, to: target)
                    detail += " Transplant out around \(shortDate(transplant, calendar: cal))"
                    if let toHarvest { detail += ", harvest near \(shortDate(toHarvest, calendar: cal))" }
                    detail += "."
                }
            } else {
                let buffer = variety.directSowBuffer
                let isFall = variety.plantingSeason.anchorsToFirstFrost
                let frostName = variety.plantingSeason.frostName
                let timing: String
                if buffer < 0 {
                    timing = isFall
                        ? "goes in \(abs(buffer)) day\(abs(buffer) == 1 ? "" : "s") before the \(frostName)"
                        : "hardy enough for \(abs(buffer)) day\(abs(buffer) == 1 ? "" : "s") before the \(frostName)"
                } else if buffer > 0 {
                    timing = isFall
                        ? "\(buffer) day\(buffer == 1 ? "" : "s") after the \(frostName)"
                        : "needs soil warm — \(buffer) day\(buffer == 1 ? "" : "s") after the \(frostName)"
                } else {
                    timing = isFall ? "around the \(frostName)" : "wait until after the \(frostName)"
                }
                let placement = variety.sowMethod == .plantMaterial
                    ? "Plant in the garden"
                    : "Sow directly in the garden"
                detail = "\(placement) by \(shortDate(target, calendar: cal)) — \(timing) (\(frostPhrase(context: context, for: variety)))."
            }
            if overdue {
                detail += " The window slipped — \(verb.lowercased()) now if you still want a harvest this season."
            }

            // Weather sanity check for the sowing day itself.
            var weatherNote: String?
            if let sowDay = outlook.first(where: { cal.isDate($0.date, inSameDayAs: target) }) {
                weatherNote = weatherLine(sowDay)
                if !isIndoor && sowDay.precipitationMM >= 20 {
                    detail += " Heavy rain is forecast that day — wait for the soil to drain or you'll compact it."
                }
            }

            add(GardenReminder(
                id: GardenReminder.key(kind, variety.name, target, calendar: cal),
                kind: kind,
                title: title,
                detail: detail,
                date: target,
                crop: variety.name,
                notifiesOn: notifyDate,
                weatherNote: weatherNote
            ))
        }

        // 2. Plants in the garden → harden off, transplant, protect.
        for plant in plants {
            guard let variety = plant.variety else {
                notes.append("No plant-database match for “\(plant.name)” — link it to a variety to get weather reminders.")
                continue
            }
            let tolerance = variety.frostTolerance
            let label = plant.quantity > 1 ? "\(plant.name) (×\(plant.quantity))" : plant.name

            switch plant.stage {
            case .indoors:
                // Calendar target, nudged by the ENSO phase.
                let target = transplantTarget(for: variety, context: context) ?? plant.plantedDate
                guard let target else {
                    notes.append("No transplant date for \(label) — set your frost dates in Settings → Edit Profile.")
                    continue
                }

                // Seedling age gate: a 10-day-old tomato is not ready to move,
                // even when the forecast is perfect.
                let sown = plant.sownDate ?? plant.plantedDate
                let readyDate = sown.map {
                    cal.date(byAdding: .day, value: tolerance.minSeedlingAgeDays, to: $0) ?? $0
                }

                // Harden-off window: only days the weather actually allows.
                let start = hardenOffStart(transplantDate: target, days: tolerance.hardenOffDays, calendar: cal)
                let feasible = outlook.filter { day in
                    cal.startOfDay(for: day.date) >= cal.startOfDay(for: start)
                        && cal.startOfDay(for: day.date) <= cal.startOfDay(for: target)
                        && isHardenOffDay(day, tolerance: tolerance, exposure: plant.windExposure)
                }
                let totalSteps = max(1, dayGap(from: start, to: target, calendar: cal) + 1)
                for (index, day) in feasible.enumerated() {
                    let step = dayGap(from: start, to: day.date, calendar: cal) + 1
                    let isFinal = index == feasible.count - 1 || cal.isDate(day.date, inSameDayAs: target)
                    let exposureNote: String = {
                        switch plant.windExposure {
                        case .exposed, .coastal: return " This bed is windy — keep them tucked out of the gusts."
                        case .sheltered: return ""
                        case .moderate, .none: return ""
                        }
                    }()
                    add(GardenReminder(
                        id: GardenReminder.key(.hardenOff, groupKey(for: plant), day.date, calendar: cal),
                        kind: .hardenOff,
                        title: "Harden off \(label) — day \(step) of \(totalSteps)",
                        detail: hardenOffStep(step: step, of: totalSteps, isFinalDay: isFinal) + exposureNote,
                        date: day.date,
                        crop: label,
                        notifiesOn: day.date,
                        weatherNote: weatherLine(day)
                    ))
                }
                if feasible.isEmpty {
                    notes.append("No hardening-off days in the outlook for \(label) yet — the forecast stays too cold or too gusty before \(shortDate(target, calendar: cal)).")
                }

                // Transplant window: forecast-driven, not just calendar-driven.
                if let window = firstTransplantWindow(
                    in: outlook, tolerance: tolerance,
                    exposure: plant.windExposure, earliest: target, calendar: cal
                ) {
                    // The weather may open before the seedling is big enough —
                    // the reminder then waits for the older of the two dates.
                    let effectiveDate = [window.date, readyDate].compactMap { $0 }.max() ?? window.date
                    let nights = outlook
                        .filter { cal.startOfDay(for: $0.date) >= cal.startOfDay(for: window.date) }
                        .prefix(tolerance.transplantWarmDays)
                        .map(\.minC)
                    let nightRange = nights.isEmpty
                        ? ""
                        : " Nights \(temperature(nights.min() ?? 0))–\(temperature(nights.max() ?? 0))."
                    var detail = "Move \(label) out on \(shortDate(effectiveDate, calendar: cal)) — \(tolerance.transplantWarmDays) warm day\(tolerance.transplantWarmDays == 1 ? "" : "s") in a row from \(shortDate(window.date, calendar: cal)), no freeze for a week.\(nightRange)"
                    if let readyDate, dayGap(from: window.date, to: readyDate, calendar: cal) > 0 {
                        detail += " The weather is ready, but seedlings only reach \(tolerance.minSeedlingAgeDays) days old on \(shortDate(readyDate, calendar: cal)) — hold until then."
                    }
                    if dayGap(from: today, to: effectiveDate, calendar: cal) > 0 {
                        detail += " Keep hardening off until then."
                    }
                    add(GardenReminder(
                        id: GardenReminder.key(.transplantOutside, groupKey(for: plant), effectiveDate, calendar: cal),
                        kind: .transplantOutside,
                        title: "Transplant \(label) outside",
                        detail: detail,
                        date: effectiveDate,
                        crop: label,
                        notifiesOn: effectiveDate,
                        weatherNote: weatherLine(window)
                    ))
                } else if dayGap(from: today, to: target, calendar: cal) <= 21 {
                    notes.append("No warm-enough stretch in the 16-day outlook for \(label) — keep them outside gradually and watch the forecast.")
                }

            case .outdoors:
                let risky = frostRiskDays(in: outlook, tolerance: tolerance, phase: context.phase)
                guard let first = risky.first else { continue }
                var detail = "Lows drop to \(temperature(first.minC)) on \(shortDate(first.date, calendar: cal)); \(variety.name) are \(tolerance.coldLimitCopy)."
                if let zone = plant.zoneName {
                    detail += " Bed: \(zone)."
                }
                detail += tolerance == .hardy
                    ? " Hardy crop — mulch or a cloche is plenty."
                    : " Throw the row cover over the bed or move containers under cover by evening."
                if let lastRisky = risky.last {
                    detail += " \(risky.count) cold nights in the outlook — cover through \(shortDate(lastRisky.date, calendar: cal))."
                }
                add(GardenReminder(
                    id: GardenReminder.key(.frostProtection, groupKey(for: plant), first.date, calendar: cal),
                    kind: .frostProtection,
                    title: "Protect \(label) from frost",
                    detail: detail,
                    date: first.date,
                    crop: label,
                    // Warn the morning of the cold night, not after it.
                    notifiesOn: first.date,
                    weatherNote: "Low \(temperature(first.minC)), high \(temperature(first.maxC))"
                ))
            }
        }

        let sorted = collected.sorted { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date < rhs.date }
            return lhs.crop < rhs.crop
        }
        return ReminderSet(reminders: sorted, notes: notes)
    }

    /// Identity used for dedupe: the crop (variety when known) plus the bed it
    /// lives in, so the same crop in two beds still gets two reminders.
    static func groupKey(for plant: ReminderPlant) -> String {
        let base = plant.variety?.name ?? plant.name
        if let zone = plant.zoneName, !zone.isEmpty {
            return "\(base)|\(zone)"
        }
        return base
    }

    /// "your El Niño-adjusted last frost (Apr 8)" vs "your last frost (Apr 15)"
    /// — with the first-frost twin for fall plantings, quoted from whichever
    /// frost the variety's offsets actually run from.
    private static func frostPhrase(context: ReminderContext, for variety: Variety) -> String {
        let isFall = variety.plantingSeason.anchorsToFirstFrost && context.adjustedFirstFrost != nil
        let name = isFall ? "first frost" : "last frost"
        guard let frost = isFall ? context.adjustedFirstFrost : context.adjustedLastFrost else {
            return "the \(name)"
        }
        let day = shortDate(frost)
        let shift = isFall ? context.phase.firstFrostShiftDays + context.extraShiftDays : context.totalShiftDays
        switch context.phase {
        case .normal:
            return context.extraShiftDays == 0 ? "your \(name) (\(day))" : "your adjusted \(name) (\(day))"
        default:
            let arrow = shift < 0 ? "earlier" : "later"
            return "your \(context.phase.label)-adjusted \(name) (\(day), \(abs(shift)) days \(arrow))"
        }
    }
}

// MARK: - SwiftData adapter

extension ReminderEngine {
    /// Map a plant status onto the stage that decides which reminders apply.
    /// `nil` means "nothing to remind about" (already harvested / dead).
    static func stage(for status: PlantStatus) -> PlantStage? {
        switch status {
        case .germinating, .seedling: return .indoors
        case .planted, .transplanted, .maturing, .harvesting: return .outdoors
        case .harvested, .dead: return nil
        }
    }

    /// Build engine inputs from plant instances + the bundled variety database.
    static func plants(
        from instances: [PlantInstance],
        varieties: [Variety]
    ) -> [ReminderPlant] {
        instances.compactMap { instance in
            guard let stage = stage(for: instance.status) else { return nil }
            let variety = instance.variety
                ?? varieties.first { $0.name.caseInsensitiveCompare(instance.varietyName) == .orderedSame }
            return ReminderPlant(
                id: instance.id,
                name: instance.varietyName.isEmpty ? (variety?.name ?? "Plant") : instance.varietyName,
                variety: variety,
                stage: stage,
                sownDate: stage == .indoors ? instance.plantedDate : nil,
                plantedDate: instance.plantedDate,
                windExposure: instance.zone?.windExposure,
                zoneName: instance.zone?.name,
                quantity: max(1, instance.quantity)
            )
        }
    }

    /// Varieties whose seed packets the user has scanned (the "start seeds" list).
    static func seedVarieties(from records: [SeedRecord]) -> [Variety] {
        var seen = Set<String>()
        return records.compactMap(\.variety).filter { seen.insert($0.name.lowercased()).inserted }
    }
}
