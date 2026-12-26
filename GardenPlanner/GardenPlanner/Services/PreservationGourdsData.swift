import Foundation

/// Curated preservation methods for gourds (cucurbits), keyed by the exact
/// common names in `plants.json`. Entries are built by `PreservationRecipe`
/// factories. Merged into the catalog by `PreservationLibrary` (union by
/// technique, so crops keyed in more than one table keep every distinct
/// method from either side).
enum PreservationGourdsData {
    static let entries: [String: [PreservationMethod]] = [
        "Cucumbers": [
            PreservationRecipe.pickle(
                "Cucumbers",
                prep: "Slice into spears or chips, or leave small pickles whole. Pack jars with dill, garlic, and pickle spice.",
                brine: "1 cup 5% vinegar to 1 cup water plus 2 tablespoons pickling salt per quart jar — or a 1:1 vinegar-water brine with 1/2 cup salt per gallon for fermented pickles",
                processMinutes: 10,
                yieldNote: "About 4 pints from 10 lb of pickling cucumbers",
                season: "Mid-summer",
                notes: [
                    "Use picking cucumbers, not supermarket slicers — thick skins and seeds turn soft in brine.",
                    "Add a grape or oak leaf per jar: the tannins keep pickles crisp.",
                ]
            ),
            PreservationRecipe.ferment(
                "Cucumbers",
                prep: "Trim the blossom ends off — they carry an enzyme that softens pickles. Pack jars tightly with dill and garlic.",
                saltPercent: 3.5, saltNote: "Mix the salt into cold water and pour over the cucumbers.",
                brine: true, days: "5–7 days at 65–72 °F, then move cold",
                finish: "Once they taste sour enough, cap and refrigerate. Cold stops the ferment and keeps them crisp for months.",
                season: "Mid-summer",
                notes: ["Keep everything under the brine with a weight — floating slices mold."]
            ),
            PreservationRecipe.freeze(
                "Cucumbers", prep: "Peel and slice, if you must freeze them at all.",
                blanchMinutes: nil,
                pack: "Freeze in a single layer, then bag.",
                shelfLife: "Best used within 2 months; expect a soft texture",
                season: "Mid-summer",
                notes: [
                    "Cucumbers are 95% water — freezing destroys the cell walls. Freeze only if you'll cook with them; otherwise pickle.",
                ]
            ),
        ],
        "Pickling Cucumbers": [
            PreservationRecipe.pickle(
                "Pickling Cucumbers",
                prep: "Wash and leave whole or cut into chips. Pack tight in clean jars with dill, garlic, and spice.",
                brine: "1 cup 5% vinegar to 1 cup water plus 2 tablespoons pickling salt per quart jar",
                processMinutes: 10,
                yieldNote: "About 4 pints from 10 lb",
                season: "Mid-summer",
                effort: .moderate,
                notes: ["Pick when under 3 inches for the crispest pickles — larger fruits have seeded, soft centers."]
            ),
            PreservationRecipe.ferment(
                "Pickling Cucumbers", prep: "Trim blossom ends, pack with dill and garlic, and cover with 3.5% brine.",
                saltPercent: 3.5, saltNote: "Dissolved in cold water.",
                brine: true, days: "5–7 days at 65–72 °F",
                finish: "Refrigerate when sour enough; they keep crisp for months cold.",
                season: "Mid-summer",
                notes: ["These are the right cucumber for ferments — thin-skinned and crisp."]
            ),
        ],
        "Summer Squash (Zucchini)": [
            PreservationRecipe.freeze(
                "Summer Squash (Zucchini)",
                prep: "Slice into coins or spears. Grated squash for baking needs no blanching — just shape into 1-cup portions.",
                blanchMinutes: 3,
                pack: "Drain well, pack into bags with the air pressed out, and freeze flat.",
                shelfLife: "8–10 months at 0 °F",
                yieldNote: "About 4 cups sliced per medium zucchini",
                season: "Mid-summer",
                notes: [
                    "Frozen summer squash releases water when it thaws — use it in cooked dishes, breads, and soups, never raw.",
                    "Grated squash freezes beautifully in portioned disks for cornbread and muffins.",
                ]
            ),
            PreservationRecipe.dehydrate(
                "Summer Squash (Zucchini)", prep: "Slice into 1/4-inch rounds or lengthwise strips.",
                tempF: 125, hours: "6–10 hours",
                done: "the slices are brittle and snap rather than bend",
                blanchFirst: "Steam 3 minutes first — it stops the enzymes that would otherwise darken and toughen the dried slices.",
                yieldNote: "About 1 cup dried slices from 4 lb fresh",
                season: "Late summer",
                notes: ["Dried zucchini goes into soups and stews — rehydrate in warm water for 20 minutes."]
            ),
            PreservationRecipe.sugarPreserve(
                "Summer Squash (Zucchini)", prep: "Grate finely and squeeze out excess moisture.",
                ratioNote: "Zucchini bread and candy are sugar preserves: follow a tested recipe's sugar ratio rather than cutting it — sugar is part of the keep.",
                processMinutes: nil,
                season: "Mid-summer",
                notes: [
                    "Freeze baked zucchini bread wrapped well; it keeps a month at room temperature and a year frozen.",
                ]
            ),
        ],
        "Winter Squash (Butternut)": [
            PreservationRecipe.cure(
                "Winter Squash (Butternut)",
                prep: "Leave 2–3 inches of stem on each fruit — a torn stem is an open wound that rots.",
                cureSteps: [
                    "Cure at 80–85 °F with high humidity for 10–14 days before storage. A warm shelf, greenhouse, or even a sunny windowsill works — curing seals field wounds and hardens the rind.",
                    "After curing, brush off the dirt (don't wash) and inspect every fruit.",
                ],
                storageTemp: "50–60 °F", humidity: "50–70%",
                shelfLife: "2–3 months for butternut; up to 6 months for some types",
                yieldNote: "One 8-ft vine typically yields 8–12 fruits",
                season: "Fall",
                notes: [
                    "Check the storage monthly and remove any fruit that softens — one rotting squash spreads to the shelf.",
                    "Cut squash keeps only a few days in the fridge; freeze or cook it instead of storing a cut fruit.",
                ]
            ),
            PreservationRecipe.freeze(
                "Winter Squash (Butternut)", prep: "Roast or steam until tender, then peel and purée or cube.",
                blanchMinutes: nil,
                pack: "Cool, then pack purée into 1-cup portions or cubes into bags. Freeze flat.",
                shelfLife: "10–12 months at 0 °F",
                yieldNote: "About 1 cup purée per medium squash",
                season: "Fall",
                effort: .moderate,
                notes: ["NCHFP lists winter squash as 'cook' rather than blanch — cook it fully, then freeze."]
            ),
            PreservationRecipe.pressureCan(
                "Winter Squash (Butternut)", prep: "Bake or steam, peel, and cube or purée.",
                pack: "Pack hot purée into jars leaving 1 inch of headspace.",
                pintMinutes: 55, quartMinutes: 90,
                season: "Fall", effort: .project,
                notes: [
                    "Cubed raw squash is not an approved canning product — only cooked purée or cubed pumpkin may be pressure-canned, and only with the tested times above.",
                ]
            ),
        ],
        "Acorn Squash": [
            PreservationRecipe.cure(
                "Acorn Squash", prep: "Harvest with 2–3 inches of stem attached.",
                cureSteps: [
                    "Cure 10–14 days at 80–85 °F with good air movement.",
                    "Acorn rind hardens well; check for soft spots weekly in storage.",
                ],
                storageTemp: "50–60 °F", humidity: "50–70%",
                shelfLife: "1–2 months",
                season: "Fall",
                notes: ["Acorn keeps a shorter time than butternut — eat it first."]
            ),
            PreservationRecipe.freeze(
                "Acorn Squash", prep: "Roast halves until tender, scoop, and purée or cube.",
                blanchMinutes: nil,
                pack: "Cool and portion into bags; freeze flat.",
                shelfLife: "10–12 months at 0 °F",
                season: "Fall",
                notes: ["Cook before freezing — raw acorn puree turns watery and bland."]
            ),
        ],
        "Spaghetti Squash": [
            PreservationRecipe.cure(
                "Spaghetti Squash", prep: "Leave the stem on and cure 10–14 days at 80–85 °F.",
                cureSteps: [
                    "The rind should be hard enough to resist a fingernail press before you store it.",
                    "Inspect weekly; remove softening fruit.",
                ],
                storageTemp: "50–60 °F", humidity: "50–70%",
                shelfLife: "2–3 months",
                season: "Fall",
                notes: ["Spaghetti squash stores better than most winter squash when cured properly."]
            ),
            PreservationRecipe.freeze(
                "Spaghetti Squash", prep: "Roast, scrape into strands, and cool.",
                blanchMinutes: nil,
                pack: "Portion into bags, pressing out air.",
                shelfLife: "10–12 months at 0 °F",
                season: "Fall",
                notes: ["Drain well after thawing — frozen strands release water."]
            ),
        ],
        "Pumpkins": [
            PreservationRecipe.cure(
                "Pumpkins",
                prep: "Cut with 3–4 inches of stem — a removed stem tears the rind and shortens storage badly.",
                cureSteps: [
                    "Cure 10–14 days at 80–85 °F with humidity around 80%.",
                    "Wipe (don't wash) and inspect before storage.",
                ],
                storageTemp: "50–55 °F", humidity: "50–70%",
                shelfLife: "2–3 months for small pie pumpkins",
                season: "Fall",
                notes: ["Carving pumpkins are bred to rot — use pie pumpkins if you want one you can eat."]
            ),
            PreservationRecipe.freeze(
                "Pumpkins", prep: "Roast pie pumpkins, peel, and purée.",
                blanchMinutes: nil,
                pack: "Cool and pack into 1-cup portions.",
                shelfLife: "10–12 months at 0 °F",
                yieldNote: "About 1 cup purée per small pumpkin",
                season: "Fall",
                notes: ["NCHFP lists pumpkin as 'cook' rather than blanch — cook fully, then freeze."]
            ),
            PreservationRecipe.pressureCan(
                "Pumpkins", prep: "Bake or steam, peel, and purée. Do not add milk or sugar before canning.",
                pack: "Pack hot purée into pint jars leaving 1 inch of headspace.",
                pintMinutes: 55, quartMinutes: 90,
                season: "Fall", effort: .project,
                notes: [
                    "Plain purée only. Pumpkin with dairy, sugar, or spice can't be pressure-canned safely — freeze it instead.",
                ]
            ),
        ],
        "Melons (Cantaloupe/Honeydew)": [
            PreservationRecipe.coldStore(
                "Melons (Cantaloupe/Honeydew)",
                prep: "Leave whole and unrefrigerated until ripe — aroma and a slight give at the stem end are the ripeness cues.",
                temperature: "50–55 °F for whole uncut melons", humidity: "70–80%",
                shelfLife: "1–2 weeks whole; 3–5 days cut",
                place: "a cool counter until ripe, then the fridge once cut",
                season: "Late summer",
                notes: [
                    "Once cut, melon must be refrigerated and covered — it's a prime listeria environment at room temperature.",
                ]
            ),
            PreservationRecipe.sugarPreserve(
                "Melons (Cantaloupe/Honeydew)", prep: "Cube ripe melon.",
                ratioNote: "Melon jam needs added pectin and lemon — melon is low in both acid and pectin, so follow a tested recipe exactly.",
                processMinutes: nil,
                season: "Late summer",
                effort: .moderate,
                notes: ["Freeze melon cubes for smoothies rather than fresh-keeping it; raw frozen melon turns mushy."]
            ),
            PreservationRecipe.dehydrate(
                "Melons (Cantaloupe/Honeydew)", prep: "Slice into 1/4-inch pieces and blot dry.",
                tempF: 135, hours: "8–12 hours",
                done: "the pieces are dry and leathery with no cool center",
                yieldNote: "About 1 cup dried from 3 lb fresh",
                season: "Late summer",
                notes: ["Dried melon keeps its sweetness and makes a good snack on its own."]
            ),
        ],
        "Watermelons": [
            PreservationRecipe.coldStore(
                "Watermelons", prep: "Leave whole until used.",
                temperature: "50–60 °F", humidity: "75–85%",
                shelfLife: "10–14 days whole; 3–5 days cut and covered",
                place: "a cool, shaded spot, then the fridge once cut",
                season: "Mid-summer",
                notes: ["Cut watermelon must be refrigerated and eaten within a few days."]
            ),
            PreservationRecipe.sugarPreserve(
                "Watermelons",
                prep: "Cook watermelon flesh down with sugar and lemon into a molasses-like syrup or a jam.",
                ratioNote: "Watermelon rind candied and watermelon 'mock honey' are both tested preserves — follow a recipe's sugar ratio, since sugar is the preservative here.",
                processMinutes: nil,
                season: "Late summer",
                effort: .project,
                notes: ["Candied rind is the classic use for the part everyone throws away."]
            ),
            PreservationRecipe.dehydrate(
                "Watermelons", prep: "Slice thin and blot very dry — watermelon is mostly water and takes a long time.",
                tempF: 135, hours: "10–16 hours",
                done: "the slices are dry, leathery, and candy-sweet",
                season: "Late summer",
                notes: ["Dried watermelon tastes like candy; it's one of the best things to dehydrate from this list."]
            ),
        ],
    ]
}
