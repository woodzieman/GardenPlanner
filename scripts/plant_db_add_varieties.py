"""Add varieties to plants.json (v2.1.0 expansion).

Gaps closed: the culinary-herb shelf (three herbs for a garden app), every berry
and grape, the cool-season greens that bolt before Kansas in June (arugula,
watercress, sorrel) plus the two heat-tolerant spinach substitutes, celery /
celeriac / shallots, two more squash and a pickling cucumber, runner beans and
snow peas, popcorn, cherry tomatoes — and five Kansas natives for the pollinator
side of the app.
"""
import json, uuid, pathlib

ROOT = pathlib.Path("/Users/josephwoods/Documents/Garden planner app/GardenPlanner/GardenPlanner")
P = ROOT / "plants.json"

def V(name, sci, family, category, spacing, depth, dtd, sun, moist, frost, water,
      sow, dsow, transplant, window, comp, anti, sfg, h, w, ptype, sstart, zones, note=""):
    return dict(name=name, scientificName=sci, family=family, category=category,
                spacing=spacing, depth=depth, daysToMature=dtd, sunReq=sun,
                moistureReq=moist, frostTolerance=frost, waterNeed=water,
                sowOffset=sow, directSowOffset=dsow, transplantOffset=transplant,
                harvestWindow=window, companions=comp, antagonists=anti,
                sfgPerSquare=sfg, matureHeight=h, matureWidth=w,
                plantingType=ptype, sowStart=sstart, usdaZones=zones, note=note)

