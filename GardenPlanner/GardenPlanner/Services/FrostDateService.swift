import Foundation

/// Calculates frost dates and planting windows.
/// Uses USDA Zone lookup + NWS frost data or manual overrides.
///
/// Dates are never stored — always computed from:
/// Profile (USDA zone, location) + Variety (daysToMature, sowOffset)

enum FrostDateService {
    private static var calendar: Calendar { Calendar.current }

    /// Current year, or next year if the seasonal window for this year has already passed.
    private static func springYear() -> Int { springYear(now: Date()) }
    private static func springYear(now: Date) -> Int {
        let cal = calendar
        let thisYear = cal.component(.year, from: now)
        // If we're past mid-fall, plan for next spring.
        let seasonEnd = cal.date(from: DateComponents(year: thisYear, month: 10, day: 15)) ?? cal.startOfDay(for: now)
        return now > seasonEnd ? thisYear + 1 : thisYear
    }

    private static func fallYear() -> Int { fallYear(now: Date()) }
    private static func fallYear(now: Date) -> Int {
        let cal = calendar
        let thisYear = cal.component(.year, from: now)
        // Fall window closes around January 1 — if we're before mid-March, use last fall.
        let seasonEnd = cal.date(from: DateComponents(year: thisYear, month: 3, day: 15)) ?? cal.startOfDay(for: now)
        return now < seasonEnd ? thisYear - 1 : thisYear
    }

    // MARK: USDA zone parsing

    /// The zones this approximation covers. Outside 3...10 there is no
    /// meaningful frost estimate here — the linear model was fitted to the
    /// contiguous-USDA range.
    static let supportedZoneRange = 3 ... 10

    /// Fallback when a zone string can't be parsed. Zone 5 is the middle of the
    /// supported range, so an unparseable value degrades to "roughly average"
    /// rather than to an edge zone.
    static let defaultZone = 5

    /// Parse a USDA zone string into a clamped zone number.
    ///
    /// The field is free text, and `Int(zone) ?? 5` handled the inputs badly:
    /// `"5b"` worked only by luck (nil → 5), `"99"` produced a first frost in
    /// 2029 and a last frost in 2022, and `"abc"` silently became zone 5 with
    /// no feedback. This takes the leading zone number — so half-zones like
    /// `"5b"` and `"8a"` still resolve to their integer zone — and clamps to
    /// the supported range, returning nil only when there is no digit at all.
    ///
    /// - Returns: the parsed zone, clamped into `supportedZoneRange`; nil when
    ///   the string contains no leading digit.
    static func parseZone(_ raw: String) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let firstDigit = trimmed.firstIndex(where: { $0.isNumber }) else { return nil }
        // Take the whole run of digits, so "10" doesn't parse as "1".
        let digits = trimmed[firstDigit...].prefix(while: { $0.isNumber })
        guard let zone = Int(digits) else { return nil }
        return min(max(zone, supportedZoneRange.lowerBound), supportedZoneRange.upperBound)
    }

    /// The zone to use for frost maths: the parsed value, or `defaultZone`.
    static func effectiveZone(_ raw: String) -> Int {
        parseZone(raw) ?? defaultZone
    }

    /// Get the last spring frost date for a USDA zone.
    ///
    /// Linear approximation of USDA median last frost: zone 3 anchors at
    /// May 15 and each zone warmer pulls it 14 days earlier. The values the
    /// formula actually produces (not the ones an earlier comment claimed):
    ///
    /// | Zone | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 |
    /// |------|---|---|---|---|---|---|---|---|
    /// | Last spring frost | May 15 | May 1 | Apr 17 | Apr 3 | Mar 20 | Mar 6 | Feb 20 | Feb 6 |
    ///
    /// `FrostDateServiceZoneTableTests` pins this table to the formula, so the
    /// comment and the math can no longer drift apart (audit N3).
    static func lastSpringFrostDate(for zone: String) -> Date? {
        let zoneNum = effectiveZone(zone)
        let baseDate = Calendar.current.date(from: DateComponents(year: springYear(), month: 5, day: 15)) ?? Calendar
            .current.startOfDay(for: Date())
        let daysOffset = -(zoneNum - 3) * 14 // ~2 weeks per zone

        return Calendar.current.date(byAdding: .day, value: daysOffset, to: baseDate) ?? baseDate
    }

    /// Get the first fall frost date for a USDA zone.
    ///
    /// Linear approximation of USDA median first frost: zone 3 anchors at
    /// Sep 15 and each zone warmer pushes it 14 days later. Values the formula
    /// actually produces:
    ///
    /// | Zone | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 |
    /// |------|---|---|---|---|---|---|---|---|
    /// | First fall frost | Sep 15 | Sep 29 | Oct 13 | Oct 27 | Nov 10 | Nov 24 | Dec 8 | Dec 22 |
    static func firstFallFrostDate(for zone: String) -> Date? {
        let zoneNum = effectiveZone(zone)
        let baseDate = Calendar.current.date(from: DateComponents(year: fallYear(), month: 9, day: 15)) ?? Calendar
            .current.startOfDay(for: Date())
        let daysOffset = (zoneNum - 3) * 14 // ~2 weeks per zone

        return Calendar.current.date(byAdding: .day, value: daysOffset, to: baseDate) ?? baseDate
    }

    /// Build a planting window for a variety, given a garden's profile.
    /// Custom frost date strings are honored; USDA-zone averages are the fallback.
    /// (Actual sow/transplant/harvest dates are computed by the `PlantingWindow` extension.)
    static func plantingWindow(
        for variety: Variety,
        usdaZone: String,
        lastFrost: String? = nil,
        firstFrost: String? = nil,
        zoneType: SurfaceZoneType = .gardenBed
    ) -> PlantingWindow {
        PlantingWindow(
            variety: variety,
            usdaZone: usdaZone,
            lastFrostDate: lastFrost,
            firstFrostDate: firstFrost,
            lightLevel: 50,
            zoneType: zoneType
        )
    }

    /// Parse a frost date string (e.g. "Apr 15") into a Date.
    static func parseFrostDate(_ str: String, calendar: Calendar) -> Date? {
        let parts = str.split(separator: " ")
        guard parts.count >= 2 else { return nil }
        // Accept "Apr 15", "15 Apr", "sept 15", and full month names —
        // the field is free text, so order and case shouldn't matter.
        let monthStr: String
        let dayStr: String
        if Int(parts[0]) != nil {
            dayStr = String(parts[0]); monthStr = String(parts[1])
        } else {
            monthStr = String(parts[0]); dayStr = String(parts[1])
        }
        let months: [String: Int] = [
            "jan": 1, "feb": 2, "mar": 3, "apr": 4,
            "may": 5, "jun": 6, "jul": 7, "aug": 8,
            "sep": 9, "sept": 9, "oct": 10, "nov": 11, "dec": 12,
            "january": 1, "february": 2, "march": 3, "april": 4,
            "june": 6, "july": 7, "august": 8, "september": 9,
            "october": 10, "november": 11, "december": 12,
        ]
        guard let month = months[monthStr.lowercased()], let day = Int(dayStr), (1 ... 31).contains(day) else {
            return nil
        }

        // Pick the season this year if it hasn't passed yet, otherwise next season.
        let thisYear = calendar.component(.year, from: Date())
        var date = calendar.date(from: DateComponents(year: thisYear, month: month, day: day)) ?? calendar
            .startOfDay(for: Date())
        if date < Date() {
            date = calendar.date(byAdding: .year, value: 1, to: date) ?? date
        }
        return date
    }
}

