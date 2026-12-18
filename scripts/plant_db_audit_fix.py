#!/usr/bin/env python3
"""Audit + repair pass over GardenPlanner/GardenPlanner/plants.json.

Fixes three classes of problem found on review:
  1. placeholder geometry (matureHeight 60 / matureWidth 30 on all 121 rows)
  2. mis-filed categories and a handful of agronomic errors
  3. the sow-timing model: one integer (`sowOffset`) was doing three jobs,
     which is what produced "sow lettuce 60 days before last frost"
"""
import json, uuid, sys, collections

PATH = "GardenPlanner/GardenPlanner/plants.json"

# ---------------------------------------------------------------- geometry
# matureHeight x matureWidth in cm (was 60 x 30 for every single entry).
GEOMETRY = {
 "Garlic": (60, 20), "Leeks": (60, 15), "Onions": (45, 20),
 "Bok Choy": (30, 25), "Broccoli": (60, 50), "Brussels Sprouts": (150, 60),
 "Cabbage": (30, 40), "Cauliflower": (60, 50), "Chinese Cabbage (Napa)": (40, 35),
 "Collards": (90, 60), "Kale": (90, 60), "Kohlrabi": (30, 25), "Mustard Greens": (35, 25),
 "Amaranth (Leaf type)": (120, 60), "Amaranth (Ornamental type)": (150, 60),
 "Balsam": (60, 30), "Bee Balm": (90, 60), "Begonias": (30, 30),
 "Bleeding Heart": (90, 90), "Bougainvillea": (250, 250), "Butterfly Weed": (90, 45),
 "Caladiums": (45, 45), "California Poppy": (45, 30), "Clematis": (250, 60),
 "Cockscomb": (45, 30), "Columbine": (60, 45), "Coral Bells (Heuchera)": (30, 45),
 "Corydalis": (45, 30), "Cosmos": (120, 45), "Daffodils": (45, 15),
 "Dahlias": (100, 60), "Daylilies": (60, 60), "Dianthus (Pinks)": (45, 30),
 "Ferns": (45, 60), "Four O'Clocks": (120, 45), "Garden Phlox": (100, 60),
 "Hollyhocks": (200, 60), "Hostas": (45, 75), "Hydrangeas": (180, 180),
 "Impatiens": (30, 30), "Irises": (75, 45), "Larkspur": (90, 30),
 "Lilacs": (300, 300), "Lily of the Valley": (20, 30), "Lobelia": (25, 30),
 "Love-in-a-Mist": (60, 20), "Marigolds": (40, 30), "Milkweed": (150, 60),
 "Morning Glories": (250, 60), "Nasturtiums": (30, 60), "Ox-Eye Daisy": (60, 45),
 "Pansies / Violas": (20, 25), "Petunias": (30, 45), "Portulaca": (15, 30),
 "Snapdragons": (75, 30), "Sunflowers": (200, 45), "Zinnias": (60, 40),
 "Tulips": (45, 15), "Verbena (Perennial)": (45, 60), "Vinca (Periwinkle)": (45, 60),
 "Yarrow": (90, 60),
 "Cucumbers": (30, 120), "Melons (Cantaloupe/Honeydew)": (30, 150),
 "Pumpkins": (30, 200), "Summer Squash (Zucchini)": (60, 120),
 "Watermelons": (30, 200), "Winter Squash (Butternut)": (60, 150),
 "Borage": (75, 60), "Fennel": (120, 45), "Lavender": (90, 90),
 "Chicory (Endive/Escarole)": (45, 45), "Lettuce": (25, 30), "Spinach": (20, 20),
 "Swiss Chard": (60, 45),
 "Fava Beans": (150, 30), "Green Beans (Bush)": (45, 45), "Green Beans (Pole)": (200, 30),
 "Lima Beans": (90, 45), "Peas (Green/Snap)": (120, 45), "Soybeans": (90, 45),
 "Sweet Peas": (180, 30),
 "Eggplant": (90, 75), "Peppers (Bell/Chili)": (75, 60), "Potatoes": (60, 45),
 "Sweet Potatoes": (30, 120), "Tomatoes": (180, 90),
 "Artichokes (Globe)": (150, 90), "Asparagus": (120, 45), "Bachelor's Buttons": (90, 30),
 "Calendula": (45, 30), "Coneflowers (Echinacea)": (75, 45), "Coreopsis": (45, 40),
 "Cornflowers": (75, 25), "Dusty Miller": (45, 45), "Goldenrod": (150, 60),
 "Hyacinths": (30, 15), "Ironweed": (150, 75), "Liatris": (100, 30),
 "Lilies": (120, 45), "Okra": (150, 60), "Peonies": (90, 75), "Rhubarb": (75, 90),
 "Roses": (120, 90), "Saffron Crocus": (20, 15), "Salsify": (150, 20),
 "Sedums": (45, 45), "Snow-in-Summer": (20, 45), "Snowdrops": (15, 10),
 "Statice": (60, 40), "Strawflowers": (75, 30), "Sweet Alyssum": (15, 30),
 "Sweet Corn": (200, 45), "Tomatillo": (120, 75),
 "Beets": (25, 25), "Carrots": (30, 15), "Horseradish": (75, 60),
 "Parsnips": (60, 20), "Radishes": (15, 10), "Rutabagas": (30, 30), "Turnips": (25, 25),
 "Strawberry Vine (ornamental)": (30, 150),
}