NEW = [
 # ---------------- culinary herbs (the shelf had three) ----------------
 V("Basil","Ocimum basilicum","Lamiaceae","herb",25,0.3,60,"fullSun","moderate","tender","moderate",
   42,0,14,"60-70 days",["Tomatoes","Peppers"],"—",9,60,45,"Transplant or direct sow",
   "Start indoors 6 weeks before last frost; direct sow only after soil is warm","9-11 (annual)",
   "Pinch flower heads to keep leaves coming. Frost kills it in one night."),
 V("Italian Parsley","Petroselinum crispum","Apiaceae","herb",20,0.6,75,"partialSun","moderate","moderateFrost","moderate",
   0,-21,0,"70-80 days",["Tomatoes","Asparagus"],"—",9,30,30,"Seeded directly",
   "Direct sow 3 weeks before last frost; also overseed in fall for winter greens","4-9",
   "Biennial: second-year plants flower and stop producing tight curds."),
 V("Cilantro (Coriander)","Coriandrum sativum","Apiaceae","herb",15,0.6,45,"partialSun","moderate","lightFrost","moderate",
   0,-21,0,"40-50 days",["Spinach","Tomatoes"],"—",9,30,30,"Seeded directly",
   "Direct sow 3 weeks before last frost, then every 2-3 weeks until heat",
   "3-9 (cool-season annual)",
   "Bolts within days of Kansas heat — succession sowing is the only way to keep it."),
 V("Dill","Anethum graveolens","Apiaceae","herb",25,0.6,60,"fullSun","moderate","lightFrost","moderate",
   0,-14,0,"50-60 days",["Cucumbers","Onions","Brassicas"],"Green Beans (Bush)",9,90,45,"Seeded directly",
   "Direct sow 2 weeks before last frost; resow every 3 weeks for continuous weed",
   "2-10 (annual)",
   "Host plant for black swallowtail larvae — let one or two go to flower."),
 V("Chives","Allium schoenoprasum","Amaryllidaceae","herb",20,0.6,90,"fullSun","moderate","hardy","low",
   0,-21,0,"Spring through fall (perennial)",["Carrots","Tomatoes","Roses"],"Beans (Bush)",9,30,25,"Seed or divisions",
   "Direct sow 3 weeks before last frost, or divide crowns in early spring","3-10 (perennial)",
   "Perennial onion. Divide every 3-4 years; deadhead to stop seeding."),
 V("Mint","Mentha spicata","Lamiaceae","herb",45,0.3,75,"partialSun","moderate","hardy","moderate",
   0,-14,0,"Continuous (perennial)",["Cabbage","Tomatoes"],"—",1,45,60,"Divisions or cuttings",
   "Plant divisions in early spring, 2 weeks before last frost","3-11 (perennial)",
   "RUNS by rhizome — keep it in a container or it will own the bed."),
 V("Thyme","Thymus vulgaris","Lamiaceae","herb",30,0.3,90,"fullSun","low","hardy","low",
   0,-14,0,"Evergreen in mild winters",["Cabbage","Eggplant"],"—",1,25,40,"Seed or divisions",
   "Start indoors 10 weeks before last frost, or plant spring divisions","4-9 (perennial)",
   "Needs sharp drainage; root rot is the usual Kansas failure, not cold."),
 V("Sage","Salvia officinalis","Lamiaceae","herb",45,0.3,100,"fullSun","low","moderateFrost","low",
   0,-14,0,"Fall through spring",["Carrots","Cabbage"],"—",1,60,50,"Seed or divisions",
   "Start indoors 10 weeks before last frost, or plant spring divisions","4-9 (perennial)",
   "Silver leaves prefer lean, dry soil — rich soil gives leafy, flavorless growth."),
 V("Oregano","Origanum vulgare","Lamiaceae","herb",30,0.3,80,"fullSun","low","hardy","low",
   0,-14,0,"Summer through fall",["Peppers","Eggplant","Tomatoes"],"—",1,40,45,"Seed or divisions",
   "Start indoors 10 weeks before last frost, or plant spring divisions","4-10 (perennial)",
   "Spreads by runners; cut back hard in midsummer to keep it compact."),
 V("Rosemary","Rosmarinus officinalis","Lamiaceae","herb",60,0.3,100,"fullSun","low","tender","low",
   0,0,14,"Evergreen with protection",["Carrots","Beans"],"—",1,120,90,"Cuttings or seed",
   "Plant out 2 weeks after last frost; overwinter in a container indoors",
   "8-11 (tender elsewhere)",
   "Hardy to about zone 8. In Kansas: container + unheated garage, or treat as annual."),

 # ---------------- cool-season greens + heat-proof substitutes ----------------
 V("Arugula (Rocket)","Eruca vesicaria","Brassicaceae","leafyGreen",10,0.6,40,"partialSun","moderate","hardy","moderate",
   0,-21,0,"35-45 days",["Radishes","Spinach","Peas"],"—",9,25,20,"Seeded directly",
   "Direct sow 3 weeks before last frost; resow every 2 weeks until summer",
   "3-10 (cool-season annual)",
   "Peppiest when young and cool; heat turns it bitter and sends it to flower."),
 V("Watercress","Nasturtium officinale","Brassicaceae","leafyGreen",15,0.3,40,"partialSun","high","hardy","high",
   0,-21,0,"40-50 days (cut-and-come-again)",["—"],"—",9,20,20,"Seeded directly",
   "Keep constantly wet: shallow tray of standing water, or a shaded stream edge",
   "4-10 (perennial in water)",
   "The only crop here that wants wet feet. A flooded seed tray on a drip line works."),
 V("Garden Sorrel","Rumex acetosa","Polygonaceae","leafyGreen",25,0.6,55,"partialSun","moderate","hardy","low",
   0,-21,0,"Spring and fall (perennial)",["Carrots"],"—",4,60,45,"Seeded directly or divisions",
   "Direct sow 3 weeks before last frost; divide crowns in early spring","4-8 (perennial)",
   "Lemon-tangy leaves (oxalic acid). Perennial once established — cut back after bolting."),
 V("Malabar Spinach","Basella alba","Basellaceae","leafyGreen",30,1.3,65,"fullSun","moderate","tender","moderate",
   0,14,0,"65-80 days (vine)",["—"],"—",1,200,60,"Seeded directly",
   "Direct sow 2 weeks after last frost; soak seeds 12h — germination is slow",
   "9-12 (annual vine)",
   "The summer answer to spinach: thrives in 95°F where spinach has already bolted."),
 V("New Zealand Spinach","Tetragonia tetragonioides","Aizoonaceae","leafyGreen",45,1.3,60,"fullSun","moderate","tender","low",
   0,14,0,"60-75 days (trailing)",["—"],"—",1,60,90,"Seeded directly",
   "Direct sow 2 weeks after last frost; tolerates heat and drought",
   "9-11 (annual)",
   "Not a true spinach. Oxalate-light, so it can be cooked like spinach all summer."),

 # ---------------- brassicas, roots, alliums ----------------
 V("Savoy Cabbage","Brassica oleracea var. savoy","Brassicaceae","brassica",45,1.3,80,"fullSun","moderate","hardy","moderate",
   49,0,-14,"75-85 days",["Onions","Potatoes","Thyme"],"—",4,40,45,"Transplant",
   "Start indoors 7 weeks before last frost; set out 2 weeks before it","4-9",
   "Crinkled leaves tolerate winter kill better than flat-headed types."),
 V("Gai Lan (Chinese Broccoli)","Brassica oleracea var. alboglabra","Brassicaceae","brassica",30,1.3,55,"fullSun","moderate","lightFrost","moderate",
   45,0,-14,"50-60 days",["Onions","Shallots"],"—",4,50,35,"Transplant",
   "Start indoors 6 weeks before last frost; set out 2 weeks before it","5-10",
   "Cut stems singly; side shoots follow for a second month."),
 V("Celery","Apium graveolens","Apiaceae","vegetable",25,0.3,120,"fullSun","high","lightFrost","high",
   84,0,7,"110-130 days",["Cabbage","Tomatoes"],"Parsley",4,35,30,"Transplant",
   "Start indoors 12 weeks before last frost — germination takes 3 weeks",
   "4-10",
   "Never let it dry out; a celery that stalls never recovers. Blanch by earthing up."),
 V("Celeriac","Apium graveolens var. rapaceum","Apiaceae","root",25,0.6,120,"fullSun","high","lightFrost","high",
   84,0,0,"110-130 days",["Beans","Cabbage"],"Parsley",4,40,30,"Transplant",
   "Start indoors 12 weeks before last frost; set out after last frost","4-9",
   "Keep the swelling above soil line; mound soil as it enlarges."),
 V("Shallots","Allium cepa var. aggregatum","Amaryllidaceae","allium",15,2.5,100,"fullSun","moderate","hardy","moderate",
   0,-21,0,"95-110 days",["Carrots","Beets","Roses"],"Beans (Bush), Peas",9,40,15,"Sets (planted)",
   "Plant sets 3 weeks before last frost, 2 cm deep",
   "4-10",
   "Divide and replant every year or the bulbs run small."),

 # ---------------- legumes, gourds, nightshade ----------------
 V("Snow Peas","Pisum sativum var. saccharatum","Fabaceae","legume",8,5.1,55,"partialSun","moderate","hardy","moderate",
   0,-21,0,"50-60 days",["Carrots","Radishes","Turnips"],"—",9,150,30,"Seeded directly",
   "Direct sow 3 weeks before last frost; trellis early","2-9",
   "Eat the whole pod. Same window as shelling peas — earlier and they stop setting."),
 V("Runner Beans","Phaseolus coccineus","Fabaceae","legume",15,5.1,70,"fullSun","moderate","tender","moderate",
   0,14,0,"70-80 days",["Corn","Cucumbers","Summer Squash"],"Beans (Bush), Onions",1,200,30,"Seeded directly",
   "Direct sow 2 weeks after last frost; needs a strong pole or teepee","4-10",
   "Seeds are edible but must be cooked. More shade-tolerant than bush beans."),
 V("Acorn Squash","Cucurbita pepo subsp. pepo","Cucurbitaceae","gourd",60,2.5,85,"fullSun","moderate","tender","high",
   0,14,0,"80-90 days",["Corn","Beans","Nasturtiums"],"Potatoes",1,60,120,"Seeded directly",
   "Direct sow 2 weeks after last frost; hill the soil","5-11",
   "Compact enough for a 4-ft square; stores 2-3 months in the cellar."),
 V("Spaghetti Squash","Cucurbita pepo subsp. pepo","Cucurbitaceae","gourd",90,2.5,100,"fullSun","moderate","tender","high",
   0,14,0,"95-110 days",["Corn","Beans"],"Potatoes",1,60,150,"Seeded directly",
   "Direct sow 2 weeks after last frost; give it run room","5-11",
   "Cure 10 days at 80°F before storage or the flesh softens."),
 V("Pickling Cucumbers","Cucumis sativus","Cucurbitaceae","gourd",30,2.5,55,"fullSun","high","tender","high",
   0,14,0,"50-60 days",["Radishes","Beans","Sweet Corn"],"—",4,30,100,"Seeded directly",
   "Direct sow 2 weeks after last frost; resow every 2 weeks","4-11",
   "Pick at 2-3 inches — anything bigger turns rubbery in the jar."),
 V("Cherry Tomatoes","Solanum lycopersicum var. cerasiforme","Solanaceae","nightshade",60,1.3,60,"fullSun","moderate","tender","high",
   63,0,14,"55-65 days",["Basil","Marigolds","Parsley"],"Kohlrabi",1,180,90,"Transplant",
   "Start indoors 9 weeks before last frost; set out 2 weeks after it","—",
   "Fruits longer into fall than beefsteaks; splits more readily after rain spikes."),

 # ---------------- berries and grapes (the app had none) ----------------
 V("Strawberries (June-bearing)","Fragaria × ananassa","Rosaceae","fruit",30,0,300,"fullSun","moderate","hardy","moderate",
   0,-21,0,"June-July (established crowns)",["Basil","Thyme"],"Cabbage",4,25,45,"Bare-root crowns (planted)",
   "Plant crowns 3 weeks before last frost, crown level with the soil","4-10",
   "First year: pinch every flower and put the energy into crowns. Replace beds at 3 years."),
 V("Red Raspberries","Rubus idaeus","Rosaceae","fruit",90,0,365,"fullSun","moderate","hardy","moderate",
   0,-21,0,"July-August (established)",["Garlic"],"—",1,150,90,"Bare-root crowns (planted)",
   "Plant crowns 3 weeks before last frost; prune canes to 3 per foot","3-8",
   "Fall-bearing types fruit on new wood — mow to the ground in spring for one autumn crop."),
 V("Black Raspberries","Rubus occidentalis","Rosaceae","fruit",90,0,365,"partialSun","moderate","hardy","moderate",
   0,-21,0,"July-August (established)",["Garlic"],"—",1,150,90,"Bare-root crowns (planted)",
   "Plant crowns 3 weeks before last frost","3-9",
   "Sweeter and harder to find than red; remove fruited canes after harvest."),
 V("Blackberries","Rubus argutus","Rosaceae","fruit",120,0,365,"fullSun","moderate","hardy","low",
   0,-21,0,"July-August (established)",["—"],"—",1,180,120,"Bare-root crowns (planted)",
   "Plant crowns 3 weeks before last frost; tip-prune at 3 ft","4-10",
   "Kansas native canes handle the heat. Thorny — keep 4 ft back from a walk."),
 V("Blueberries","Vaccinium corymbosum","Ericaceae","fruit",120,0,730,"fullSun","high","hardy","high",
   0,-21,0,"June-July (from year 2)",["Blueberries"],"—",1,150,120,"Bare-root plants (planted)",
   "Plant 3 weeks before last frost in an acidic bed; two varieties for cross-pollination",
   "4-8",
   "Needs pH 4.5-5.5: raised bed of peat + pine bark. Kansas tap water is alkaline."),
 V("Concord Grapes","Vitis labrusca","Vitaceae","fruit",240,0,1095,"fullSun","moderate","hardy","low",
   0,-21,0,"September (established vines)",["Nasturtiums"],"—",1,300,240,"Bare-root plants (planted)",
   "Plant 3 weeks before last frost; train on a high-wire or arbor","4-10",
   "Native slip-skin grape. Jellies and juice; birds get there first."),

 # ---------------- field-scale + Kansas natives ----------------
 V("Popcorn","Zea mays everta","Poaceae","vegetable",20,5.1,110,"fullSun","moderate","tender","moderate",
   0,14,0,"105-120 days",["Beans (Bush)","Squash"],"Sweet Corn",4,180,40,"Seeded directly",
   "Direct sow 2 weeks after last frost; plant in a block for pollination","3-11",
   "Isolate 100 ft from sweet corn or it crosses. Harvest when kernels dent, then cure."),
 V("Black-Eyed Susan","Rudbeckia hirta","Asteraceae","flower",30,0.6,90,"fullSun","low","hardy","low",
   0,-14,0,"Summer-fall (self-sows)",["—"],"—",4,60,30,"Seeded directly",
   "Direct sow 2 weeks before last frost; needs cold stratification","3-10 (biennial/perennial)",
   "Kansas native. Short-lived but self-sows freely; goldfinches strip the seed heads."),
 V("Blanket Flower","Gaillardia aristata","Asteraceae","flower",30,0.6,100,"fullSun","low","hardy","low",
   0,-14,0,"Summer-fall (weeks of bloom)",["—"],"—",4,45,35,"Seeded directly",
   "Direct sow 2 weeks before last frost; thin to 30 cm","3-10 (perennial)",
   "Kansas prairie native. Poor, dry, full-sun soil gives flowers, not leaves."),
 V("Maximilian Sunflower","Helianthus maximiliani","Asteraceae","flower",60,1.3,120,"fullSun","low","hardy","low",
   0,-14,0,"Late summer-fall",["—"],"—",1,200,90,"Seed or divisions",
   "Direct sow 2 weeks before last frost, or divide clumps in early spring","3-9 (perennial)",
   "Kansas prairie native, 6 ft tall, blooming in September. Goldfinch food machine."),
 V("Serviceberry","Amelanchier arborea","Rosaceae","fruit",300,0,1095,"fullSun","moderate","hardy","low",
   0,-21,0,"June (from year 3)",["—"],"—",1,450,300,"Bare-root tree (planted)",
   "Plant 3 weeks before last frost; water the first two summers","3-8 (native tree)",
   "Kansas native understory tree. Sweet June berries — birds beat you to most."),
 V("American Beautyberry","Callicarpa americana","Lamiaceae","flower",180,0,730,"partialSun","low","hardy","low",
   0,-21,0,"Fall berries (from year 2)",["—"],"—",1,180,180,"Bare-root shrub (planted)",
   "Plant 3 weeks before last frost; cut to the ground each spring","5-10 (native shrub)",
   "Electric-purple berry clusters in fall. Native bees work the tiny spring flowers."),
]

