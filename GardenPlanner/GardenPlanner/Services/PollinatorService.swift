import Foundation

/// Pollinator & wildlife mode (idea #7 from the 2026-12-16 brainstorm).
///
/// A curated, offline table mapping the bundled plant database's common names
/// to pollinator value, caterpillar-host status, and bloom months. No server,
/// no account — ships in-app like plants.json. Unknown plants fall back to a
/// category heuristic for the "pollinator-friendly" filter; the bloom chart
/// only uses curated data so it never invents months.
struct PollinatorInfo {
    /// 1 = visitable, 2 = good, 3 = pollinator magnet.
    let value: Int
    /// Caterpillar host plant (monarch, swallowtails, etc.).
    let hostPlant: Bool
    /// Months (1...12) this plant typically blooms in the northern temperate zone.
    let bloomMonths: [Int]
    let note: String?
}

enum PollinatorService {
    // MARK: - Curated table (keys match plants.json names)

    static let curated: [String: PollinatorInfo] = [
        // Magnets
        "Bee Balm": .init(value: 3, hostPlant: false, bloomMonths: [6, 7, 8, 9], note: "Monarch & bumblebee magnet"),
        "Borage": .init(
            value: 3,
            hostPlant: false,
            bloomMonths: [6, 7, 8, 9],
            note: "Continuous blooms — self-sows freely"
        ),
        "Lavender": .init(
            value: 3,
            hostPlant: false,
            bloomMonths: [6, 7, 8],
            note: "Full sun; prune right after flowering"
        ),
        "Butterfly Weed": .init(value: 3, hostPlant: true, bloomMonths: [6, 7, 8], note: "Monarch caterpillar host"),
        "Milkweed": .init(value: 3, hostPlant: true, bloomMonths: [6, 7], note: "The monarch's host plant — essential"),
        "Coneflowers (Echinacea)": .init(
            value: 3,
            hostPlant: false,
            bloomMonths: [7, 8, 9],
            note: "Leave seed heads for goldfinches"
        ),
        "Sweet Alyssum": .init(
            value: 3,
            hostPlant: false,
            bloomMonths: [5, 6, 7, 8, 9],
            note: "Hoverfly magnet — interplant with beds"
        ),
        "Liatris": .init(
            value: 3,
            hostPlant: false,
            bloomMonths: [7, 8],
            note: "Blooms top-down; excellent cut flower"
        ),
        "Goldenrod": .init(
            value: 3,
            hostPlant: false,
            bloomMonths: [8, 9, 10],
            note: "Late nectar — hay fever comes from ragweed, not this"
        ),
        "Ironweed": .init(value: 3, hostPlant: false, bloomMonths: [8, 9, 10], note: "Late-season nectar powerhouse"),
        "Verbena (Perennial)": .init(
            value: 3,
            hostPlant: false,
            bloomMonths: [6, 7, 8, 9],
            note: "Flat plates serve small bees too"
        ),
        "Sedums": .init(
            value: 3,
            hostPlant: false,
            bloomMonths: [8, 9, 10],
            note: "Fall nectar when little else blooms"
        ),
        "Yarrow": .init(
            value: 3,
            hostPlant: false,
            bloomMonths: [6, 7, 8, 9],
            note: "Native forms support even more species"
        ),
        // Good
        "Coreopsis": .init(value: 2, hostPlant: false, bloomMonths: [6, 7, 8, 9], note: nil),
        "Cosmos": .init(
            value: 2,
            hostPlant: false,
            bloomMonths: [7, 8, 9, 10],
            note: "Cut-and-come-again feeds you and bees"
        ),
        "Zinnias": .init(value: 2, hostPlant: false, bloomMonths: [7, 8, 9], note: "Single-flower forms beat doubles"),
        "Sunflowers": .init(
            value: 2,
            hostPlant: false,
            bloomMonths: [7, 8, 9],
            note: "Leave late heads for seed-eating birds"
        ),
        "Calendula": .init(
            value: 2,
            hostPlant: false,
            bloomMonths: [4, 5, 6, 7, 8, 9, 10],
            note: "Petals are edible in salads"
        ),
        "Garden Phlox": .init(value: 2, hostPlant: false, bloomMonths: [7, 8, 9], note: nil),
        "Morning Glories": .init(
            value: 2,
            hostPlant: false,
            bloomMonths: [7, 8, 9],
            note: "Morning nectar cups refill after rain"
        ),
        "Four O'Clocks": .init(
            value: 2,
            hostPlant: false,
            bloomMonths: [7, 8, 9, 10],
            note: "Evening bloom — favors moths"
        ),
        "Lobelia": .init(value: 2, hostPlant: false, bloomMonths: [7, 8, 9], note: "Hummingbird & bee favorite"),
        "Love-in-a-Mist": .init(value: 2, hostPlant: false, bloomMonths: [5, 6, 7], note: nil),
        "Statice": .init(value: 2, hostPlant: false, bloomMonths: [7, 8, 9], note: "Dries well for arrangements"),
        "Strawflowers": .init(value: 2, hostPlant: false, bloomMonths: [7, 8], note: "Everlasting — harvest paper-dry"),
        "Snow-in-Summer": .init(value: 2, hostPlant: false, bloomMonths: [5, 6], note: "Bee mats of silver foliage"),
        "Cornflowers": .init(value: 2, hostPlant: false, bloomMonths: [6, 7, 8, 9], note: nil),
        "Bachelor's Buttons": .init(value: 2, hostPlant: false, bloomMonths: [6, 7, 8], note: nil),
        "Ox-Eye Daisy": .init(value: 2, hostPlant: false, bloomMonths: [5, 6, 7, 8, 9], note: nil),
        "Dahlias": .init(
            value: 2,
            hostPlant: false,
            bloomMonths: [8, 9, 10],
            note: "Single-flower forms feed pollinators best"
        ),
        "Hollyhocks": .init(value: 2, hostPlant: false, bloomMonths: [7, 8, 9], note: nil),
        "Hyacinths": .init(
            value: 2,
            hostPlant: false,
            bloomMonths: [3, 4, 5],
            note: "Early nectar after a bare winter"
        ),
        "Bougainvillea": .init(value: 2, hostPlant: false, bloomMonths: [5, 6, 7, 8, 9], note: nil),
        "Saffron Crocus": .init(value: 2, hostPlant: false, bloomMonths: [9, 10], note: "Fall crocus pollen"),
        "Clematis": .init(value: 2, hostPlant: false, bloomMonths: [6, 7, 8, 9], note: "Give it something to climb"),
        "California Poppy": .init(
            value: 2,
            hostPlant: false,
            bloomMonths: [3, 4, 5],
            note: "Spring nectar for emerging bees"
        ),
        "Salsify": .init(
            value: 2,
            hostPlant: false,
            bloomMonths: [6, 7, 8],
            note: "Bee favorite; blooms close by afternoon"
        ),
        "Fennel": .init(
            value: 2,
            hostPlant: true,
            bloomMonths: [6, 7, 8],
            note: "Swallowtail caterpillar host — let one bolt"
        ),
        "Onions": .init(
            value: 2,
            hostPlant: false,
            bloomMonths: [6, 7],
            note: "Let flowering bulbs stand for umbel nectar"
        ),
        "Garlic": .init(value: 2, hostPlant: false, bloomMonths: [6, 7], note: nil),
        "Leeks": .init(value: 2, hostPlant: false, bloomMonths: [7, 8], note: nil),
        "Okra": .init(value: 2, hostPlant: false, bloomMonths: [7, 8, 9], note: "Hibiscus-like blooms"),
        // Visitable / modest
        "Marigolds": .init(
            value: 1,
            hostPlant: false,
            bloomMonths: [6, 7, 8, 9],
            note: "Mainly a pest deterrent; still visited"
        ),
        "Petunias": .init(value: 1, hostPlant: false, bloomMonths: [5, 6, 7, 8, 9, 10], note: nil),
        "Pansies / Violas": .init(
            value: 1,
            hostPlant: false,
            bloomMonths: [3, 4, 5, 6],
            note: "Cool-weather nectar for early queens"
        ),
        "Snapdragons": .init(value: 1, hostPlant: false, bloomMonths: [4, 5, 6], note: nil),
        "Larkspur": .init(value: 1, hostPlant: false, bloomMonths: [5, 6, 7], note: nil),
        "Columbine": .init(value: 1, hostPlant: false, bloomMonths: [4, 5, 6], note: "Suits long-tongued bumblebees"),
        "Bleeding Heart": .init(value: 1, hostPlant: false, bloomMonths: [4, 5], note: nil),
        "Irises": .init(value: 1, hostPlant: false, bloomMonths: [4, 5], note: nil),
        "Peonies": .init(value: 1, hostPlant: false, bloomMonths: [5, 6], note: "Bees work blooms before petals drop"),
        "Daffodils": .init(
            value: 1,
            hostPlant: false,
            bloomMonths: [3, 4, 5],
            note: "Early pollen; let foliage die back naturally"
        ),
        "Tulips": .init(
            value: 1,
            hostPlant: false,
            bloomMonths: [3, 4, 5],
            note: "Single-flower forms have more nectar than doubles"
        ),
        "Lilacs": .init(value: 1, hostPlant: false, bloomMonths: [4, 5], note: nil),
        "Snowdrops": .init(value: 1, hostPlant: false, bloomMonths: [2, 3], note: "First pollen of the year"),
        "Impatiens": .init(value: 1, hostPlant: false, bloomMonths: [6, 7, 8, 9], note: nil),
        "Roses": .init(
            value: 1,
            hostPlant: false,
            bloomMonths: [6, 7, 8, 9],
            note: "Single-flower forms; pollen feeds bees"
        ),
        "Daylilies": .init(value: 1, hostPlant: false, bloomMonths: [6, 7, 8], note: nil),
        "Lilies": .init(value: 1, hostPlant: false, bloomMonths: [7, 8], note: nil),
        "Corydalis": .init(value: 1, hostPlant: false, bloomMonths: [4, 5, 6], note: nil),
        "Dusty Miller": .init(value: 1, hostPlant: false, bloomMonths: [6, 7], note: "Bee-covered silver foliage"),
        "Amaranth (Ornamental type)": .init(value: 1, hostPlant: false, bloomMonths: [8, 9], note: nil),
        "Balsam": .init(value: 1, hostPlant: false, bloomMonths: [7, 8, 9], note: nil),
        "Vinca (Periwinkle)": .init(value: 1, hostPlant: false, bloomMonths: [5, 6, 7, 8, 9], note: nil),
        "Begonias": .init(value: 1, hostPlant: false, bloomMonths: [6, 7, 8, 9], note: "Male flowers carry the pollen"),
        "Nasturtiums": .init(
            value: 1,
            hostPlant: false,
            bloomMonths: [6, 7, 8, 9],
            note: "Also an aphid trap crop; petals edible"
        ),
        "Sweet Peas": .init(value: 1, hostPlant: false, bloomMonths: [5, 6, 7], note: nil),
        "Coral Bells (Heuchera)": .init(value: 1, hostPlant: false, bloomMonths: [5, 6], note: nil),
        "Lily of the Valley": .init(
            value: 1,
            hostPlant: false,
            bloomMonths: [5],
            note: "Toxic — keep away from edibles"
        ),
        "Asparagus": .init(
            value: 1,
            hostPlant: false,
            bloomMonths: [5, 6],
            note: "Plumes filter pollen; beetles board"
        ),
        "Carrots": .init(value: 1, hostPlant: true, bloomMonths: [7, 8], note: "Umbel host if allowed to bolt"),
        "Parsnips": .init(value: 1, hostPlant: true, bloomMonths: [7, 8], note: nil),
        "Chicory (Endive/Escarole)": .init(
            value: 1,
            hostPlant: false,
            bloomMonths: [6, 7, 8],
            note: "Blue comet flowers, bee favorite"
        ),
        "Tomatoes": .init(
            value: 1,
            hostPlant: false,
            bloomMonths: [6, 7, 8],
            note: "Bumblebees buzz-pollinate the flowers"
        ),
        "Peppers (Bell/Chili)": .init(value: 1, hostPlant: false, bloomMonths: [6, 7, 8], note: nil),
        "Cucumbers": .init(
            value: 1,
            hostPlant: false,
            bloomMonths: [6, 7, 8],
            note: "Bees must reach male flowers — don't spray"
        ),
        "Summer Squash (Zucchini)": .init(
            value: 1,
            hostPlant: false,
            bloomMonths: [6, 7, 8],
            note: "Hand-pollinate if bees are scarce"
        ),
        "Melons (Cantaloupe/Honeydew)": .init(value: 1, hostPlant: false, bloomMonths: [6, 7, 8], note: nil),
        "Watermelons": .init(value: 1, hostPlant: false, bloomMonths: [6, 7, 8], note: nil),
    ]

