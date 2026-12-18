import Foundation
import SwiftData

// MARK: - Common task library
//
// A curated, one-tap catalog of the jobs a garden actually needs. The Tasks
// screen only ever accepted hand-typed titles, so the seasonal work that
// repeats every year — testing pH, hardening off seedlings, curing onions —
// had to be remembered and retyped. `TaskLibrary` is that list, grouped into
// ten categories of five so the picker stays scannable instead of becoming a
// wall of fifty undifferentiated rows.
//
// Templates are plain value types, not SwiftData models: the catalog ships
// with the app and must never collide with (or need a CloudKit migration for)
// the user's own `TaskItem` records. Tapping a template *makes* a TaskItem.

/// One curated task the user can add to their list.
struct TaskTemplate: Identifiable, Hashable {
    /// Stable slug. Never reuse or renumber an id — it is the key the picker
    /// uses to remember what was already added.
    let id: String
    let title: String
    let category: TaskCategory
    /// SF Symbol name shown in the picker row.
    let icon: String
    /// Days from today the task is suggested for. Zero means "now".
    let suggestedOffsetDays: Int
    /// One line of practical how-to. The detail is the value-add over a bare
    /// title, so it stays specific (amounts, temperatures, "why").
    ///
    /// Declared last because it is the longest argument: the 50 catalog
    /// entries below all read `id/title/category/icon/offset/detail`, and a
    /// memberwise init enforces declaration order at every call site.
    let detail: String
}

/// The ten buckets the catalog is organised into.
enum TaskCategory: String, CaseIterable, Identifiable, Hashable {
    case springPrep
    case sowing
    case watering
    case weeding
    case pests
    case pruning
    case harvest
    case endOfSeason
    case equipment
    case planning

    var id: String { rawValue }

    var label: String {
        switch self {
        case .springPrep:   return "Spring Prep"
        case .sowing:       return "Sowing & Transplanting"
        case .watering:     return "Watering & Feeding"
        case .weeding:      return "Weeding & Mulch"
        case .pests:        return "Pests & Disease"
        case .pruning:      return "Pruning & Training"
        case .harvest:      return "Harvest & Storage"
        case .endOfSeason:  return "End of Season"
        case .equipment:    return "Tools & Structures"
        case .planning:     return "Planning & Records"
        }
    }

    var icon: String {
        switch self {
        case .springPrep:   return "leaf.fill"
        case .sowing:       return "seedling.fill"
        case .watering:     return "drop.fill"
        case .weeding:      return "trash"
        case .pests:        return "ladybug.fill"
        case .pruning:      return "scissors"
        case .harvest:      return "basket"
        case .endOfSeason:  return "snowflake"
        case .equipment:    return "wrench"
        case .planning:     return "book.fill"
        }
    }
}

enum TaskLibrary {