# --------------------------------------------------------------- categories
# `vegetable` and `cucurbit` existed in the enum but nothing used them; the
# rest was a free-for-all (leaf amaranth filed under flower, tomatillo under
# other, sweet peas — an ornamental and toxic to boot — filed as a legume crop).
CATEGORY = {
 "Amaranth (Leaf type)": "leafyGreen",
 "Sweet Potatoes": "root",            # Convolvulaceae, not a nightshade
 "Tomatillo": "nightshade",
 "Salsify": "root",
 "Okra": "vegetable", "Sweet Corn": "vegetable", "Asparagus": "vegetable",
 "Artichokes (Globe)": "vegetable", "Rhubarb": "vegetable",
 "Strawberry Vine (ornamental)": "flower",   # ornamental vine, not a fruit crop
 "Sweet Peas": "flower",                      # Lathyrus odoratus: ornamental
 "Bee Balm": "flower",
 # foliage ornamentals are not flowers
 "Ferns": "other", "Hostas": "other", "Caladiums": "other",
 "Coral Bells (Heuchera)": "other", "Dusty Miller": "other", "Snow-in-Summer": "other",
 # remaining ornamentals currently parked in "other"
 "Bachelor's Buttons": "flower", "Calendula": "flower", "Coneflowers (Echinacea)": "flower",
 "Coreopsis": "flower", "Cornflowers": "flower", "Goldenrod": "flower",
 "Hyacinths": "flower", "Ironweed": "flower", "Liatris": "flower", "Lilies": "flower",
 "Peonies": "flower", "Roses": "flower", "Snowdrops": "flower", "Statice": "flower",
 "Strawflowers": "flower", "Sweet Alyssum": "flower", "Tulips": "flower",
 "Sedums": "flower", "Yarrow": "flower",
}

# ------------------------------------------------------------- agronomic
# Days-to-maturity / depth corrections. Asparagus at 48 days was the worst:
# it is a three-year crop, and 48 days is a radish.
DAYS_TO_MATURE = {"Asparagus": 1095, "Rhubarb": 300, "Beets": 55}
DEPTH = {"Sweet Potatoes": 10.0}   # was 0.0 — slips are set ~10 cm down
HARVEST_WINDOW = {
 "Asparagus": "Year 3+: April-June (do not harvest years 1-2)",
 "Beets": "50-70 days",
}
FROST = {"Swiss Chard": "moderateFrost"}   # chard is half-hardy, not tender
SUN = {"Bok Choy": "fullSun"}
MOISTURE = {}

