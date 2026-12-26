import Foundation

/// Curated preservation methods for leafy greens, keyed by the exact
/// common names in `plants.json`. Entries are built by `PreservationRecipe`
/// factories. Merged into the catalog by `PreservationLibrary` (union by
/// technique, so crops keyed in more than one table keep every distinct
/// method from either side).
enum PreservationLeafyGreensData {
    static let entries: [String: [PreservationMethod]] = [
        "Lettuce": [
            PreservationRecipe.freeze(
                "Lettuce", prep: "Separate leaves, wash well, and spin dry.",
                blanchMinutes: nil,
                pack: "Bag with paper towels to absorb moisture. Freeze for cooked dishes only.",
                shelfLife: "Best within 2 months",
                season: "Spring and fall",
                notes: [
                    "Blanching would destroy lettuce. Raw frozen lettuce thaws to slime — freeze only for smoothies, soups, or cooked fillings.",
                ]
            ),
            PreservationRecipe.coldStore(
                "Lettuce",
                prep: "Remove damaged outer leaves but leave the head intact; wrap loosely in a damp paper towel.",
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
                notes: [
                    "Kale is one of the longest-keeping leafy greens — it holds in the fridge for two weeks and better in a cold cellar.",
                ]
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
                notes: [
                    "Collards are on the NCHFP 'cook' side of blanching — 3 minutes is the tested time for the leaves.",
                ]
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
                "Chicory (Endive/Escarole)",
                prep: "Keep the head intact and wrap loosely; escarole stores longer than endive.",
                temperature: "32–36 °F", humidity: "95–100%",
                shelfLife: "1–3 weeks",
                place: "the crisper drawer",
                season: "Fall and winter",
                notes: [
                    "Blanching the inner heads in the dark for the last week milder flavor — the same trick as forcing rhubarb.",
                ]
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
    ]
}