    /// The full catalog: 50 tasks, 5 per category, in the order the picker
    /// shows them. Sorted by `suggestedOffsetDays` within each category so
    /// "do this now" surfaces above "do this next month".
    static let all: [TaskTemplate] = [

        // MARK: Spring Prep
        TaskTemplate(id: "test-soil-ph", title: "Test soil pH",
                     category: .springPrep, icon: "testtube.2", suggestedOffsetDays: 0,
                     detail: "A $20 kit or your county extension says whether to add lime or sulfur before planting."),
        TaskTemplate(id: "top-dress-compost", title: "Top-dress beds with compost",
                     category: .springPrep, icon: "leaf.fill", suggestedOffsetDays: 3,
                     detail: "Spread 1–2 in over each bed and scratch it into the top few inches; keep it off crowns."),
        TaskTemplate(id: "sharpen-tools", title: "Sharpen and oil tools",
                     category: .springPrep, icon: "wrench", suggestedOffsetDays: 7,
                     detail: "A sharp blade wounds less and work goes twice as fast. Wipe blades with an oiled rag after."),
        TaskTemplate(id: "start-seeds-indoors", title: "Start seeds under lights",
                     category: .springPrep, icon: "lightbulb", suggestedOffsetDays: 14,
                     detail: "Keep lights 1–2 in above seedlings 14–16 h a day to stop stems stretching leggy."),
        TaskTemplate(id: "divide-perennials", title: "Divide overcrowded perennials",
                     category: .springPrep, icon: "tree.fill", suggestedOffsetDays: 10,
                     detail: "Hostas, daylilies, and mint flower less every year the clump grows. Split every 3–4."),

        // MARK: Sowing & Transplanting
        TaskTemplate(id: "direct-sow-cool-season", title: "Direct-sow cool-season crops",
                     category: .sowing, icon: "leaf", suggestedOffsetDays: 0,
                     detail: "Peas, spinach, carrots, and radishes shrug off light frost — sow as soon as soil is workable."),
        TaskTemplate(id: "harden-off-seedlings", title: "Harden off seedlings",
                     category: .sowing, icon: "sun.max", suggestedOffsetDays: 5,
                     detail: "Five to seven days in partial shade, starting with an hour outside, before they go in the ground."),
        TaskTemplate(id: "transplant-tomatoes-deep", title: "Transplant tomatoes deep",
                     category: .sowing, icon: "drop.fill", suggestedOffsetDays: 2,
                     detail: "Bury the stem up to the seed leaves; roots grow along it and the plant handles drought better."),
        TaskTemplate(id: "thin-seedlings", title: "Thin seedlings to spacing",
                     category: .sowing, icon: "scissors", suggestedOffsetDays: 1,
                     detail: "Snip with scissors instead of pulling so neighbours' roots stay intact. Crowding causes damping-off."),
        TaskTemplate(id: "succession-sow", title: "Succession-sow lettuce and beans",
                     category: .sowing, icon: "calendar", suggestedOffsetDays: 7,
                     detail: "A small pinch every 10–14 days keeps harvests coming instead of one glut and a gap."),

        // MARK: Watering & Feeding
        TaskTemplate(id: "deep-water-less-often", title: "Water deeply, less often",
                     category: .watering, icon: "drop.triangle", suggestedOffsetDays: 0,
                     detail: "One slow soak drives roots deeper than a daily sprinkle. Check 6 in down before watering again."),
        TaskTemplate(id: "walk-drip-lines", title: "Walk the drip lines",
                     category: .watering, icon: "water.waves", suggestedOffsetDays: 7,
                     detail: "Feel for clogged emitters, blown fittings, and dry spots after each run."),
        TaskTemplate(id: "side-dress-heavy-feeders", title: "Side-dress heavy feeders",
                     category: .watering, icon: "leaf.fill", suggestedOffsetDays: 14,
                     detail: "Scratch compost or fish emulsion around tomatoes, corn, and squash once fruit sets."),
        TaskTemplate(id: "refresh-mulch", title: "Refresh mulch to hold moisture",
                     category: .watering, icon: "stack.3d.fill", suggestedOffsetDays: 10,
                     detail: "2–3 in of straw or shredded leaves halves watering; keep it a hand-width off stems."),
        TaskTemplate(id: "water-containers-twice", title: "Water containers twice on hot days",
                     category: .watering, icon: "sun.max.fill", suggestedOffsetDays: 1,
                     detail: "Pots dry out in hours in wind and full sun. Lift the pot to feel weight, not guess."),

        // MARK: Weeding & Mulch
        TaskTemplate(id: "hoe-when-weeds-tiny", title: "Hoe when weeds are tiny",
                     category: .weeding, icon: "trash", suggestedOffsetDays: 0,
                     detail: "Weeds drop more seed in a week than you notice. Shallow hoeing on a warm day is cheapest."),
        TaskTemplate(id: "pull-invasives-early", title: "Pull invasives before they flower",
                     category: .weeding, icon: "exclamationmark.triangle", suggestedOffsetDays: 3,
                     detail: "Garlic mustard, bindweed, and knotweed spread from seed and root fragments. Get them out early."),
        TaskTemplate(id: "hand-weed-after-rain", title: "Hand-weed after rain",
                     category: .weeding, icon: "drop", suggestedOffsetDays: 1,
                     detail: "Moist soil releases whole roots. One weeder, no broken taproots, no regrowth."),
        TaskTemplate(id: "recut-bed-edges", title: "Re-cut bed edges",
                     category: .weeding, icon: "ruler", suggestedOffsetDays: 21,
                     detail: "A clean edge stops grass runners and makes every later task faster."),
        TaskTemplate(id: "top-up-path-mulch", title: "Top up path mulch",
                     category: .weeding, icon: "shippingbox", suggestedOffsetDays: 14,
                     detail: "Wood chips stay walkable and keep mud down; renew the top inch each season."),

        // MARK: Pests & Disease
        TaskTemplate(id: "scout-leaf-undersides", title: "Scout leaf undersides",
                     category: .pests, icon: "magnifyingglass", suggestedOffsetDays: 0,
                     detail: "Aphids, mites, and whitefly hide underneath. Check a handful of plants weekly before they spread."),
        TaskTemplate(id: "treat-aphids", title: "Squash or spray aphids",
                     category: .pests, icon: "ladybug.fill", suggestedOffsetDays: 2,
                     detail: "A hard water jet knocks them off; insecticidal soap on undersides handles the rest. Repeat in 7 days."),
        TaskTemplate(id: "remove-diseased-foliage", title: "Remove diseased foliage",
                     category: .pests, icon: "trash.fill", suggestedOffsetDays: 1,
                     detail: "Cut spotted or moldy leaves, bag them, and bin them — never compost tomato blight."),
        TaskTemplate(id: "rotate-bed-locations", title: "Rotate where crops went",
                     category: .pests, icon: "arrow.triangle.2.circlepath", suggestedOffsetDays: 30,
                     detail: "Moving brassicas, nightshades, and alliums to a new bed starves soil-borne disease."),
        TaskTemplate(id: "set-slug-traps", title: "Set slug and snail traps",
                     category: .pests, icon: "exclamationmark.triangle.fill", suggestedOffsetDays: 5,
                     detail: "Sink shallow dishes of beer or lay damp boards in shady corners and check them at dusk."),

        // MARK: Pruning & Training
        TaskTemplate(id: "pinch-tomato-suckers", title: "Pinch tomato suckers",
                     category: .pruning, icon: "scissors", suggestedOffsetDays: 3,
                     detail: "Snap off the shoot between main stem and branch while it's soft; keeps energy in fruit."),
        TaskTemplate(id: "tie-vines-to-trellis", title: "Tie and train vining crops",
                     category: .pruning, icon: "arrow.up.and.down", suggestedOffsetDays: 7,
                     detail: "Figure-eight loops of twine let the stem thicken without straining or chafing."),
        TaskTemplate(id: "deadhead-flowers", title: "Deadhead spent flowers",
                     category: .pruning, icon: "flower", suggestedOffsetDays: 2,
                     detail: "Cutting faded blooms above the next side bud keeps zinnias, basil, and roses producing for weeks."),
        TaskTemplate(id: "prune-brambles", title: "Prune brambles after fruiting",
                     category: .pruning, icon: "tree", suggestedOffsetDays: 14,
                     detail: "Cut spent floricanes to the ground and tie up 4–6 new primocanes for next year."),
        TaskTemplate(id: "summer-prune-trees", title: "Summer-prune fruit trees",
                     category: .pruning, icon: "tree.fill", suggestedOffsetDays: 21,
                     detail: "Remove water sprouts and crossing limbs while the tree is still growing to open the canopy."),

        // MARK: Harvest & Storage
        TaskTemplate(id: "harvest-before-frost", title: "Harvest tomatoes before frost",
                     category: .harvest, icon: "snowflake", suggestedOffsetDays: 14,
                     detail: "Green tomatoes ripen fine indoors at 65–70 °F. A frost ends the season outright."),
        TaskTemplate(id: "blanch-and-freeze", title: "Blanch and freeze a batch",
                     category: .harvest, icon: "thermometer.medium", suggestedOffsetDays: 5,
                     detail: "Three minutes boiling, then straight into ice water. Freezes flat in single-layer bags."),
        TaskTemplate(id: "pick-herbs-before-bolt", title: "Cut herbs before they bolt",
                     category: .harvest, icon: "leaf", suggestedOffsetDays: 3,
                     detail: "Basil, dill, and cilantro turn bitter in heat. Pinch flower buds and harvest often."),
        TaskTemplate(id: "cure-onions-garlic", title: "Cure onions and garlic",
                     category: .harvest, icon: "wind", suggestedOffsetDays: 21,
                     detail: "Dry in shade with airflow for 2–3 weeks until necks are papery, then braid or box in a cool dark room."),
        TaskTemplate(id: "pack-root-vegetables", title: "Pack root vegetables for storage",
                     category: .harvest, icon: "archivebox", suggestedOffsetDays: 30,
                     detail: "Layer carrots, beets, and squash in damp sand or peat at 32–40 °F; check for soft spots monthly."),

        // MARK: End of Season
        TaskTemplate(id: "pull-spent-annuals", title: "Pull spent annuals",
                     category: .endOfSeason, icon: "trash", suggestedOffsetDays: 14,
                     detail: "Cut vines at the base and get them off beds before disease overwinters in the debris."),
        TaskTemplate(id: "sow-cover-crop", title: "Sow a cover crop on empty beds",
                     category: .endOfSeason, icon: "leaf.fill", suggestedOffsetDays: 21,
                     detail: "Winter rye or hairy vetch stops spring erosion and adds nitrogen you'd otherwise buy."),
        TaskTemplate(id: "clean-and-oil-tools", title: "Clean and oil tools",
                     category: .endOfSeason, icon: "wrench.adjustable", suggestedOffsetDays: 30,
                     detail: "Wire-brush soil off, sharpen edges, wipe with oil, and hang so rubber grips don't kink."),
        TaskTemplate(id: "drain-irrigation", title: "Drain and winterize irrigation",
                     category: .endOfSeason, icon: "drop", suggestedOffsetDays: 28,
                     detail: "Blow out or drain lines before a hard freeze; a cracked emitter in March is a wasted weekend."),
        TaskTemplate(id: "store-tender-bulbs", title: "Lift and store tender bulbs",
                     category: .endOfSeason, icon: "cube.box", suggestedOffsetDays: 35,
                     detail: "Dig dahlias and cannas after a light frost, cure dry, and store vermiculite-pack in a frost-free spot."),

        // MARK: Tools & Structures
        TaskTemplate(id: "repair-row-cover", title: "Repair hoops and row cover",
                     category: .equipment, icon: "shield", suggestedOffsetDays: 21,
                     detail: "Patch tears and bend new hoops in so a spring gust doesn't take the whole frame."),
        TaskTemplate(id: "wash-and-store-pots", title: "Wash and store pots",
                     category: .equipment, icon: "drop.fill", suggestedOffsetDays: 30,
                     detail: "Soak in weak bleach solution so last season's soil-borne disease doesn't start this year's."),
        TaskTemplate(id: "walk-fence-line", title: "Walk the fence line",
                     category: .equipment, icon: "shield.fill", suggestedOffsetDays: 14,
                     detail: "Gaps at the bottom are how rabbits and groundhogs get in. Bury cardboard or hardware cloth."),
        TaskTemplate(id: "tighten-trellises", title: "Tighten trellis and cages",
                     category: .equipment, icon: "hammer", suggestedOffsetDays: 21,
                     detail: "A collapsed cage mid-season costs you branches. Check guy wires before heavy fruit load."),
        TaskTemplate(id: "label-beds-and-rows", title: "Label beds and rows",
                     category: .equipment, icon: "tag", suggestedOffsetDays: 10,
                     detail: "Write what's where before memory fades; a $2 plaque saves a season of guessing."),

        // MARK: Planning & Records
        TaskTemplate(id: "review-last-season", title: "Review last season's notes",
                     category: .planning, icon: "book.fill", suggestedOffsetDays: 0,
                     detail: "Read your journal before you plan. The failures you wrote down are the cheapest fixes available."),
        TaskTemplate(id: "sketch-rotation", title: "Sketch next year's rotation",
                     category: .planning, icon: "square.grid.2x2", suggestedOffsetDays: 30,
                     detail: "Group crops by family and give each bed a different family each year — four beds, four-year cycle."),
        TaskTemplate(id: "order-seeds-early", title: "Order seeds early",
                     category: .planning, icon: "cart", suggestedOffsetDays: 45,
                     detail: "The sold-out listings happen in January. Order the moment next year's plan is settled."),
        TaskTemplate(id: "record-harvest-totals", title: "Record harvest totals",
                     category: .planning, icon: "chart.bar", suggestedOffsetDays: 60,
                     detail: "Log pounds per bed and you'll finally know which varieties paid for the space they took."),
        TaskTemplate(id: "update-labels-and-map", title: "Update plant labels and map",
                     category: .planning, icon: "square.and.pencil", suggestedOffsetDays: 20,
                     detail: "Swap faded labels and mark what moved; next spring's planting goes twice as fast."),
    ]