# ------------------------------------------------------------- sow timing
# (sowOffset, directSowOffset, transplantOffset)
#   sowOffset         days of indoor start-up BEFORE transplanting out (0 = not sown indoors)
#   directSowOffset   signed days vs. last frost for direct sowing (- before, + after)
#   transplantOffset  signed days vs. last frost to set transplants out (- before, + after)
TIMING = {
 # --- warm-season transplants: start indoors, set out AFTER the frost
 "Tomatoes":            (63, 0, 14),
 "Peppers (Bell/Chili)": (77, 0, 14),
 "Eggplant":            (77, 0, 21),
 "Tomatillo":           (56, 0, 14),
 # --- cool-season transplants: go in BEFORE the frost
 "Broccoli":            (45, 0, -14),
 "Cauliflower":         (45, 0, -14),
 "Cabbage":             (49, 0, -14),
 "Brussels Sprouts":    (56, 0, -7),
 "Chinese Cabbage (Napa)": (42, 0, -14),
 # --- cool-season greens: direct sow, well before the frost
 "Lettuce":             (0, -21, 0),
 "Spinach":             (0, -30, 0),
 "Bok Choy":            (0, -21, 0),
 "Kale":                (0, -21, 0),
 "Collards":            (0, -21, 0),
 "Kohlrabi":            (0, -21, 0),
 "Mustard Greens":      (0, -21, 0),
 "Chicory (Endive/Escarole)": (0, -21, 0),
 "Swiss Chard":         (0, -14, 0),
 # --- roots
 "Carrots":             (0, -21, 0), "Beets": (0, -21, 0), "Radishes": (0, -21, 0),
 "Turnips":             (0, -21, 0), "Rutabagas": (0, -21, 0), "Parsnips": (0, -14, 0),
 "Salsify":             (0, -21, 0),
 # --- legumes
 "Peas (Green/Snap)":   (0, -21, 0), "Fava Beans": (0, -21, 0),
 "Sweet Peas":          (0, -21, 0),
 "Green Beans (Bush)":  (0, 14, 0), "Green Beans (Pole)": (0, 14, 0),
 "Lima Beans":          (0, 21, 0), "Soybeans": (0, 14, 0),
 # --- alliums
 "Onions":              (70, 0, -21),   # seeds indoors ~10 wks; sets 3 wks early
 "Leeks":               (95, 0, -14),
 "Garlic":              (0, -30, 0),    # cloves go in fall, not spring
 # --- warm-season direct sow: strictly AFTER the frost
 "Sweet Corn":          (0, 14, 0),
 "Cucumbers":           (0, 14, 0),
 "Melons (Cantaloupe/Honeydew)": (0, 21, 0),
 "Watermelons":         (0, 21, 0),
 "Summer Squash (Zucchini)": (0, 14, 0),
 "Winter Squash (Butternut)": (0, 14, 0),
 "Pumpkins":            (0, 14, 0),
 "Okra":                (0, 21, 0),
 "Sweet Potatoes":      (0, 21, 0),     # slips need warm soil
 "Potatoes":            (0, -21, 0),    # tubers in 2-3 wks before the frost
 # --- perennials (crowns/roots/divisions, not seed)
 "Asparagus":           (0, -14, 0), "Rhubarb": (0, -21, 0),
 "Horseradish":         (0, -21, 0), "Artichokes (Globe)": (0, 14, 0),
}

# Planting-type text that decides `sowMethod`: anything without "direct sow"
# is treated as an indoor start, so cool-season greens that Kansas growers
# direct-sow had to say so.
SOW_TEXT = {
 "Lettuce": "Direct sow 3 weeks before last frost; succession every 2 weeks",
 "Spinach": "Direct sow 4 weeks before last frost; also a fall crop",
 "Kale": "Direct sow 3 weeks before last frost",
 "Collards": "Direct sow 3 weeks before last frost",
 "Kohlrabi": "Direct sow 3 weeks before last frost",
 "Mustard Greens": "Direct sow 3 weeks before last frost; succession",
 "Bok Choy": "Direct sow 3 weeks before last frost",
 "Swiss Chard": "Direct sow 2 weeks before last frost",
 "Chicory (Endive/Escarole)": "Direct sow 3 weeks before last frost",
 "Carrots": "Direct sow 3 weeks before last frost; keep seeded until germinated",
 "Beets": "Direct sow 3 weeks before last frost; succession every 2 weeks",
 "Turnips": "Direct sow 3 weeks before last frost",
 "Rutabagas": "Direct sow 3 weeks before last frost",
 "Parsnips": "Direct sow 2 weeks before last frost (slow germination)",
 "Salsify": "Direct sow 3 weeks before last frost",
 "Peas (Green/Snap)": "Direct sow 3 weeks before last frost",
 "Fava Beans": "Direct sow 3 weeks before last frost",
 "Sweet Peas": "Direct sow 3 weeks before last frost (hardy annual)",
 "Green Beans (Bush)": "Direct sow 2 weeks after last frost (soil > 60 F)",
 "Green Beans (Pole)": "Direct sow 2 weeks after last frost (soil > 60 F)",
 "Lima Beans": "Direct sow 3 weeks after last frost",
 "Soybeans": "Direct sow 2 weeks after last frost",
 "Sweet Corn": "Direct sow 2 weeks after last frost (soil > 60 F); succession",
 "Cucumbers": "Direct sow 2 weeks after last frost",
 "Melons (Cantaloupe/Honeydew)": "Direct sow 3 weeks after last frost",
 "Watermelons": "Direct sow 3 weeks after last frost",
 "Summer Squash (Zucchini)": "Direct sow 2 weeks after last frost",
 "Winter Squash (Butternut)": "Direct sow 2 weeks after last frost",
 "Pumpkins": "Direct sow 2 weeks after last frost",
 "Okra": "Direct sow 3 weeks after last frost",
 "Potatoes": "Plant seed pieces 3 weeks before last frost",
 "Sweet Potatoes": "Plant slips 3 weeks after last frost",
 "Garlic": "Plant cloves 4-5 weeks before ground freezes (fall)",
 "Onions": "Start seeds indoors 10 weeks before last frost, or plant sets 3 weeks before",
 "Leeks": "Start seeds indoors 13-14 weeks before last frost",
 "Tomatoes": "Start indoors 9 weeks before last frost; set out after frost",
 "Peppers (Bell/Chili)": "Start indoors 11 weeks before last frost",
 "Eggplant": "Start indoors 11 weeks before last frost; needs the warmest soil",
 "Tomatillo": "Start indoors 8 weeks before last frost",
 "Broccoli": "Start indoors 6-7 weeks before last frost; set out before it",
 "Cauliflower": "Start indoors 6-7 weeks before last frost; set out before it",
 "Cabbage": "Start indoors 7 weeks before last frost",
 "Brussels Sprouts": "Start indoors 8 weeks before last frost",
 "Chinese Cabbage (Napa)": "Direct sow or start indoors 6 weeks before last frost",
 "Asparagus": "Plant crowns 2 weeks before last frost; no harvest for 3 years",
 "Rhubarb": "Plant crowns 3 weeks before last frost",
 "Horseradish": "Plant root cuttings 3 weeks before last frost",
 "Artichokes (Globe)": "Set out crowns 2 weeks after last frost",
}


