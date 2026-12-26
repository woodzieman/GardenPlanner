import Foundation

/// Curated preservation methods for fruit, keyed by the exact
/// common names in `plants.json`. Entries are built by `PreservationRecipe`
/// factories. Merged into the catalog by `PreservationLibrary` (union by
/// technique, so crops keyed in more than one table keep every distinct
/// method from either side).
enum PreservationFruitData {
    static let entries: [String: [PreservationMethod]] = [
        "Strawberries (June-bearing)": [
            PreservationRecipe.freeze(
                "Strawberries (June-bearing)", prep: "Hull and wash; leave whole, halve big ones, or purée.",
                blanchMinutes: nil,
                pack: "Spread on a tray to freeze individually, then bag. That keeps berries from clumping into one block.",
                shelfLife: "8–12 months at 0 °F",
                yieldNote: "About 4 pints frozen from 6 qt",
                season: "Early summer",
                notes: [
                    "Tray-freeze first: berries frozen loose pour individually into a bag and never stick together.",
                    "No blanch and no sugar needed — sugar only affects texture, not safety, in freezing.",
                ]
            ),
            PreservationRecipe.sugarPreserve(
                "Strawberries (June-bearing)", prep: "Mash or chop berries.",
                ratioNote: "Follow a tested jam or jelly ratio — typically 1 pound sugar per pound of berries with commercial pectin. Sugar and acid are both part of the keep.",
                processMinutes: 10,
                yieldNote: "About 6 half-pints from 4 lb of berries",
                season: "Early summer", effort: .moderate,
                notes: ["June-bearing strawberries peak in a two- or three-week window — that's when to can all of it."]
            ),
            PreservationRecipe.dehydrate(
                "Strawberries (June-bearing)", prep: "Hull and slice into 1/4-inch pieces.",
                tempF: 135, hours: "8–12 hours",
                done: "slices are dry and leathery with no cool, moist center",
                yieldNote: "About 1 cup dried from 2 lb fresh",
                season: "Early summer",
                notes: ["Dried strawberry slices keep for months and are better than anything sold in a bag."]
            ),
        ],
        "Black Raspberries": [
            PreservationRecipe.freeze(
                "Black Raspberries", prep: "Handle gently and remove stems and leaves.",
                blanchMinutes: nil,
                pack: "Tray-freeze individually, then bag.",
                shelfLife: "8–12 months at 0 °F",
                season: "Mid-summer",
                notes: ["Black raspberries are on the flabby side once thawed — freeze for jams, sauces, and baking."]
            ),
            PreservationRecipe.sugarPreserve(
                "Black Raspberries", prep: "Crush lightly with sugar and lemon juice.",
                ratioNote: "Raspberry jam needs added lemon or commercial pectin — raspberries are low in natural pectin.",
                processMinutes: 10,
                season: "Mid-summer", effort: .moderate,
                notes: ["Black raspberry jam sets firmer than red and keeps its deep purple color well."]
            ),
        ],
        "Red Raspberries": [
            PreservationRecipe.freeze(
                "Red Raspberries", prep: "Don't wash unless muddy — wet berries mold fast. Remove stems.",
                blanchMinutes: nil,
                pack: "Tray-freeze individually, then bag.",
                shelfLife: "8–12 months at 0 °F",
                season: "Summer",
                notes: ["Wash raspberries only right before use; they absorb water and soften."]
            ),
            PreservationRecipe.dehydrate(
                "Red Raspberries", prep: "Leave whole on a tray.",
                tempF: 135, hours: "10–16 hours",
                done: "berries are dry and crumbly inside",
                season: "Summer",
                notes: ["Whole dried raspberries are tart and good in baked goods and granola."]
            ),
        ],
        "Blackberries": [
            PreservationRecipe.freeze(
                "Blackberries",
                prep: "Pick with the white caps still on — that's the sign of a fully ripe, sweet berry.",
                blanchMinutes: nil,
                pack: "Tray-freeze, then bag.",
                shelfLife: "8–12 months at 0 °F",
                season: "Mid-summer to fall",
                notes: ["Blackberries freeze better than raspberries and hold shape better after thawing."]
            ),
            PreservationRecipe.sugarPreserve(
                "Blackberries", prep: "Simmer berries with sugar and lemon until the seeds soften.",
                ratioNote: "Blackberry jelly sets well on its own; jam usually needs a tested pectin addition.",
                processMinutes: 10,
                season: "Late summer", effort: .moderate,
                notes: [
                    "Blackberry jelly is the classic — strain through jelly bags, never squeeze, or it turns cloudy.",
                ]
            ),
            PreservationRecipe.saveSeed(
                "Blackberries", prep: "Nothing.",
                harvest: "Leave a few berries to go fully black and soft on the cane.",
                drying: "Squeeze out seed and pulp, blend with a little water, float the good seed, dry on a screen.",
                wetSeed: true,
                shelfLife: "2–3 years stored cool and dry",
                season: "Fall",
                notes: [
                    "Blackberry seed is only worth saving if you're growing from seed — clones from root suckers are more reliable.",
                ]
            ),
        ],
        "Blueberries": [
            PreservationRecipe.freeze(
                "Blueberries", prep: "Sort out shriveled or cracked berries; don't wash until use.",
                blanchMinutes: nil,
                pack: "Toss berries in a tablespoon of flour to keep them from clumping, tray-freeze, then bag.",
                shelfLife: "8–12 months at 0 °F",
                season: "Mid-summer",
                notes: [
                    "Freezing blueberries is the single highest-return preservation job on this list — they're expensive to buy and trivial to freeze.",
                ]
            ),
            PreservationRecipe.sugarPreserve(
                "Blueberries", prep: "Mash lightly with sugar and lemon.",
                ratioNote: "Blueberries are high in pectin and acid — they jam easily with a tested sugar ratio.",
                processMinutes: 10,
                season: "Mid-summer", effort: .moderate,
                notes: ["Frozen-then-thawed blueberries release more juice, which makes jam set faster."]
            ),
            PreservationRecipe.dehydrate(
                "Blueberries",
                prep: "Freeze first (24 hours), then thaw and slice, or blanch 30–60 seconds to check skins so they dry.",
                tempF: 135, hours: "12–20 hours",
                done: "berries are hard and dry all the way through when bitten",
                season: "Mid-summer",
                notes: [
                    "Whole blueberries have a waxy skin that resists drying — a quick blanch or freeze-thaw cracks it.",
                ]
            ),
        ],
        "Concord Grapes": [
            PreservationRecipe.sugarPreserve(
                "Concord Grapes", prep: "Crush grapes and cook, then strain through jelly bags for juice.",
                ratioNote: "Concord juice makes excellent jelly and grape juice. For shelf-stable juice, process 10 minutes in a boiling-water bath with 1/4 inch headspace.",
                processMinutes: 10, headspace: "1/4 inch",
                yieldNote: "About 1 cup juice per pound of grapes",
                season: "Late summer",
                effort: .moderate,
                notes: ["Concord seeds are large and the skins are tough — expect a lot of pulp in the press."]
            ),
            PreservationRecipe.freeze(
                "Concord Grapes", prep: "Remove from stems and freeze whole.",
                blanchMinutes: nil,
                pack: "Tray-freeze, then bag.",
                shelfLife: "10–12 months at 0 °F",
                season: "Late summer",
                notes: ["Frozen grapes are a summer snack and thaw into a good sauce for game."]
            ),
            PreservationRecipe.saveSeed(
                "Concord Grapes", prep: "Nothing.",
                harvest: "Only grape seed is worth saving from cuttings or hybrids you've rooted yourself; Concord is usually propagated from hardwood cuttings.",
                drying: "Rinse seed, dry on a screen, and store cool and dry.",
                wetSeed: true,
                shelfLife: "1–2 years",
                season: "Fall",
                notes: ["Grapes from seed almost never come true to the parent — save seed only for breeding."]
            ),
        ],
        "Serviceberry": [
            PreservationRecipe.freeze(
                "Serviceberry", prep: "Pick when dark purple and sweet; winnow out the pulp.",
                blanchMinutes: nil,
                pack: "Tray-freeze, then bag.",
                shelfLife: "8–12 months at 0 °F",
                season: "Early summer",
                notes: ["Serviceberry is one of the few native fruit trees that freezes well and keeps its flavor."]
            ),
            PreservationRecipe.sugarPreserve(
                "Serviceberry", prep: "Cook into a jam or jelly with sugar and lemon.",
                ratioNote: "Serviceberry is high in pectin — it jellies easily with a tested recipe.",
                processMinutes: 10,
                season: "Early summer", effort: .moderate,
                notes: ["Serviceberry jelly has a distinctive almond-vanilla flavor that pairs well with baked goods."]
            ),
            PreservationRecipe.saveSeed(
                "Serviceberry", prep: "Nothing.",
                harvest: "Collect ripe fruit and clean the seed from the pulp.",
                drying: "Dry seed immediately — serviceberry seed loses viability fast if it dries out completely or stores warm.",
                wetSeed: true,
                shelfLife: "Stratify and sow or store moist and cool; viability is short",
                season: "Late summer",
                notes: [
                    "Serviceberry seed has deep dormancy — cold-moist stratification for 3 months is the usual way to break it.",
                ]
            ),
        ],
    ]
}