    // MARK: Queries

    /// Catalog entries for one category, soonest-suggested first.
    static func templates(in category: TaskCategory) -> [TaskTemplate] {
        all
            .filter { $0.category == category }
            .sorted { $0.suggestedOffsetDays < $1.suggestedOffsetDays }
    }

    /// Case-insensitive, whitespace-insensitive search over title, detail, and
    /// category label. An empty query returns the whole catalog.
    ///
    /// Both sides go through `normalize`, so "scout   leaf" (double space, as
    /// people actually type) matches "Scout leaf undersides" — trimming alone
    /// only fixes the ends and left interior runs unmatched.
    static func templates(matching query: String) -> [TaskTemplate] {
        let needle = normalize(query)
        guard !needle.isEmpty else { return all }
        return all.filter { template in
            normalize(template.title).contains(needle)
                || normalize(template.detail).contains(needle)
                || normalize(template.category.label).contains(needle)
        }
    }

    /// Search restricted to one category — what the picker shows when a chip
    /// is selected.
    static func templates(in category: TaskCategory, matching query: String) -> [TaskTemplate] {
        let allowed = Set(templates(matching: query).map(\.id))
        return templates(in: category).filter { allowed.contains($0.id) }
    }

    /// Categories that still have at least one match, in catalog order. The
    /// picker hides empty chips rather than showing dead ends.
    static func categories(withMatchesFor query: String) -> [TaskCategory] {
        TaskCategory.allCases.filter { category in
            !templates(in: category, matching: query).isEmpty
        }
    }

