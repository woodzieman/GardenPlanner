import Foundation

/// Curated preservation methods for roots & alliums, keyed by the exact
/// common names in `plants.json`. Entries are built by `PreservationRecipe`
/// factories so safety-critical numbers (canner pressures, blanch minutes,
/// salt percentages) come from one place. Merged into the catalog by
/// `PreservationLibrary`; see `PreservationLibraryData`'s predecessor
/// header in git history for the sourcing notes (USDA / NCHFP guidance).
enum PreservationRootsData {
    // MARK: - Roots & alliums

    static let entries: [String: [PreservationMethod]] = [
        "Carrots": [
            PreservationRecipe.coldStore(
                "Carrots",
                prep: "Brush off loose soil — don't wash unless you're using them right away. Trim tops to 1/2 inch so they don't draw moisture out of the root.",
                temperature: "32–40 °F", humidity: "95–100%",
                shelfLife: "4–6 months",
                place: "a rooted cellar, a buried container of damp sand, or your fridge crisper in an open bag",
                yieldNote: "A 10 lb harvest stores well in a 5-gallon crate of sand.",
                season: "Fall harvest into spring",
                extraSteps: [
                    "Layer the carrots in a container with damp sand, peat, or shredded leaves so no root touches another and none is exposed.",
                    "Keep the media consistently damp but not wet — soggy media rots the crop, dry media shrivels it.",
                ],
                notes: [
                    "Carrots that freeze and thaw turn rubbery; keep storage just above freezing.",
                    "Carrots and apples together give the apples an off-taste — store them apart.",
                ]
            ),
            PreservationRecipe.freeze(
                "Carrots", prep: "Peel and cut to the size you'll cook with — coins, slices, or lengthwise strips.",
                blanchMinutes: 2,
                pack: "Blanch diced or sliced carrots 2 minutes (small whole carrots 5), chill, drain, and bag.",
                shelfLife: "10–12 months at 0 °F",
                season: "Fall",
                notes: ["Frozen carrots are best in soups and stews; they're softer than fresh."]
            ),
            PreservationRecipe.pressureCan(
                "Carrots",
                prep: "Wash, peel, and slice into 1/2-inch coins or sticks. Leave the packing liquid plain — no oil or thickeners.",
                pack: "Pack loosely into hot jars (raw pack) or fill a jar with carrots and cover with boiling water or packing liquid (hot pack), leaving the headspace.",
                pintMinutes: 25, quartMinutes: 30, headspace: "1 inch",
                yieldNote: "About 8 pints from 10 lb.",
                season: "Fall",
                notes: [
                    "Carrots are low-acid: pressure canning only, never a water bath.",
                    "Add 1 teaspoon lemon juice per quart of jar water if you like, though it isn't required for carrots.",
                ]
            ),
            PreservationRecipe.dehydrate(
                "Carrots",
                prep: "Peel and slice into 1/4-inch coins or strips. Blanch first for better color and rehydration.",
                tempF: 125, hours: "6–10 hours",
                done: "the pieces are brittle and snap cleanly",
                blanchFirst: "Blanch 2 minutes (slices) or 5 minutes (small whole), then chill and drain before drying.",
                shelfLife: "6–12 months in airtight jars",
                season: "Fall",
                notes: ["Rehydrate dried carrots in warm water 20–30 minutes for soups and stews."]
            ),
        ],

        "Beets": [
            PreservationRecipe.coldStore(
                "Beets",
                prep: "Twist or cut off the tops leaving 1 inch of stem (tops draw moisture), and leave the taproot intact. Don't wash until use.",
                temperature: "32–40 °F", humidity: "90–95%",
                shelfLife: "4–6 months",
                place: "damp sand or peat in a crate, a root cellar, or the fridge crisper",
                season: "Fall into spring",
                extraSteps: ["Layer in damp media so no root is exposed to air."],
                notes: ["Beets store best barely above freezing with high humidity."]
            ),
            PreservationRecipe.freeze(
                "Beets",
                prep: "Wash, then cook whole until tender — beets must be cooked before freezing or they turn tough and dark.",
                blanchMinutes: nil,
                pack: "After cooking, slip off the skins, slice or leave whole, and pack into containers with a little cooking liquid.",
                shelfLife: "10–12 months at 0 °F",
                season: "Fall",
                effort: .moderate,
                extraSteps: [
                    "Cook whole before peeling — the color stays put and the flavor is cleaner.",
                    "Wear gloves when handling beets; the pigment stains hands and counters for days.",
                ]
            ),
            PreservationRecipe.pressureCan(
                "Beets", prep: "Wash, cook, peel, and leave whole (small) or cut into cubes or slices.",
                pack: "Pack hot into jars and cover with boiling water or packing liquid, leaving the headspace.",
                pintMinutes: 30, quartMinutes: 35, headspace: "1 inch",
                yieldNote: "About 7 pints from 8 lb.",
                season: "Fall",
                notes: [
                    "Beets are low-acid — pressure can only. Do not water-bath them.",
                    "Add 1 tablespoon vinegar or lemon juice per quart if you want to protect color, though it's not a safety requirement for beets alone.",
                ]
            ),
            PreservationRecipe.ferment(
                "Beets",
                prep: "Cook, peel, and slice into coins or wedges. Pack into a jar with sliced garlic or carrot.",
                saltPercent: 2.0,
                saltNote: " Cover with 2–3% brine.",
                brine: true, days: "5–7 days at 65–72 °F",
                finish: "Taste at day 5 and refrigerate.",
                season: "Fall",
                notes: ["Cooked beets ferment fast and color everything — use a jar you don't mind staining."]
            ),
        ],

        "Radishes": [
            PreservationRecipe.freeze(
                "Radishes",
                prep: "Wash and leave whole or halve. Radishes lose their crunch when frozen raw, so freeze them for cooked use.",
                blanchMinutes: nil,
                pack: "Pack into bags with a little water or use dry in soups and stews.",
                shelfLife: "8–10 months at 0 °F",
                season: "Spring and fall",
                notes: ["Frozen radishes are good in soups, not in salads — the texture never comes back."]
            ),
            PreservationRecipe.ferment(
                "Radishes", prep: "Leave whole or halve and pack into a jar with a spicy seasoning if you like.",
                saltPercent: 2.0,
                saltNote: " Cover with 2–3% brine.",
                brine: true, days: "4–6 days at 65–72 °F",
                finish: "Taste at day 4 and refrigerate.",
                season: "Spring and fall",
                notes: ["Fermented radishes are spicy, sour, and crisp — excellent quick side dish."]
            ),
            PreservationRecipe.coldStore(
                "Radishes", prep: "Twist off the tops and wash before storing — tops draw moisture from the root.",
                temperature: "32–40 °F", humidity: "90–95%",
                shelfLife: "2–4 weeks",
                place: "the fridge crisper in a perforated bag",
                season: "Spring and fall",
                notes: ["Radishes don't store long; pickling or fermenting is the better use for a glut."]
            ),
        ],

        "Turnips": [
            PreservationRecipe.coldStore(
                "Turnips",
                prep: "Remove tops and wash before storing, or brush off soil and store dry for very short term.",
                temperature: "32–40 °F", humidity: "90–95%",
                shelfLife: "2–4 months",
                place: "damp sand or peat in a crate, or the fridge crisper",
                season: "Fall into spring",
                notes: ["Turnips store shorter than carrots — plan to use them through winter."]
            ),
            PreservationRecipe.freeze(
                "Turnips", prep: "Peel and cube.",
                blanchMinutes: 2,
                pack: "Blanch cubes 2 minutes, chill, drain, and bag.",
                shelfLife: "10–12 months at 0 °F",
                season: "Fall",
                notes: ["Frozen turnips are best mashed or in stews."]
            ),
        ],

        "Parsnips": [
            PreservationRecipe.coldStore(
                "Parsnips", prep: "Brush off soil and remove tops. Store unwashed for longer life.",
                temperature: "32–40 °F", humidity: "90–95%",
                shelfLife: "4–6 months",
                place: "damp sand or peat, or the fridge crisper",
                season: "Fall into spring — frost sweetens them",
                notes: ["Parsnips overwinter in the ground in mild climates and sweeten after frost."]
            ),
            PreservationRecipe.freeze(
                "Parsnips", prep: "Peel and cube or slice.",
                blanchMinutes: 2,
                pack: "Blanch 2 minutes, chill, drain, and bag.",
                shelfLife: "10–12 months at 0 °F",
                season: "Fall",
                notes: ["Frozen parsnips roast and mash well."]
            ),
        ],

        "Rutabagas": [
            PreservationRecipe.coldStore(
                "Rutabagas",
                prep: "Remove tops and brush off soil. Wax-coated store-bought ones don't need curing; home-grown store best unwashed.",
                temperature: "32–40 °F", humidity: "90–95%",
                shelfLife: "4–6 months",
                place: "damp sand or peat, or a root cellar",
                season: "Fall into spring",
                notes: ["Rutabagas store longer than turnips and sweeten with frost."]
            ),
            PreservationRecipe.freeze(
                "Rutabagas", prep: "Peel and cube.",
                blanchMinutes: 3,
                pack: "Blanch cubes 3 minutes, chill, drain, and bag.",
                shelfLife: "10–12 months at 0 °F",
                season: "Fall",
                notes: ["Frozen rutabaga is best mashed or in soups."]
            ),
        ],

        "Sweet Potatoes": [
            PreservationRecipe.cure(
                "Sweet Potatoes",
                prep: "Lift on a dry day before a frost, handle gently — bruised skin rots in storage, and cure depends on intact skin.",
                cureSteps: [
                    "Cure at 80–90 °F with high humidity (85–95%) for 7–10 days. This converts starch to sugar, heals bruises, and sets the flavor.",
                    "A warm, humid spot works: an oven with only the light on, a heated shelf, or a covered bed in warm weather.",
                    "After curing, brush off soil gently and discard any that is cut, bruised, or soft.",
                ],
                storageTemp: "55–60 °F", humidity: "60–70%",
                shelfLife: "3–6 months cured and stored properly",
                yieldNote: "A 25 lb crop needs roughly 3 cubic feet of storage.",
                season: "Lift before frost, cure warm, store cool",
                notes: [
                    "Never refrigerate sweet potatoes — cold turns the center hard and creates a strange flavor.",
                    "Curing is not optional for flavor: uncured sweet potatoes are starchy and less sweet.",
                ]
            ),
            PreservationRecipe.freeze(
                "Sweet Potatoes", prep: "Wash, cook until almost tender, then peel and cube or mash.",
                blanchMinutes: nil,
                pack: "Pack cooked sweet potato into containers with a little cooking liquid, leaving headspace, or mash and freeze in portions.",
                shelfLife: "10–12 months at 0 °F",
                season: "After curing",
                effort: .moderate,
                notes: ["Raw frozen sweet potatoes discolor and stay hard — always cook first."]
            ),
            PreservationRecipe.dehydrate(
                "Sweet Potatoes", prep: "Cook, peel, and slice thin or mash and spread on trays.",
                tempF: 135, hours: "8–12 hours",
                done: "the slices are brittle or the mash is dry and flaky",
                blanchFirst: "Cook until almost tender before drying — raw sweet potato doesn't rehydrate well.",
                shelfLife: "6–12 months in airtight jars",
                season: "After curing",
                notes: ["Dried sweet potato reheated with a little water makes a good side or a pie filling."]
            ),
        ],

        "Celeriac": [
            PreservationRecipe.coldStore(
                "Celeriac",
                prep: "Cut off the stems and leave the root unwashed. A thin layer of soil protects it in storage.",
                temperature: "32–40 °F", humidity: "90–95%",
                shelfLife: "3–5 months",
                place: "damp sand or peat, or the fridge crisper",
                season: "Late fall into spring",
                extraSteps: [
                    "Keep it from drying out — celeriac shrivels faster than most roots; a damp towel loop works in the fridge.",
                ],
                notes: ["Cut celeriac discolors fast; submerge cubes in water in the fridge if you've prepped ahead."]
            ),
            PreservationRecipe.freeze(
                "Celeriac", prep: "Peel the tough knobby skin, then cube or slice.",
                blanchMinutes: 3,
                pack: "Blanch 3 minutes, chill, drain, and bag.",
                shelfLife: "8–10 months at 0 °F",
                season: "Fall",
                notes: ["Frozen celeriac is for soups and purées — it won't stay crisp."]
            ),
        ],

        "Horseradish": [
            PreservationRecipe.coldStore(
                "Horseradish",
                prep: "Lift roots in late fall after frost and store in the fridge or a cold, dark place. They keep for months this way.",
                temperature: "32–40 °F", humidity: "90–95%",
                shelfLife: "3–6 months",
                place: "the fridge crisper in a perforated bag, or damp sand outdoors",
                season: "Late fall into spring",
                notes: ["Horseradish is at its hottest after a hard frost."]
            ),
            PreservationRecipe.pickle(
                "Horseradish",
                prep: "Scrub roots well and peel. Grate finely — the finer you grate, the more heat you release.",
                brine: "Mix 1 cup vinegar (5%) with 1/2 cup water per cup of grated horseradish, plus about 1 teaspoon salt. Add the vinegar to the grated root immediately — acid stops the enzymatic heat from fading.",
                processMinutes: nil,
                yieldNote: "A 4 lb root yields about 2 cups grated sauce.",
                season: "Late fall and winter",
                notes: [
                    "Grate in a well-ventilated area or with the fan on — the fumes make eyes water.",
                    "Refrigerator horseradish sauce keeps for months cold; for shelf-stable jars use a tested recipe and a water bath.",
                ]
            ),
        ],

        "Salsify": [
            PreservationRecipe.coldStore(
                "Salsify", prep: "Brush off soil and store unwashed, or wash and refrigerate for near-term use.",
                temperature: "32–40 °F", humidity: "90–95%",
                shelfLife: "2–4 months",
                place: "damp sand or peat, or the fridge crisper",
                season: "Late fall into spring",
                notes: ["Salsify oxidizes fast once cut — keep it in acidulated water if prepping ahead."]
            ),
            PreservationRecipe.freeze(
                "Salsify", prep: "Scrub well, cut into pieces, and drop into acidulated water to prevent blackening.",
                blanchMinutes: 3,
                pack: "Blanch 3 minutes, chill, drain, and bag.",
                shelfLife: "8–10 months at 0 °F",
                season: "Fall",
                notes: ["Salsify is often called 'oyster plant' for its flavor when cooked."]
            ),
        ],

        "Garlic": [
            PreservationRecipe.cure(
                "Garlic",
                prep: "Stop watering about a week before harvest and lift the whole bulb when the lower leaves are brown but 4–6 green leaves remain.",
                cureSteps: [
                    "Cure in a warm (70–90 °F), dry, shaded, airy spot for 2–4 weeks until the outer skins are papery and the necks are completely dry.",
                    "Braid or net the hardnecks, or lay them in a single layer with air around every bulb.",
                    "Trim stems to about 1 inch and cut the roots flush once cured. Don't remove too much stem — short stems dry poorly and don't store.",
                ],
                storageTemp: "55–65 °F for softnecks; 32–40 °F for long-term hardneck storage", humidity: "60–70%",
                shelfLife: "Softnecks 4–6 months; hardnecks 6–9 months cured and stored cool",
                yieldNote: "A 50-plant row yields roughly 2–3 quarts of bulbs.",
                season: "Lift midsummer, cure 2–4 weeks",
                notes: [
                    "Never cure garlic in direct sun — it cooks the outer skins and shortens storage life.",
                    "Discard any bulb that is soft, moldy, or has a dark sunken stain; one bad bulb spreads through a bin.",
                    "Don't store garlic near potatoes — they don't belong together.",
                ]
            ),
            PreservationRecipe.freeze(
                "Garlic", prep: "Peel individual cloves. You can freeze whole peeled cloves, chopped, or minced.",
                blanchMinutes: nil,
                pack: "Spread peeled cloves on a tray to freeze individually, then bag. Minced garlic freezes well with a little oil or water in an ice-cube tray.",
                shelfLife: "6–12 months at 0 °F",
                yieldNote: "A 1 lb bulb yields about 1 cup minced.",
                season: "After curing",
                extraSteps: ["Peel a week ahead and let cloves dry a day before freezing — wet cloves clump."]
            ),
            PreservationRecipe.dehydrate(
                "Garlic", prep: "Peel cloves and slice thin, or mash to a paste and spread thin on trays.",
                tempF: 135, hours: "8–16 hours",
                done: "the slices are brittle and snap, or the paste is dry and flaky",
                shelfLife: "6–12 months in an airtight jar",
                yieldNote: "About 1 lb fresh yields roughly 1/2 cup dried slices.",
                season: "After curing",
                notes: [
                    "Dried garlic is potent — pulverize to powder and use sparingly.",
                    "Never store garlic-in-oil at room temperature; refrigerate or freeze it.",
                ]
            ),
            PreservationRecipe.ferment(
                "Garlic", prep: "Peel cloves and pack into a jar. Add chili flakes or herbs if you like.",
                saltPercent: 2.0,
                saltNote: " Fermented garlic needs an acid head start — combine 2% salt by weight of the cloves with enough vinegar or lemon juice to cover, or use a 3% brine and ferment briefly.",
                brine: true, days: "5–7 days at 65–72 °F",
                finish: "Taste at day 5 and refrigerate. Fermented garlic is milder and less aggressive than raw.",
                season: "After curing",
                notes: [
                    "Garlic ferments safely only when submerged in acid or brine — never store garlic in oil at room temperature.",
                ]
            ),
        ],

        "Onions": [
            PreservationRecipe.cure(
                "Onions",
                prep: "Stop watering when the tops fall over, and lift on a dry day. Cure right where they grew if the weather is dry.",
                cureSteps: [
                    "Cure in a warm, dry, shaded, airy spot for 2–4 weeks until the outer skins are papery and the necks are dry and leathery.",
                    "Trim tops to 1 inch and roots flush once cured.",
                    "Cull anything with soft necks, scale, or damage — those will not store.",
                ],
                storageTemp: "45–55 °F for storage onions (32–40 °F only for very long storage of hardy varieties)",
                humidity: "65–70%",
                shelfLife: "2–4 months for most; sweet onions only a few weeks",
                yieldNote: "A 25 lb crop needs about 3 cubic feet of storage.",
                season: "Lift midsummer, cure 2–4 weeks",
                notes: [
                    "Sweet onions don't store — eat, pickle, or freeze them.",
                    "Never store onions with potatoes; they speed each other's spoilage and pick up off-flavors.",
                    "A soft, weeping, or musty-smelling onion goes in the compost, not the pantry.",
                ]
            ),
            PreservationRecipe.freeze(
                "Onions",
                prep: "Peel and chop, slice, or cube. Raw pack needs no blanch — blanching makes them soft and watery.",
                blanchMinutes: nil,
                pack: "Spread chopped onions on a tray to freeze individually, then bag. Rings get 10–15 seconds in boiling water if you prefer a blanch.",
                shelfLife: "8–12 months at 0 °F",
                yieldNote: "About 3 cups chopped per pound.",
                season: "After curing",
                notes: [
                    "Frozen onions go soft when cooked — they're for soups, stews, and casseroles, not for raw or caramelizing.",
                ]
            ),
            PreservationRecipe.dehydrate(
                "Onions", prep: "Peel and slice into rings or dice thin. No blanch needed for diced onions.",
                tempF: 125, hours: "6–12 hours",
                done: "the pieces are brittle and snap, with no leathery center",
                shelfLife: "1 year in airtight jars",
                yieldNote: "About 2 lb fresh yields 1 cup dried slices.",
                season: "After curing",
                notes: ["Onion powder is just dried onion milled fine — dry fully before grinding or it clumps."]
            ),
            PreservationRecipe.pickle(
                "Onions", prep: "Peel and slice into rings or leave small onions whole. Pack into clean jars.",
                brine: "Combine 1 cup vinegar (5%) with 1 cup water per jar, plus 1 teaspoon pickling salt and whatever pickling spice you like.",
                processMinutes: nil,
                yieldNote: "A quart jar holds about 2 lb of sliced onions.",
                season: "Midsummer",
                notes: [
                    "Refrigerator pickled onions keep for months cold and are excellent on tacos and sandwiches.",
                    "For shelf-stable jars, use a tested canning recipe with a full water-bath process.",
                ]
            ),
            PreservationRecipe.ferment(
                "Onions", prep: "Slice and pack into a jar with a little salt and whatever else you like.",
                saltPercent: 2.0,
                saltNote: " Cover with 2–3% brine, or dry-salt the slices and let them release liquid for 30 minutes.",
                brine: true, days: "5–7 days at 65–72 °F",
                finish: "Taste at day 5 and refrigerate.",
                season: "Midsummer",
                notes: ["Fermented onions are milder and probiotic-rich — good in slaws and sandwiches."]
            ),
        ],

        "Shallots": [
            PreservationRecipe.cure(
                "Shallots", prep: "Lift when the tops die back and cure in a warm, dry, shaded, airy spot.",
                cureSteps: [
                    "Cure 2–3 weeks until the outer skins are papery and the necks are dry.",
                    "Braze or net the clusters and trim tops to 1 inch and roots flush.",
                ],
                storageTemp: "55–65 °F", humidity: "60–70%",
                shelfLife: "2–4 months",
                season: "Lift late summer, cure 2–3 weeks",
                notes: [
                    "Shallots store shorter than standard onions — plan to use them through winter.",
                    "Keep them away from potatoes.",
                ]
            ),
            PreservationRecipe.freeze(
                "Shallots", prep: "Peel and chop or leave whole if small.",
                blanchMinutes: nil,
                pack: "Flash-freeze on a tray, then bag.",
                shelfLife: "6–10 months at 0 °F",
                season: "After curing",
                notes: ["Frozen shallots are best cooked — they lose their raw bite."]
            ),
            PreservationRecipe.pickle(
                "Shallots", prep: "Peel whole or halve small shallots and pack into jars.",
                brine: "Combine 1 cup vinegar (5%) with 1 cup water per jar, plus 1 teaspoon pickling salt.",
                processMinutes: nil,
                season: "Midsummer",
                notes: ["Pickled shallots are excellent on cheese boards and keep for months refrigerated."]
            ),
        ],

        "Leeks": [
            PreservationRecipe.coldStore(
                "Leeks",
                prep: "Leave the root intact and don't wash until use — washing packed soil into the layers ruins storage.",
                temperature: "32–40 °F", humidity: "90–95%",
                shelfLife: "2–4 months",
                place: "the fridge crisper in a perforated bag, or a trench outdoors in mild climates",
                season: "Late fall into spring",
                notes: ["Leeks overwinter in the ground in mild climates and hold all winter."]
            ),
            PreservationRecipe.freeze(
                "Leeks", prep: "Slice crosswise and wash well — grit hides between the layers.",
                blanchMinutes: nil,
                pack: "Raw pack into bags; leeks don't need blanching and lose texture if you do.",
                shelfLife: "8–12 months at 0 °F",
                season: "Fall",
                notes: ["Frozen leeks go straight into soups and sautés."]
            ),
        ],
    ]
}