with open(str(P)) as fh:
    d = json.load(fh)

# ---------------------------------------------------------------- pass 3
# sowMethod is derived from the sowing notes, and until now it only knew two
# answers: start indoors, or sow directly. Sets, crowns, slips, divisions, tubers
# and bare-root stock are neither — they are *planted* — so 21 rows resolved to
# "indoor start" with a zero-day lead and rendered "Start indoors 0 days before
# last frost". SowMethod.plantMaterial fixes the classification; this pass gives
# every non-indoor row a real offset relative to the last frost.
VEG = ("set", "crown", "division", "slip", "tuber", "cutting", "bare-root",
       "bare root", "bulb", "pip", "offset", "corm", "root", "planted")

def sow_method(x):
    h = ((x.get("sowStart") or "") + " " + (x.get("plantingType") or "")).lower()
    if "direct sow" in h or "directly" in h:
        return "directSow"
    if any(m in h for m in VEG):
        return "plantMaterial"
    return "indoorStart"

# Explicit, because "is this crop tender?" is not something a keyword can answer.
AFTER_FROST = {  # tender: soil must be warm
    "Amaranth (Leaf type)": 14, "Amaranth (Ornamental type)": 14, "Basil": 14,
    "Cosmos": 14, "Four O'Clocks": 14, "Marigolds": 14, "Morning Glories": 14,
    "Nasturtiums": 14, "Portulaca": 14, "Strawflowers": 14, "Sunflowers": 14,
    "Zinnias": 14, "Dusty Miller": 14, "Borage": 7,
}
BEFORE_FROST = {  # hardy cool-season annuals, sown as soon as soil is workable
    "Chinese Cabbage (Napa)": -21, "Larkspur": -21, "Fennel": -21,
    "Bachelor's Buttons": -14, "Calendula": -14, "California Poppy": -14,
    "Coneflowers (Echinacea)": -14, "Coreopsis": -14, "Cornflowers": -14,
    "Dianthus (Pinks)": -14, "Love-in-a-Mist": -14, "Sweet Alyssum": -14,
}
# Perennials, berries, shrubs and trees go out as soon as the ground can be worked.
SPRING_PLANT = -21
HERB_SPRING = -14

