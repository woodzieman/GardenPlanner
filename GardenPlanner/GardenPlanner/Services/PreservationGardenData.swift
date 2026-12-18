import Foundation

/// Preservation guidance for the remaining food families: gourds, legumes,
/// leafy greens, herbs, fruit, and the fresh-market vegetables. Merged with
/// `PreservationLibraryData` (nightshades, brassicas, roots, alliums) and
/// `PreservationFlowerData` by `PreservationLibrary`.
enum PreservationGardenData {
    static let curated: [String: [PreservationMethod]] = [
        // MARK: - Gourds (cucurbits)
        "Cucumbers": [
            PreservationRecipe.pickle(
                "Cucumbers", prep: "Slice into spears or chips, or leave small pickles whole. Pack jars with dill, garlic, and pickle spice.",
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
                "Cucumbers", prep: "Trim the blossom ends off — they carry an enzyme that softens pickles. Pack jars tightly with dill and garlic.",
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
                notes: ["Cucumbers are 95% water — freezing destroys the cell walls. Freeze only if you'll cook with them; otherwise pickle."]
            ),
        ],
        "Pickling Cucumbers": [
            PreservationRecipe.pickle(
                "Pickling Cucumbers", prep: "Wash and leave whole or cut into chips. Pack tight in clean jars with dill, garlic, and spice.",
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
                "Summer Squash (Zucchini)", prep: "Slice into coins or spears. Grated squash for baking needs no blanching — just shape into 1-cup portions.",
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
                notes: ["Freeze baked zucchini bread wrapped well; it keeps a month at room temperature and a year frozen."]
            ),
        ],
        "Winter Squash (Butternut)": [
            PreservationRecipe.cure(
                "Winter Squash (Butternut)", prep: "Leave 2–3 inches of stem on each fruit — a torn stem is an open wound that rots.",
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
                notes: ["Cubed raw squash is not an approved canning product — only cooked purée or cubed pumpkin may be pressure-canned, and only with the tested times above."]
            ),
        ],
        "Acorn Squash": [
            PreservationRecipe.cure(
                "Acorn Squash", prep: "Harvest with 2–3 inches of stem attached.",
                cureSteps: ["Cure 10–14 days at 80–85 °F with good air movement.", "Acorn rind hardens well; check for soft spots weekly in storage."],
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
                cureSteps: ["The rind should be hard enough to resist a fingernail press before you store it.", "Inspect weekly; remove softening fruit."],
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
                "Pumpkins", prep: "Cut with 3–4 inches of stem — a removed stem tears the rind and shortens storage badly.",
                cureSteps: ["Cure 10–14 days at 80–85 °F with humidity around 80%.", "Wipe (don't wash) and inspect before storage."],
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
                notes: ["Plain purée only. Pumpkin with dairy, sugar, or spice can't be pressure-canned safely — freeze it instead."]
            ),
        ],
        "Melons (Cantaloupe/Honeydew)": [
            PreservationRecipe.coldStore(
                "Melons (Cantaloupe/Honeydew)", prep: "Leave whole and unrefrigerated until ripe — aroma and a slight give at the stem end are the ripeness cues.",
                temperature: "50–55 °F for whole uncut melons", humidity: "70–80%",
                shelfLife: "1–2 weeks whole; 3–5 days cut",
                place: "a cool counter until ripe, then the fridge once cut",
                season: "Late summer",
                notes: ["Once cut, melon must be refrigerated and covered — it's a prime listeria environment at room temperature."]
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
                "Watermelons", prep: "Cook watermelon flesh down with sugar and lemon into a molasses-like syrup or a jam.",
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

        // MARK: - Legumes
        "Green Beans (Bush)": [
            PreservationRecipe.freeze(
                "Green Beans (Bush)", prep: "Trim and cut to the length you cook with, or leave whole.",
                blanchMinutes: 3,
                pack: "Chill, drain, and bag. About 1 pound per bag is a good family portion.",
                yieldNote: "About 8 pints canned, or 8–10 bags frozen, from 10 lb",
                season: "Mid-summer",
                notes: ["Frozen green beans are the single most reliable freezer crop — blanch 3 minutes and they're perfect for months."]
            ),
            PreservationRecipe.pressureCan(
                "Green Beans (Bush)", prep: "Wash and trim. Pack raw into hot jars, or cover with boiling water and process as hot pack.",
                pack: "Fill pint jars with beans, then cover with boiling water leaving 1 inch of headspace.",
                pintMinutes: 20, quartMinutes: 25,
                yieldNote: "About 8 pints from 10 lb",
                season: "Mid-summer", effort: .project,
                notes: [
                    "Beans must be pressure-canned — a water bath is not safe for them at any altitude.",
                    "Add 1/2 teaspoon salt per jar if you like, though salt is optional in canning.",
                ]
            ),
            PreservationRecipe.dehydrate(
                "Green Beans (Bush)", prep: "Trim and cut, or leave whole.",
                tempF: 125, hours: "8–12 hours",
                done: "the beans are brittle enough to snap",
                blanchFirst: "Blanch 3 minutes first; dried beans that skipped blanching darken and rehydrate slowly.",
                yieldNote: "About 1 cup dried from 2 lb fresh",
                season: "Mid-summer",
                notes: ["Rehydrate dried beans in warm water 30–60 minutes before cooking."]
            ),
        ],
        "Green Beans (Pole)": [
            PreservationRecipe.freeze(
                "Green Beans (Pole)", prep: "Trim and cut. Pole beans get thick early — slice those thinner so they blanch evenly.",
                blanchMinutes: 3,
                pack: "Chill, drain, and bag in meal-size portions.",
                season: "Mid-summer",
                notes: ["Pick pole beans daily; one overgrown pod means three more the next day."]
            ),
            PreservationRecipe.pressureCan(
                "Green Beans (Pole)", prep: "Trim and pack into jars with boiling water over them.",
                pack: "Leave 1 inch of headspace and wipe rims clean.",
                pintMinutes: 20, quartMinutes: 25,
                season: "Mid-summer", effort: .project,
                notes: ["Pressure can only — same rules and same times as bush beans."]
            ),
        ],
        "Lima Beans": [
            PreservationRecipe.freeze(
                "Lima Beans", prep: "Shell and sort by size so they blanch together.",
                blanchMinutes: 3,
                pack: "Chill, drain, and bag.",
                yieldNote: "About 3 cups shelled per pound of pods",
                season: "Late summer",
                notes: ["Lima beans freeze well but lose some sweetness — blanch the full 3 minutes even for small beans."]
            ),
            PreservationRecipe.pressureCan(
                "Lima Beans", prep: "Shell and pack into jars, covering with boiling water.",
                pack: "Leave 1 inch of headspace.",
                pintMinutes: 40, quartMinutes: 50,
                season: "Late summer", effort: .project,
                notes: [
                    "Lima beans are dense and low-acid — 40 minutes for pints is the tested minimum, not a suggestion.",
                    "Never water-bath lima beans at any time or altitude.",
                ]
            ),
        ],
        "Peas (Green/Snap)": [
            PreservationRecipe.freeze(
                "Peas (Green/Snap)", prep: "Shell immediately after picking — pea sugar turns to starch within hours in the pod.",
                blanchMinutes: 2,
                pack: "Chill, drain, and bag. Peas freeze exceptionally well.",
                yieldNote: "About 1 cup shelled peas per 1/2 lb of pods",
                season: "Late spring",
                notes: ["If you can't get them frozen within a few hours, shell and freeze them raw in a single layer — a quick blanch is still better than nothing."]
            ),
            PreservationRecipe.pressureCan(
                "Peas (Green/Snap)", prep: "Shell and pack hot into jars with boiling water over them.",
                pack: "Leave 1 inch of headspace.",
                pintMinutes: 40, quartMinutes: 40,
                season: "Late spring", effort: .project,
                notes: ["Peas are low-acid and dense — pressure canning only."]
            ),
        ],
        "Snow Peas": [
            PreservationRecipe.freeze(
                "Snow Peas", prep: "Trim the strings and leave the pods whole.",
                blanchMinutes: 2,
                pack: "Chill, drain, and bag.",
                season: "Late spring",
                notes: ["Snow peas freeze well but lose crunch — use frozen ones cooked, not in salads."]
            ),
        ],
        "Runner Beans": [
            PreservationRecipe.freeze(
                "Runner Beans", prep: "Trim and cut into portions.",
                blanchMinutes: 3,
                pack: "Chill, drain, and bag.",
                season: "Mid-summer",
                notes: ["Runner beans treat the same as green beans for every preservation method."]
            ),
            PreservationRecipe.pressureCan(
                "Runner Beans", prep: "Trim and pack into jars with boiling water.",
                pack: "Leave 1 inch of headspace.",
                pintMinutes: 20, quartMinutes: 25,
                season: "Mid-summer", effort: .project,
                notes: ["Pressure can only."]
            ),
        ],
        "Fava Beans": [
            PreservationRecipe.freeze(
                "Fava Beans", prep: "Shell, then blanch 2 minutes and slip off the tough outer skins — double-shelling is what makes fava beans tender.",
                blanchMinutes: 3,
                pack: "Chill, drain, and bag the shelled, skinned beans.",
                season: "Late spring",
                effort: .moderate,
                notes: ["Fava beans are one of the few crops worth the double-shell labor — the skins are chewy and bitter."]
            ),
        ],
        "Soybeans": [
            PreservationRecipe.freeze(
                "Soybeans", prep: "Shell while fresh and sort by size.",
                blanchMinutes: 5,
                pack: "Chill, drain, and bag. Edamame freezes beautifully in the pod or shelled.",
                yieldNote: "About 1 cup shelled beans per 1 lb of pods",
                season: "Late summer",
                notes: ["Freeze in the pod for easy steaming later, or shelled for stir-fries and edamame dips."]
            ),
            PreservationRecipe.ferment(
                "Soybeans", prep: "Cook fully, then mix with a 2% salt brine and a starter culture or previous batch liquid.",
                saltPercent: 2.0, saltNote: "Dissolved in water that covers the beans.",
                brine: true, days: "3–5 days at 68–75 °F until sticky and frothy",
                finish: "Drain the sticky liquid, toss the beans with salt, and ferment 2–3 more days — that's traditional cheonggukjang or nata-style beans. Refrigerate after.",
                season: "Fall", effort: .project,
                notes: ["Fermented soy is a real technique but it's a bigger project than the others on this list — start with a small batch and a trusted starter."]
            ),
        ],

        // MARK: - Leafy greens
        "Lettuce": [
            PreservationRecipe.freeze(
                "Lettuce", prep: "Separate leaves, wash well, and spin dry.",
                blanchMinutes: nil,
                pack: "Bag with paper towels to absorb moisture. Freeze for cooked dishes only.",
                shelfLife: "Best within 2 months",
                season: "Spring and fall",
                notes: ["Blanching would destroy lettuce. Raw frozen lettuce thaws to slime — freeze only for smoothies, soups, or cooked fillings."]
            ),
            PreservationRecipe.coldStore(
                "Lettuce", prep: "Remove damaged outer leaves but leave the head intact; wrap loosely in a damp paper towel.",
                temperature: "32–36 °F", humidity: "95–100%",
                shelfLife: "1–2 weeks in the crisper",
                place: "the crisper drawer, in a perforated bag",
                season: "Spring and fall",
                notes: ["Keep lettuce away from apples and pears — ethylene turns the edges brown and bitter."]
            ),
            PreservationRecipe.dehydrate(
                "Lettuce", prep: "Separate and dry leaves thoroughly.",
                tempF: 115, hours: "4–8 hours",
                done: "the leaves are crisp and crumble when crushed",
                season: "Spring",
                notes: ["Dried lettuce makes a powder for soups and dressings; it isn't a salad green once dried."]
            ),
        ],
        "Spinach": [
            PreservationRecipe.freeze(
                "Spinach", prep: "Wash well — grit hides in the leaves — and remove tough stems.",
                blanchMinutes: 2,
                pack: "Drain and squeeze out excess water, then form into 1-cup patties and bag.",
                yieldNote: "10 lb fresh wilts down to about 4 bags frozen",
                season: "Spring and fall",
                notes: ["Squeezing out the blanch water is what keeps frozen spinach from forming an ice block."]
            ),
            PreservationRecipe.dehydrate(
                "Spinach", prep: "Wash and spin completely dry.",
                tempF: 115, hours: "4–6 hours",
                done: "the leaves are brittle and crumble",
                blanchFirst: "A 2-minute blanch preserves the green color; raw-dried spinach goes brown.",
                season: "Spring",
                notes: ["Dried spinach powder goes into smoothies, breads, and sauces."]
            ),
        ],
        "Swiss Chard": [
            PreservationRecipe.freeze(
                "Swiss Chard", prep: "Separate stems from leaves; blanch leaves only.",
                blanchMinutes: 2,
                pack: "Drain, squeeze, and bag leaves; freeze stems separately for soups.",
                season: "Summer and fall",
                notes: ["Stems take longer to cook than leaves — blanching them separately is worth the extra minute."]
            ),
            PreservationRecipe.coldStore(
                "Swiss Chard", prep: "Wrap unwashed leaves loosely in a damp towel.",
                temperature: "32–36 °F", humidity: "95–100%",
                shelfLife: "5–7 days",
                place: "the crisper drawer",
                season: "Summer and fall",
                notes: ["Chard keeps better than lettuce but wilts within a week."]
            ),
        ],
        "Kale": [
            PreservationRecipe.freeze(
                "Kale", prep: "Strip leaves from stems, wash, and spin dry.",
                blanchMinutes: 2,
                pack: "Drain, squeeze, and bag.",
                season: "Fall and winter",
                notes: ["Frost sweetens kale — harvest after a hard freeze and the frozen product tastes better."]
            ),
            PreservationRecipe.coldStore(
                "Kale", prep: "Remove outer damaged leaves; wrap the head loosely.",
                temperature: "32–36 °F", humidity: "95–100%",
                shelfLife: "1–2 weeks, and longer after frost",
                place: "the crisper drawer",
                season: "Fall and winter",
                notes: ["Kale is one of the longest-keeping leafy greens — it holds in the fridge for two weeks and better in a cold cellar."]
            ),
            PreservationRecipe.dehydrate(
                "Kale", prep: "Strip leaves and dry thoroughly.",
                tempF: 115, hours: "4–8 hours",
                done: "leaves are crisp and crumble to flakes",
                blanchFirst: "Blanch 2 minutes to hold the color; otherwise it dries olive-brown.",
                season: "Fall",
                notes: ["Kale chips rehydrate into a powder for soups, or crush over popcorn while still crisp."]
            ),
        ],
        "Collards": [
            PreservationRecipe.freeze(
                "Collards", prep: "Remove ribs and chop leaves.",
                blanchMinutes: 3,
                pack: "Drain, squeeze, and bag in meal portions.",
                season: "Fall",
                notes: ["Collards are on the NCHFP 'cook' side of blanching — 3 minutes is the tested time for the leaves."]
            ),
        ],
        "Mustard Greens": [
            PreservationRecipe.freeze(
                "Mustard Greens", prep: "Remove ribs and chop.",
                blanchMinutes: 2,
                pack: "Drain, squeeze, and bag.",
                season: "Fall",
                notes: ["Freezing tames the sharpness; cooked frozen mustard greens are milder than fresh."]
            ),
            PreservationRecipe.ferment(
                "Mustard Greens", prep: "Chop coarse, mix with 2% salt by weight, and pound until they release liquid.",
                saltPercent: 2.0, saltNote: "Weighed against the greens, not the water.",
                finish: "Press under the liquid, weight it, ferment 5–10 days at 65–72 °F, then refrigerate. This is the base for many Southern hot greens and fermented mustard.",
                season: "Fall", effort: .moderate,
                notes: ["Mustard greens ferment like cabbage — same 2% salt, same submersion rule."]
            ),
        ],
        "Arugula (Rocket)": [
            PreservationRecipe.freeze(
                "Arugula (Rocket)", prep: "Wash and dry well.",
                blanchMinutes: nil,
                pack: "Bag with a paper towel and freeze.",
                shelfLife: "Best within 2 months",
                season: "Spring and fall",
                notes: ["Freeze for soups only — thawed arugula is wilted and much hotter than fresh."]
            ),
            PreservationRecipe.dehydrate(
                "Arugula (Rocket)", prep: "Wash, dry, and spread leaves in a single layer.",
                tempF: 115, hours: "3–5 hours",
                done: "leaves are crisp and crumble",
                season: "Spring",
                notes: ["Dried arugula powder is a strong finish for dressings, crackers, and compounds."]
            ),
        ],
        "Watercress": [
            PreservationRecipe.coldStore(
                "Watercress", prep: "Trim and store unwashed in a perforated bag with a damp paper towel.",
                temperature: "32–36 °F", humidity: "95–100%",
                shelfLife: "5–7 days",
                place: "the crisper drawer",
                notes: ["Watercress is delicate and turns slimy fast — use it within the week."]
            ),
        ],
        "Garden Sorrel": [
            PreservationRecipe.freeze(
                "Garden Sorrel", prep: "Wash and pick leaves from tough stems.",
                blanchMinutes: nil,
                pack: "Bag and freeze for soups and sauces.",
                season: "Spring",
                notes: ["Sorrel's citric tang holds up to freezing better than most greens."]
            ),
        ],
        "Malabar Spinach": [
            PreservationRecipe.freeze(
                "Malabar Spinach", prep: "Pick leaves and tender tips.",
                blanchMinutes: 2,
                pack: "Drain and bag.",
                season: "Summer",
                notes: ["This heat-lover freezes like spinach and is a summer substitute when spinach bolts."]
            ),
        ],
        "New Zealand Spinach": [
            PreservationRecipe.freeze(
                "New Zealand Spinach", prep: "Pick young leaves and tips.",
                blanchMinutes: 2,
                pack: "Drain and bag.",
                season: "Summer",
                notes: ["Same handling as Malabar spinach — blanch briefly, then freeze."]
            ),
        ],
        "Chicory (Endive/Escarole)": [
            PreservationRecipe.coldStore(
                "Chicory (Endive/Escarole)", prep: "Keep the head intact and wrap loosely; escarole stores longer than endive.",
                temperature: "32–36 °F", humidity: "95–100%",
                shelfLife: "1–3 weeks",
                place: "the crisper drawer",
                season: "Fall and winter",
                notes: ["Blanching the inner heads in the dark for the last week milder flavor — the same trick as forcing rhubarb."]
            ),
        ],
        "Amaranth (Leaf type)": [
            PreservationRecipe.freeze(
                "Amaranth (Leaf type)", prep: "Remove tough stems and wash well.",
                blanchMinutes: 2,
                pack: "Drain, squeeze, and bag like spinach.",
                season: "Summer",
                notes: ["Amaranth greens handle heat better than spinach — freeze them as the summer alternative."]
            ),
        ],

        // MARK: - Herbs
        "Basil": [
            PreservationRecipe.dehydrate(
                "Basil", prep: "Wash, spin completely dry, and leave whole leaves or tear coarsely.",
                tempF: 95, hours: "2–4 hours",
                done: "leaves crumble between your fingers and smell sweet, not grassy",
                shelfLife: "6–12 months as whole leaves; crush before storing",
                season: "Mid-summer",
                notes: [
                    "Keep dried basil whole and crush it only before use — ground herbs lose volatile oil fast.",
                    "Never heat basil above about 95–115 °F; higher temps drive off the flavor you're preserving.",
                ]
            ),
            PreservationRecipe.freeze(
                "Basil", prep: "Wash and dry leaves, then leave whole or chop.",
                blanchMinutes: nil,
                pack: "Two good methods: leave whole leaves in a bag of oil, or pack chopped leaves into ice-cube trays covered with olive oil or water and freeze.",
                shelfLife: "6–8 months frozen",
                season: "Mid-summer",
                notes: ["Freezing basil blackens the leaf but keeps the flavor — it's for cooked food, not garnish."]
            ),
            PreservationRecipe.infusedOil(
                "Basil", prep: "Wash and dry leaves thoroughly — any water in the oil is a botulism risk.",
                shelfNote: "Refrigerate immediately and use within 4 days, or freeze in ice-cube trays. Never store basil-in-oil at room temperature.",
                season: "Late summer",
                notes: ["Garlic- and herb-in-oil is a documented botulism vehicle at room temperature. Refrigerate or freeze, always."]
            ),
            PreservationRecipe.infusedVinegar(
                "Basil", prep: "Pack a clean jar halfway with dried or freshly dried basil.",
                steepWeeks: "2–3 weeks",
                season: "Late summer",
                notes: ["Basil vinegar is best made with dried leaves — fresh material adds water and spoilage risk."]
            ),
        ],
        "Italian Parsley": [
            PreservationRecipe.dehydrate(
                "Italian Parsley", prep: "Wash, spin dry, and leave sprigs whole or strip leaves.",
                tempF: 95, hours: "2–4 hours",
                done: "leaves crumble easily and hold a bright green color",
                season: "All season",
                notes: ["Low heat keeps parsley green; a hot dehydrator turns it brown and flat."]
            ),
            PreservationRecipe.freeze(
                "Italian Parsley", prep: "Wash, dry, and chop.",
                blanchMinutes: nil,
                pack: "Pack into ice-cube trays with water or oil and freeze; pop out cubes as needed.",
                shelfLife: "6 months frozen",
                season: "All season",
                notes: ["Frozen parsley is for cooked food — it wilts completely as a raw garnish."]
            ),
        ],
        "Cilantro (Coriander)": [
            PreservationRecipe.dehydrate(
                "Cilantro (Coriander)", prep: "Wash, dry, and keep sprigs whole.",
                tempF: 95, hours: "2–4 hours",
                done: "leaves crumble and stay green",
                season: "Spring and fall",
                notes: ["Cilantro's flavor is the most heat-sensitive of common herbs — keep the dehydrator at 95–105 °F."]
            ),
            PreservationRecipe.freeze(
                "Cilantro (Coriander)", prep: "Wash and dry, then chop or leave whole.",
                blanchMinutes: nil,
                pack: "Freeze in oil or water cubes, or bag chopped leaves whole.",
                shelfLife: "4–6 months frozen",
                season: "Spring and fall",
                notes: [" cilantro turns soapy to some people when cooked — frozen cilantro is best in salsas and finished dishes."]
            ),
        ],
        "Dill": [
            PreservationRecipe.dehydrate(
                "Dill", prep: "Cut flower heads at first bloom and leaves before; dry in small bundles.",
                tempF: 95, hours: "2–4 hours",
                done: "leaves and fronds crumble; seed heads are brown and brittle",
                season: "Mid-summer",
                notes: ["Dry dill flower heads separately — they shatter easily and make excellent pickling spice."]
            ),
            PreservationRecipe.saveSeed(
                "Dill", prep: "Nothing — let the umbels go to brown seed.",
                harvest: "Cut seed heads into paper bags when most seeds are tan and the umbels have browned. Tie the bags shut so seed doesn't scatter.",
                drying: "Hang the bags in a warm, dry, airy spot for 2–3 weeks, then thresh and winnow by tossing in a light breeze.",
                shelfLife: "2–3 years stored cool and dry",
                season: "Late summer",
                notes: ["Dill crosses readily with other umbellifers — keep it 2 ft from fennel or your seed won't be true."]
            ),
            PreservationRecipe.pickle(
                "Dill", prep: "Pack clean jars with fresh dill heads and spears.",
                brine: "1 cup 5% vinegar to 1 cup water plus 2 tablespoons pickling salt per quart jar",
                processMinutes: 10,
                season: "Mid-summer",
                notes: ["Dill is the reason pickles taste like pickles — the compound in dill flower keeps them crisp."]
            ),
        ],
        "Mint": [
            PreservationRecipe.dehydrate(
                "Mint", prep: "Wash, spin dry, and leave whole leaves on the stem.",
                tempF: 95, hours: "2–4 hours",
                done: "leaves crumble and keep a green color",
                season: "Summer",
                notes: ["Mint dries well but loses potency faster than rosemary — use it within 6 months for the best flavor."]
            ),
            PreservationRecipe.freeze(
                "Mint", prep: "Wash and dry leaves.",
                blanchMinutes: nil,
                pack: "Bag whole leaves, or blend with a little water and freeze in ice-cube trays.",
                shelfLife: "6 months frozen",
                season: "Summer",
                notes: ["Frozen mint blends straight into smoothies, teas, and sauces without thawing."]
            ),
            PreservationRecipe.infusedVinegar(
                "Mint", prep: "Pack a jar loosely with fresh mint sprigs (washed and dried).",
                steepWeeks: "2 weeks",
                season: "Summer",
                notes: ["Mint vinegar is excellent on summer vegetables and lamb."]
            ),
        ],
        "Rosemary": [
            PreservationRecipe.dehydrate(
                "Rosemary", prep: "Strip leaves from woody stems, or dry whole sprigs.",
                tempF: 115, hours: "3–6 hours",
                done: "leaves snap rather than bend",
                shelfLife: "12 months as whole leaves; 6 months once crushed",
                season: "All season",
                notes: ["Rosemary is a hardy woody herb and tolerates higher drying heat than tender leaves — 115 °F is fine."]
            ),
            PreservationRecipe.coldStore(
                "Rosemary", prep: "Wrap unwashed sprigs loosely in a damp paper towel.",
                temperature: "32–40 °F", humidity: "90–95%",
                shelfLife: "2–3 weeks",
                place: "the crisper drawer",
                notes: ["Rosemary keeps longer in the fridge than any other herb — wrap it and forget it for a month."]
            ),
        ],
        "Thyme": [
            PreservationRecipe.dehydrate(
                "Thyme", prep: "Dry whole sprigs, then strip leaves once dry.",
                tempF: 115, hours: "3–6 hours",
                done: "leaves rub off the stem easily and snap",
                shelfLife: "12 months",
                season: "All season",
                notes: ["Drying thyme on the stem keeps the oil in until you need it."]
            ),
        ],
        "Oregano": [
            PreservationRecipe.dehydrate(
                "Oregano", prep: "Dry whole sprigs and strip leaves after.",
                tempF: 115, hours: "3–6 hours",
                done: "leaves crumble and the aroma is strong",
                shelfLife: "12 months",
                season: "Mid-summer",
                notes: ["Home-dried oregano beats store-bought by a wide margin — harvest at full bloom for the strongest oil."]
            ),
            PreservationRecipe.infusedVinegar(
                "Oregano", prep: "Pack a jar with dried oregano leaves.",
                steepWeeks: "2–3 weeks",
                season: "Late summer",
                notes: ["Oregano vinegar is good on grilled vegetables and bean dishes."]
            ),
        ],
        "Sage": [
            PreservationRecipe.dehydrate(
                "Sage", prep: "Dry whole leaves.",
                tempF: 95, hours: "2–4 hours",
                done: "leaves are crisp and crumble",
                season: "All season",
                notes: ["Sage's downy leaves hold flavor well when dried at low heat."]
            ),
            PreservationRecipe.freeze(
                "Sage", prep: "Wash and dry leaves; leave whole.",
                blanchMinutes: nil,
                pack: "Layer leaves between paper towels in a bag and freeze.",
                shelfLife: "6 months frozen",
                season: "All season",
                notes: ["Frozen sage leaves drop straight into browned-butter dishes."]
            ),
        ],
        "Chives": [
            PreservationRecipe.freeze(
                "Chives", prep: "Chop while fresh.",
                blanchMinutes: nil,
                pack: "Pack into ice-cube trays with a splash of water or oil and freeze.",
                shelfLife: "6 months frozen",
                season: "Spring through fall",
                notes: ["Chives are the one herb that freezes perfectly and still works as a garnish."]
            ),
            PreservationRecipe.dehydrate(
                "Chives", prep: "Slice and dry on a screen.",
                tempF: 95, hours: "2–4 hours",
                done: "rings crumble",
                season: "Spring through fall",
                notes: ["Dried chives lose color fast — store them crushed and dark."]
            ),
            PreservationRecipe.saveSeed(
                "Chives", prep: "Let flower heads turn brown and papery.",
                harvest: "Cut whole seed heads into paper bags when they turn brown.",
                drying: "Dry 2 weeks indoors, then thresh and winnow.",
                shelfLife: "1–2 years — chive seed loses viability quickly",
                season: "Summer",
                notes: ["Sow chive seed fresh; it's notoriously short-lived in storage."]
            ),
        ],
        "Borage": [
            PreservationRecipe.dehydrate(
                "Borage", prep: "Dry flower heads and leaves separately — flowers for tea and garnish, leaves for a savory herb blend.",
                tempF: 95, hours: "2–4 hours",
                done: "flowers keep their blue-purple color and leaves crumble",
                season: "Summer",
                notes: ["Borage flowers keep some color when dried at low heat; higher temps turn them brown."]
            ),
            PreservationRecipe.coldStore(
                "Borage", prep: "Use immediately — borage wilts within a day of picking.",
                temperature: "36–40 °F", humidity: "90–95%",
                shelfLife: "1–2 days",
                place: "the fridge, unwashed in a perforated bag",
                season: "Summer",
                notes: ["Borage is one of the fastest-wilting herbs; pick what you'll use the same day."]
            ),
        ],
        "Fennel": [
            PreservationRecipe.dehydrate(
                "Fennel", prep: "Slice the bulb thinly, or dry fronds and seed heads separately.",
                tempF: 125, hours: "6–10 hours",
                done: "slices are brittle and snap",
                season: "Fall",
                notes: ["Dried fennel fronds make a good tea; dried bulb slices go into soups and roasts."]
            ),
            PreservationRecipe.saveSeed(
                "Fennel", prep: "Let one plant bolt and go to seed.",
                harvest: "Cut whole umbels into paper bags when most seeds are brown but not shattering.",
                drying: "Hang 2–3 weeks in a dry, airy space, then thresh and winnow.",
                shelfLife: "1–2 years",
                season: "Late summer",
                notes: ["Fennel crosses freely with dill and wild fennel — keep 1/4 mile or bag the umbels for true seed."]
            ),
            PreservationRecipe.ferment(
                "Fennel", prep: "Slice the bulb and mix with 2% salt by weight.",
                saltPercent: 2.0, saltNote: "Weighed against the vegetables.",
                finish: "Pack under brine, weight, ferment 5–10 days at 65–72 °F, then refrigerate.",
                season: "Fall", effort: .moderate,
                notes: ["Fermented fennel is sharp and excellent in sandwiches and with rich fish."]
            ),
        ],
        "Lavender": [
            PreservationRecipe.airDry(
                "Lavender", prep: "Strip the lower 2 inches of stems and tie into small bundles.",
                method: "Hang bundles upside down in a dark, warm, dry, airy spot for 2–3 weeks.",
                season: "Mid-summer",
                notes: [
                    "Dry lavender in the dark — sunlight bleaches the color and drives off oil.",
                    "Only use culinary-grade lavender (Lavandula angustifolia) if you intend to eat or tea it; ornamental cultivars can be high in camphor.",
                ]
            ),
            PreservationRecipe.dehydrate(
                "Lavender", prep: "Lay sprigs in a single layer.",
                tempF: 95, hours: "2–4 hours",
                done: "buds are dry and still fragrant",
                season: "Mid-summer",
                notes: ["A dehydrator at 95–105 °F dries lavender faster than hanging and keeps more oil in the bud."]
            ),
        ],

        // MARK: - Fruit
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
                "Blackberries", prep: "Pick with the white caps still on — that's the sign of a fully ripe, sweet berry.",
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
                notes: ["Blackberry jelly is the classic — strain through jelly bags, never squeeze, or it turns cloudy."]
            ),
            PreservationRecipe.saveSeed(
                "Blackberries", prep: "Nothing.",
                harvest: "Leave a few berries to go fully black and soft on the cane.",
                drying: "Squeeze out seed and pulp, blend with a little water, float the good seed, dry on a screen.",
                wetSeed: true,
                shelfLife: "2–3 years stored cool and dry",
                season: "Fall",
                notes: ["Blackberry seed is only worth saving if you're growing from seed — clones from root suckers are more reliable."]
            ),
        ],
        "Blueberries": [
            PreservationRecipe.freeze(
                "Blueberries", prep: "Sort out shriveled or cracked berries; don't wash until use.",
                blanchMinutes: nil,
                pack: "Toss berries in a tablespoon of flour to keep them from clumping, tray-freeze, then bag.",
                shelfLife: "8–12 months at 0 °F",
                season: "Mid-summer",
                notes: ["Freezing blueberries is the single highest-return preservation job on this list — they're expensive to buy and trivial to freeze."]
            ),
            PreservationRecipe.sugarPreserve(
                "Blueberries", prep: "Mash lightly with sugar and lemon.",
                ratioNote: "Blueberries are high in pectin and acid — they jam easily with a tested sugar ratio.",
                processMinutes: 10,
                season: "Mid-summer", effort: .moderate,
                notes: ["Frozen-then-thawed blueberries release more juice, which makes jam set faster."]
            ),
            PreservationRecipe.dehydrate(
                "Blueberries", prep: "Freeze first (24 hours), then thaw and slice, or blanch 30–60 seconds to check skins so they dry.",
                tempF: 135, hours: "12–20 hours",
                done: "berries are hard and dry all the way through when bitten",
                season: "Mid-summer",
                notes: ["Whole blueberries have a waxy skin that resists drying — a quick blanch or freeze-thaw cracks it."]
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
                notes: ["Serviceberry seed has deep dormancy — cold-moist stratification for 3 months is the usual way to break it."]
            ),
        ],

        // MARK: - Fresh-market vegetables
        "Sweet Corn": [
            PreservationRecipe.freeze(
                "Sweet Corn", prep: "Husk and silk. Corn sugar turns to starch within hours of picking — get it cold fast.",
                blanchMinutes: 9,
                pack: "Blanch whole ears 9 minutes (medium), chill, then cut kernels off for whole-kernel freezes or leave whole ears.",
                shelfLife: "10–12 months at 0 °F",
                yieldNote: "About 4 cups kernels per dozen ears",
                season: "Mid to late summer",
                notes: ["Blanch whole ears before cutting — NCHFP's 9-minute time is for the ear, and kernels cut first lose flavor into the water."]
            ),
            PreservationRecipe.pressureCan(
                "Sweet Corn", prep: "Blanch whole ears 7–11 minutes by size, chill, then cut kernels off the cob.",
                pack: "Pack hot kernels into jars with boiling water or hot packing liquid, leaving 1 inch of headspace.",
                pintMinutes: 55, quartMinutes: 85,
                yieldNote: "About 6 pints from 12 dozen ears",
                season: "Late summer", effort: .project,
                notes: [
                    "Corn is low-acid and dense — pressure canning only, at 55 minutes for pints.",
                    "Cream-style corn takes 85 minutes for pints; whole kernel takes 55.",
                ]
            ),
            PreservationRecipe.dehydrate(
                "Sweet Corn", prep: "Blanch ears, cut kernels, and spread in a single layer.",
                tempF: 125, hours: "8–12 hours",
                done: "kernels are dry and hard, not leathery",
                blanchFirst: "Blanch whole ears 7–9 minutes before cutting — raw-dried corn darkens and rehydrates poorly.",
                season: "Late summer",
                notes: ["Dried corn goes into hominy, cornmeal, or succotash — rehydrate in warm water 45–60 minutes."]
            ),
        ],
        "Popcorn": [
            PreservationRecipe.cure(
                "Popcorn", prep: "Leave ears on the stalk until the husks are brown and the kernels test hard.",
                cureSteps: [
                    "Cure harvested ears in a dry, airy, shaded spot for 2–4 weeks so kernel moisture drops to about 13–14%.",
                    "Test by popping a few kernels: they should pop loudly and fully.",
                ],
                storageTemp: "50–70 °F", humidity: "50–60%",
                shelfLife: "1–2 years when kept dry",
                season: "Fall",
                notes: ["Popcorn at the wrong moisture won't pop — too dry and it burns, too wet and it chewy."]
            ),
            PreservationRecipe.saveSeed(
                "Popcorn", prep: "Select ears from the best plants.",
                harvest: "Hang dry-cured ears in a cool, dry, airy spot through winter.",
                drying: "Shell and store in airtight containers with a desiccant.",
                shelfLife: "3–5 years if kept cool and dry",
                season: "Fall",
                notes: ["Isolate popcorn from other corn by 100+ ft or bag the ears — corn cross-pollinates freely and your popcorn will not come true."]
            ),
        ],
        "Asparagus": [
            PreservationRecipe.freeze(
                "Asparagus", prep: "Snap off woody ends and cut into even lengths.",
                blanchMinutes: 3,
                pack: "Chill, drain, and bag.",
                yieldNote: "About 4 bags from 4 lb",
                season: "Spring",
                notes: ["Asparagus is at its best within days of cutting — blanch and freeze the same morning for the best result."]
            ),
            PreservationRecipe.pressureCan(
                "Asparagus", prep: "Trim spears and stand them upright in jars, or pack lengthwise.",
                pack: "Pour boiling over the spears leaving 1 inch of headspace.",
                pintMinutes: 30, quartMinutes: 40,
                season: "Spring", effort: .project,
                notes: ["Asparagus is low-acid — pressure canning only. 30 minutes for pints is the tested time."]
            ),
        ],
        "Artichokes (Globe)": [
            PreservationRecipe.freeze(
                "Artichokes (Globe)", prep: "Trim stems, remove choke from halved heads, and rub cut surfaces with lemon to prevent browning.",
                blanchMinutes: 7,
                pack: "Chill, drain, and bag halves or whole baby artichokes.",
                season: "Late spring and fall",
                effort: .moderate,
                notes: ["Artichokes oxidize fast — lemon rub and a quick blanch keep them bright."]
            ),
            PreservationRecipe.pressureCan(
                "Artichokes (Globe)", prep: "Trim, halve, remove choke, and pack into jars.",
                pack: "Cover with boiling water leaving 1 inch of headspace; add 1 tablespoon lemon juice per pint.",
                pintMinutes: 30, quartMinutes: 40,
                season: "Late spring", effort: .project,
                notes: ["Artichokes are low-acid and must be acidified with lemon juice even when pressure-canned — they're borderline and the tested process requires it."]
            ),
        ],
        "Celery": [
            PreservationRecipe.freeze(
                "Celery", prep: "Slice crosswise into 1-inch pieces.",
                blanchMinutes: 3,
                pack: "Chill, drain, and bag.",
                season: "Fall",
                notes: ["Frozen celery is for cooked dishes only — it loses all crunch. Dice and freeze for soups and stews."]
            ),
            PreservationRecipe.coldStore(
                "Celery", prep: "Leave the head intact; wrap loosely in foil or a perforated bag.",
                temperature: "32–36 °F", humidity: "95–100%",
                shelfLife: "2–4 weeks",
                place: "the crisper drawer",
                notes: ["Keep celery away from apples — ethylene makes it limp and bitter."]
            ),
        ],
        "Okra": [
            PreservationRecipe.freeze(
                "Okra", prep: "Wash and trim caps; leave whole or slice into coins.",
                blanchMinutes: 4,
                pack: "Drill-freeze on a tray first, then bag — frozen okra clumps otherwise.",
                season: "Mid to late summer",
                notes: ["Freezing tames the slime only if you blanch and freeze individually; cooked frozen okra is still softer than fresh."]
            ),
            PreservationRecipe.pressureCan(
                "Okra", prep: "Trim and leave whole or cut.",
                pack: "Pack into jars and cover with boiling water leaving 1 inch of headspace.",
                pintMinutes: 25, quartMinutes: 40,
                season: "Late summer", effort: .project,
                notes: ["Add 1 teaspoon vinegar or 1/2 teaspoon citric acid per quart jar to help with slime; okra is low-acid so it must be pressure-canned regardless."]
            ),
            PreservationRecipe.dehydrate(
                "Okra", prep: "Slice into 1/4-inch rounds.",
                tempF: 125, hours: "8–12 hours",
                done: "slices are brittle and snap",
                blanchFirst: "Blanch 3–4 minutes; raw-dried okra is excessively slimy when rehydrated.",
                season: "Late summer",
                notes: ["Dried okra is the classic answer to slime — it thickens gumbo without the mucilage."]
            ),
        ],
        "Rhubarb": [
            PreservationRecipe.freeze(
                "Rhubarb", prep: "Remove leaves (they're toxic), chop stalks into 1-inch pieces.",
                blanchMinutes: nil,
                pack: "Bag and freeze raw, or poach briefly and freeze in syrup.",
                shelfLife: "12 months at 0 °F",
                season: "Spring",
                notes: [
                    "Rhubarb leaves contain oxalic acid and are not edible — discard them, never feed them to animals.",
                    "Rhubarb needs no blanching; its acid holds color and texture well frozen.",
                ]
            ),
            PreservationRecipe.sugarPreserve(
                "Rhubarb", prep: "Chop and cook down with a little sugar until broken.",
                ratioNote: "Rhubarb is high in acid and pectin — it jellies easily. Follow a tested ratio (usually equal weight sugar).",
                processMinutes: 10,
                season: "Spring", effort: .moderate,
                notes: ["Rhubarb jelly is excellent; rhubarb 'jam' with strawberries is a spring classic."]
            ),
            PreservationRecipe.dehydrate(
                "Rhubarb", prep: "Slice stalks into 1/4-inch pieces.",
                tempF: 125, hours: "6–10 hours",
                done: "pieces are brittle and snap",
                season: "Spring",
                notes: ["Dried rhubarb goes into powders for sauces and into crumble toppings."]
            ),
        ],
    ]
}