// MARK: - Calendar Computation (for PlantingCalendarView)

extension PlantingWindow {
    private var calendar: Calendar { Calendar.current }

    /// Effective last spring frost: the user's custom date (rolling forward
    /// to next season if already past), else the USDA-zone approximation.
    var lastFrost: Date? {
        FrostDateService.parseFrostDate(lastFrostDate ?? "", calendar: calendar)
            ?? FrostDateService.lastSpringFrostDate(for: usdaZone)
    }

    /// Effective first fall frost: the user's custom date, else the USDA-zone approximation.
    var firstFrost: Date? {
        FrostDateService.parseFrostDate(firstFrostDate ?? "", calendar: calendar)
            ?? FrostDateService.firstFallFrostDate(for: usdaZone)
    }

    /// The frost date this variety's offsets are measured from (v2.2.0):
    /// the first fall frost for fall plantings — garlic, spring bulbs — the
    /// last spring frost for everything else. Falls back to the last frost
    /// when no first-frost date is configured, so a fall crop degrades to
    /// spring timing instead of disappearing.
    var anchorFrost: Date? {
        variety.plantingSeason.anchorsToFirstFrost ? (firstFrost ?? lastFrost) : lastFrost
    }

    /// Sow date. Indoor-start crops are sown `sowOffset` days before the anchor
    /// frost, inside; outdoor crops are placed in the ground `directSowBuffer`
    /// days relative to it (hardy crops before, tender crops at/after). The
    /// anchor is the first fall frost for fall plantings.
    var sowDate: Date? {
        guard let anchor = anchorFrost else { return nil }
        if variety.sowMethod == .indoorStart {
            return calendar.date(byAdding: .day, value: -variety.sowOffset, to: anchor)
        }
        return calendar.date(byAdding: .day, value: variety.directSowBuffer, to: anchor)
    }

    /// Transplant date: `transplantOffset` days relative to the anchor frost —
    /// signed, so positive is *after* it (tomatoes, peppers, eggplant) and
    /// negative is before (brassica transplants). Nil for outdoor crops.
    var transplantDate: Date? {
        guard variety.sowMethod == .indoorStart else { return nil }
        guard let anchor = anchorFrost else { return nil }
        return calendar.date(byAdding: .day, value: variety.transplantOffset, to: anchor)
    }

    /// For direct-sow and plant-material crops, the date they go straight
    /// into the ground.
    var directSowDate: Date? {
        guard variety.sowMethod.isOutdoor, let anchor = anchorFrost else { return nil }
        return calendar.date(byAdding: .day, value: variety.directSowBuffer, to: anchor)
    }

    /// Label for the sow step in the timeline (Start indoors / Sow outside).
    var sowStepLabel: String { variety.sowMethod.label }

    /// Harvest date: days-to-maturity after sowing.
    var harvestDate: Date? {
        guard let sowDate else { return nil }
        return calendar.date(byAdding: .day, value: variety.daysToMature, to: sowDate)
    }

    var sowDateString: String {
        sowDate.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "—"
    }

    var transplantDateString: String {
        transplantDate.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "—"
    }

    var harvestDateString: String {
        harvestDate.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "—"
    }
}