# "Plant divisions in spring or fall" is a spring planting with a second option;
# "Plant bulbs in fall, Oct-Nov" is genuinely autumn. Only the second kind is
# outside what a last-frost-relative offset can express.
FALL_OR_SPRING = ("or early spring", "spring or fall", "or fall", "early spring")

def is_autumn_planting(x):
    t = ((x.get("sowStart") or "") + " " + (x.get("plantingType") or "")).lower()
    if "fall" not in t and "autumn" not in t:
        return False
    return not any(h in t for h in FALL_OR_SPRING)

changed = {"afterFrost": 0, "beforeFrost": 0, "springPlant": 0, "leftAlone": []}
for x in d["varieties"]:
    m = sow_method(x)
    if m == "indoorStart" or x["directSowOffset"]:
        continue
    if x["name"] in AFTER_FROST:
        x["directSowOffset"] = AFTER_FROST[x["name"]]; changed["afterFrost"] += 1
    elif x["name"] in BEFORE_FROST:
        x["directSowOffset"] = BEFORE_FROST[x["name"]]; changed["beforeFrost"] += 1
    elif is_autumn_planting(x):
        # Garlic, daffodils, tulips, lilies… The model has no season concept, so
        # 0 ("at last frost") is the least-wrong value; the sowing note carries
        # the real instruction. See the report — this needs a plantingSeason field.
        changed["leftAlone"].append(x["name"])
    elif m == "plantMaterial":
        woody = any(k in (x.get("plantingType") or "").lower()
                    for k in ("bare-root", "crown", "tree", "shrub", "division", "slip", "set"))
        x["directSowOffset"] = SPRING_PLANT if woody else HERB_SPRING
        changed["springPlant"] += 1
    else:
        x["directSowOffset"] = 14 if x["frostTolerance"] == "tender" else -14
        changed["afterFrost"] += 1

