#!/usr/bin/env python3
"""Tag every plants.json row with a planting season (dataset v2.2.0).

Why: v2.1.0 made every timing offset relative to the *spring* last frost.
Autumn plantings — garlic, spring bulbs, lily-of-the-valley pips — had no
way to be scheduled in the fall, so the app would nudge you to plant tulips
in April. The model now carries `plantingSeason`:

  spring    planted in spring; offsets run from the LAST spring frost (default)
  fall      planted in autumn; offsets run from the FIRST fall frost
  evergreen planted in spring OR fall; scheduled from spring, the autumn
            option stays in the sowing note

Fall offsets are signed days relative to the first fall frost (negative =
before it):

  -30  garlic — its note says "4-5 weeks before ground freezes"; for the cold
         zones the app targets that lands in early-to-mid October, and earlier
         is the safe bias for a crop that must root before winter. Keeps the
         value v2.1.0 already carried.
  -14  bulbs / pips — about two weeks before first frost, i.e. the canonical
         Oct-Nov bulb window for zones 4-7.

Idempotent: rerunning is a no-op. Run after plant_db_audit_fix.py and
plant_db_add_varieties.py.
"""
import datetime
import json
import pathlib
import re
import sys

P = pathlib.Path(__file__).resolve().parent.parent / "GardenPlanner" / "GardenPlanner" / "plants.json"

# name -> directSowOffset (days relative to FIRST fall frost; negative = before)
FALL = {
    "Garlic": -30,
    "Tulips": -14,
    "Daffodils": -14,
    "Hyacinths": -14,
    "Lilies": -14,
    "Saffron Crocus": -14,
    "Snowdrops": -14,
    "Lily of the Valley": -14,
}

# "Plant in spring or fall" rows — scheduled from spring; autumn stays an option.
EVERGREEN = [
    "Bachelor's Buttons", "Bleeding Heart", "Borage", "Butterfly Weed",
    "Calendula", "California Poppy", "Clematis", "Coral Bells (Heuchera)",
    "Cornflowers", "Corydalis", "Daylilies", "Ferns", "Goldenrod", "Hostas",
    "Hydrangeas", "Larkspur", "Lilacs", "Love-in-a-Mist", "Peonies", "Sedums",
]

# Spring is the planting season; the note mentions autumn only as a second chance.
SPRING_WITH_FALL_NOTE = [
    "Spinach",                  # "also a fall crop"
    "Italian Parsley",          # "overseed in fall for winter greens"
    "Coneflowers (Echinacea)",  # indoor start primary; "or direct sow fall"
]

FALL_HINT = re.compile(r"\b(fall|autumn)\b", re.I)


def main() -> int:
    with open(P) as fh:
        d = json.load(fh)
    rows = d["varieties"]
    by_name = {r["name"]: r for r in rows}

    missing = [n for n in list(FALL) + EVERGREEN + SPRING_WITH_FALL_NOTE if n not in by_name]
    if missing:
        print(f"FAIL: names not in dataset: {missing}")
        return 1

    # Safety net: every row whose notes mention fall/autumn must be an explicit
    # decision above — no silent misclassifications when new rows are added.
    unclassified = [
        r["name"] for r in rows
        if FALL_HINT.search((r.get("sowStart") or "") + " " + (r.get("plantingType") or ""))
        and r["name"] not in list(FALL) + EVERGREEN + SPRING_WITH_FALL_NOTE
    ]
    if unclassified:
        print(f"FAIL: fall/autumn hints without an explicit season decision: {unclassified}")
        return 1

    changed = {"fall": [], "evergreen": [], "spring": [], "offset": []}
    for r in rows:
        name = r["name"]
        if name in FALL:
            season, offset = "fall", FALL[name]
        elif name in EVERGREEN:
            season, offset = "evergreen", None
        else:
            season, offset = "spring", None

        if r.get("plantingSeason") != season:
            changed[season].append(name)
        if offset is not None and r.get("directSowOffset") != offset:
            changed["offset"].append(f"{name}: {r.get('directSowOffset')} -> {offset}")
            r["directSowOffset"] = offset

        # Rebuild the row so `plantingSeason` sits right after `transplantOffset`.
        rebuilt = {}
        for k, v in r.items():
            rebuilt[k] = v
            if k == "transplantOffset":
                rebuilt["plantingSeason"] = season
        if "plantingSeason" not in rebuilt:  # row had no transplantOffset (defensive)
            rebuilt["plantingSeason"] = season
        r.clear()
        r.update(rebuilt)

    d["version"] = "2.2.0"
    d["lastUpdated"] = datetime.date.today().isoformat()
    if "v2.2.0" not in d["source"]:
        d["source"] += "; v2.2.0 adds planting seasons — fall plantings anchor to the first frost"

    # Validation pass before writing.
    problems = []
    for r in rows:
        if r.get("plantingSeason") not in ("spring", "fall", "evergreen"):
            problems.append(f"{r['name']}: bad season {r.get('plantingSeason')!r}")
        if r["plantingSeason"] == "fall":
            if not isinstance(r.get("directSowOffset"), int):
                problems.append(f"{r['name']}: fall row without a directSowOffset")
            hint = ((r.get("sowStart") or "") + " " + (r.get("plantingType") or "")).lower()
            if "start indoors" in hint:
                problems.append(f"{r['name']}: fall row that starts indoors")
    if problems:
        print("FAIL:\n  " + "\n  ".join(problems))
        return 1

    with open(P, "w") as fh:
        fh.write(json.dumps(d, indent=2) + "\n")

    print(f"OK: {len(rows)} rows, version {d['version']}")
    print(f"  fall:      {len(changed['fall'])} retagged {changed['fall']}")
    print(f"  evergreen: {len(changed['evergreen'])} retagged {changed['evergreen']}")
    if changed["spring"]:
        print(f"  spring:    {len(changed['spring'])} tagged (was untagged)")
    print(f"  offsets:   {changed['offset'] or 'unchanged'}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