def main():
    with open(PATH) as fh:
        doc = json.load(fh)
    rows = doc["varieties"]
    by_name = {r["name"]: r for r in rows}
    missing = [n for n in list(GEOMETRY) + list(CATEGORY) + list(TIMING) if n not in by_name]
    if missing:
        sys.exit(f"unknown names in the fix tables: {sorted(set(missing))}")

    log = collections.Counter()
    for r in rows:
        n = r["name"]
        if n in GEOMETRY and (r["matureHeight"], r["matureWidth"]) != GEOMETRY[n]:
            r["matureHeight"], r["matureWidth"] = GEOMETRY[n]; log["geometry"] += 1
        if n in CATEGORY and r["category"] != CATEGORY[n]:
            r["category"] = CATEGORY[n]; log["category"] += 1
        if n in DAYS_TO_MATURE and r["daysToMature"] != DAYS_TO_MATURE[n]:
            r["daysToMature"] = DAYS_TO_MATURE[n]; log["daysToMature"] += 1
        if n in DEPTH and r["depth"] != DEPTH[n]:
            r["depth"] = DEPTH[n]; log["depth"] += 1
        if n in HARVEST_WINDOW and r["harvestWindow"] != HARVEST_WINDOW[n]:
            r["harvestWindow"] = HARVEST_WINDOW[n]; log["harvestWindow"] += 1
        if n in FROST and r["frostTolerance"] != FROST[n]:
            r["frostTolerance"] = FROST[n]; log["frost"] += 1
        if n in SUN and r["sunReq"] != SUN[n]:
            r["sunReq"] = SUN[n]; log["sun"] += 1
        if n in TIMING:
            sow, ds, tr = TIMING[n]
            if (r["sowOffset"], r["transplantOffset"]) != (sow, tr):
                log["timing"] += 1
            r["sowOffset"], r["transplantOffset"] = sow, tr
            r["directSowOffset"] = ds
        else:
            r.setdefault("directSowOffset", 0)
        if n in SOW_TEXT and r.get("sowStart") != SOW_TEXT[n]:
            r["sowStart"] = SOW_TEXT[n]; log["sowStart"] += 1

    doc["version"] = "2.1.0"
    doc["plantCount"] = len(rows)
    doc["lastUpdated"] = "2026-12-18"
    with open(PATH, "w") as fh:
        json.dump(doc, fh, indent=2, ensure_ascii=False)
        fh.write("\n")
    print("applied:", dict(log))
    print("rows:", len(rows), "| version", doc["version"])


if __name__ == "__main__":
    main()