    // MARK: Due dates

    /// The date a template is suggested for, measured from `reference`
    /// (today by default) and normalised to start of day so a task added at
    /// 11 pm still reads as "due tomorrow" rather than 23 hours from now.
    static func suggestedDueDate(for template: TaskTemplate,
                                 from reference: Date = .now,
                                 calendar: Calendar = .current) -> Date {
        let start = calendar.startOfDay(for: reference)
        return calendar.date(byAdding: .day, value: template.suggestedOffsetDays, to: start) ?? start
    }

    /// Short human label for a suggested offset: "Due today", "Due tomorrow",
    /// "Due in 5 days", then an absolute date past a fortnight out.
    static func dueLabel(for template: TaskTemplate,
                         from reference: Date = .now,
                         calendar: Calendar = .current) -> String {
        let days = template.suggestedOffsetDays
        switch days {
        case ..<0:  return "Overdue"
        case 0:     return "Due today"
        case 1:     return "Due tomorrow"
        case 2...14: return "Due in \(days) days"
        default:
            // Interpolation can't span lines in a plain string literal, so the
            // date is formatted first and interpolated second.
            let due = suggestedDueDate(for: template, from: reference, calendar: calendar)
                .formatted(date: .abbreviated, time: .omitted)
            return "Due \(due)"
        }
    }

    // MARK: Turning a template into a task

    /// Build the `TaskItem` a template becomes. `isManual` matches what the
    /// hand-typed "New Task" sheet writes, so library tasks sort and render
    /// identically to the user's own.
    static func makeTask(from template: TaskTemplate, dueDate: Date) -> TaskItem {
        TaskItem(title: template.title, dueDate: dueDate, completed: false, isManual: true)
    }

    /// True when an *incomplete* task already carries this title.
    ///
    /// Comparison is normalised (trimmed, lowercased, whitespace collapsed)
    /// so "Test soil pH" and "test  soil ph" count as the same job. Completed
    /// tasks deliberately don't block a re-add — a job you finished this year
    /// is still worth scheduling for next year.
    static func isDuplicate(title: String, among tasks: [TaskItem]) -> Bool {
        let normalized = normalize(title)
        guard !normalized.isEmpty else { return false }
        return tasks.contains { !$0.completed && normalize($0.title) == normalized }
    }

    /// Collapses case and runs of whitespace so "Test  soil pH" and
    /// "test soil ph" compare equal.
    static func normalize(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }
}