with open(str(P), "w") as fh:
    fh.write(json.dumps(d, indent=2) + "\n")
print("pass 3:", {k: v for k, v in changed.items() if k != "leftAlone"})
print("left at 0 (autumn plantings):", changed["leftAlone"])
import collections
print("sowMethod spread:", dict(collections.Counter(sow_method(x) for x in d["varieties"])))
have = {x["name"] for x in d["varieties"]}
NEW = [n for n in NEW if n["name"] not in have]  # re-runs are no-ops

next_bc = max(int(x["barcode"][2:]) for x in d["varieties"]) + 100
for n in NEW:
    n["id"] = str(uuid.uuid4())
    n["barcode"] = f"GP{next_bc:07d}"
    next_bc += 100
    d["varieties"].append(n)

d["varieties"].sort(key=lambda x: x["name"].lower())
d["plantCount"] = len(d["varieties"])
d["version"] = "2.1.0"
d["lastUpdated"] = "2026-12-18"
d["source"] = ("USDA Plants Database, State University Extension Services, Public seed catalogs; "
               "v2.1.0 adds culinary herbs, berries/grapes, cool-season greens and Kansas natives")
with open(str(P), "w") as fh:
    fh.write(json.dumps(d, indent=2) + "\n")
print(f"added {len(NEW)} -> {d['plantCount']} total | version {d['version']}")
