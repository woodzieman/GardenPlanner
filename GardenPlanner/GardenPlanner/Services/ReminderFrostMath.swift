import Foundation

// MARK: - Frost-date math

//
// Which frost a variety's offsets run from, and the sowing / transplant
// dates derived from it — plus the user-facing phrase that quotes the
// (climate-adjusted) frost date. Split out of `ReminderEngine` so the
// timing rules sit with the frost model instead of the reminder rules.
// These are pure functions over `ReminderContext`, unit-tested by
// `ReminderEngineTests` through the `ReminderEngine` namespace.

extension ReminderEngine {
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
        guard variety.sowMethod == .indoorStart,
              let anchor = anchorFrost(for: variety, context: context) else { return nil }
        return context.calendar.date(byAdding: .day, value: variety.transplantOffset, to: anchor)
    }

    /// "your El Niño-adjusted last frost (Apr 8)" vs "your last frost (Apr 15)"
    /// — with the first-frost twin for fall plantings, quoted from whichever
    /// frost the variety's offsets actually run from.
    static func frostPhrase(context: ReminderContext, for variety: Variety) -> String {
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