    // MARK: - API

    static func info(for plantName: String) -> PollinatorInfo? {
        curated[plantName]
    }

    /// Friendly = curated value ≥ 1, or (fallback) a flower/herb category.
    static func isPollinatorFriendly(_ variety: Variety) -> Bool {
        if let info = curated[variety.name] { return info.value >= 1 }
        return variety.category == .flower || variety.category == .herb
    }

    static func friendlyVarieties(_ varieties: [Variety]) -> [Variety] {
        varieties.filter { isPollinatorFriendly($0) }
    }

    /// month (1...12) → varieties curated to bloom that month.
    static func monthlyBloom(_ varieties: [Variety]) -> [Int: [Variety]] {
        var chart: [Int: [Variety]] = Dictionary(uniqueKeysWithValues: (1 ... 12).map { ($0, []) })
        for variety in varieties {
            guard let info = curated[variety.name] else { continue }
            for month in info.bloomMonths where chart[month] != nil {
                chart[month]?.append(variety)
            }
        }
        return chart
    }

    /// "Jun–Sep" style compression of a bloom-month list.
    static func bloomRangeText(_ months: [Int]) -> String {
        let sorted = months.sorted()
        guard let first = sorted.first else { return "—" }
        let names = ["", "Jan", "Feb", "Mar", "Apr", "May", "Jun",
                     "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

        // Compress consecutive runs: [6,7,8,9] → "Jun–Sep", [3,4,9] → "Mar–Apr, Sep".
        var runs: [(start: Int, end: Int)] = []
        var runStart = first
        var runEnd = first
        for month in sorted.dropFirst() {
            if month == runEnd + 1 {
                runEnd = month
            } else {
                runs.append((runStart, runEnd))
                runStart = month
                runEnd = month
            }
        }
        runs.append((runStart, runEnd))

        return runs.map { run in
            guard run.start != run.end else { return names[run.start] }
            return "\(names[run.start])–\(names[run.end])"
        }.joined(separator: ", ")
    }
}
