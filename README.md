# Kansas Garden Planner (3D Garden Planner)

iOS app for planning garden beds: LiDAR/manual yard scanning, surface-zone painting,
plant placement against a bundled plant database, planting calendar, tasks,
harvest tracking, journal, season planning (rotation, watering, pollinators,
harvest forecast, garden health score), weather-driven garden reminders, and
preserve-and-store recipes for what you actually harvest.

- **Stack:** SwiftUI + SwiftData + CloudKit (private DB), ARKit scene depth
- **Bundle:** `com.josephwoods.GardenPlanner` · **Team:** `2LFBN27WK8` · **iOS 17+**
- **Plant database:** **159 varieties** (dataset v2.2.0), bundled as `plants.json`
- **Current release:** **2.4.0 (build 13)** — shipped 2026-12-18. Built and
  uploaded via the `beta` lane, then distributed via `BUILD_NUMBER=13 fastlane
  distribute` — build 13 is in the external group (woodzieman@gmail.com) and
  submitted for Beta App Review. It ships the three unshipped commits
  (plant-timing model v2.1.0, planting seasons v2.2.0, audit pass #2) plus
  the preservation library, task library, and scan-mesh preview.
- **Tests:** **259 green, 0 failures** across 14 files in `GardenPlannerTests` —
  verified 2026-12-17 (iPhone 18 Pro simulator, Xcode 27.2)

## 🌱 Garden Reminders (shipped in 2.3.0)

Weather-driven "what to do in the garden" reminders: start-seeds dates from the
seed packets you've scanned, harden-off / transplant-out gates per plant, and
frost protection — all built from a daily-polled 16-day Open-Meteo forecast and
shifted by an El Niño / La Niña toggle plus a per-garden day fine-tune.
Surfaces at **Track → Reminders**, mirrors its settings into Settings, feeds
the Track tab badge, and schedules local notifications (a dismissed or snoozed
reminder never re-fires). The engine is a set of pure functions over the
forecast snapshot, covered by `ReminderEngineTests` without a device, a
network, or a database.

## 🥫 Preservation, task library, scan mesh (shipped in build 13)

Three features, committed in `7fbb13f` and shipped in TestFlight build 13:

- **Preservation library** — a curated catalog of preserve-and-store recipes
  (canning, freezing, fermenting, drying) keyed to real varieties, reachable from
  plant detail. Templates ship with the app as plain value types, so they never
  collide with — or need a CloudKit migration for — the user's own records.
- **Task library** — a one-tap catalog of the seasonal jobs a garden actually
  needs (testing pH, hardening off seedlings, curing onions), ten categories of
  five, reachable from Tasks. Tapping a template *makes* a `TaskItem`.
- **Scan mesh preview** — renders a scan's persisted heightmap and convex hull.

All three are wired into their parent views (verified by reference, not by eye).

## Repo layout

| Path | What |
|---|---|
| `GardenPlanner/` | Xcode project — app + `GardenPlannerTests` |
| `TODO.md` | Living status: *Blocked on you* items + scoped engineering tasks |
| `CODE_AUDIT.md` | Canonical code audit (2026-12-16); resolution status appended at the end |
| `CODE_AUDIT_2026-12-17*.md` | Pass #1 and pass #2 of the 2026-12-17 re-audit (findings N1–N6, 10 improvements) |
| `GUI_AUDIT.md` | GUI audit; resolution status appended at the end (§6) |
| `PLAN.md` | Product plan & market context (historical reference) |
| `docs/` | `AppStoreConnect_Checklist.md`, marketing/privacy pages, `docs/archive/` (superseded session docs) |
| `fastlane/` | `beta` lane (gym → pilot); `output/` holds the staged archive + dSYM (gitignored — keep the dSYMs for crash symbolication) |
| `build_for_testflight.sh` | One-shot build/export script (pre-fastlane) |

## Build & test

```bash
cd GardenPlanner
xcodebuild -project GardenPlanner.xcodeproj -scheme GardenPlanner \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test   # or `build`
```

Last verified run: **259 tests, 0 failures, `** TEST SUCCEEDED **`, exit 0**
(2026-12-17, iPhone 18 Pro simulator, Xcode 27.2). CI
(`.github/workflows/ci.yml`) runs the same suite on `macos-latest` for every
push/PR.

> **Never pass `CODE_SIGNING_ALLOWED=NO`.** It strips the CloudKit entitlement,
> the test host crashes on launch, and the run reports a misleading result. This
> has now cost real time twice; the suite needs a properly signed host.

## TestFlight upload (fastlane)

The `beta` lane (in `fastlane/Fastfile`) does everything headlessly:
`ensure_git_status_clean` → `increment_build_number` → `gym` (archive + export)
→ `pilot` (upload, internal testing).

```bash
HOME=/Users/josephwoods fastlane beta   # from the repo root
```

> **⚠️ Note for agent/CI terminals:** terminals spawned by Unsloth Studio
> override `HOME` to the project folder, which hides the login keychain from
> `security`/`codesign` — archiving then fails with "no identity found" even
> though the Apple Distribution certificate is fine. Prefix the command with
> `HOME=/Users/josephwoods` as above. In a normal Terminal.app session this is
> not needed.

**API key config** — `fastlane/app_store_connect_api_key.json` (gitignored,
never commit):

```json
{ "key_id": "<KEY_ID>", "issuer_id": "<ASC issuer UUID>", "key": "/Users/josephwoods/.private/keys/AuthKey_<KEY_ID>.p8" }
```

- The **Issuer ID** is the UUID from App Store Connect → *Users and Access* →
  *Integrations* → *App Store Connect API*. It is **not** the team ID — putting
  the team ID there causes a silent 401 at upload time.
- The current key lives **outside** the repo (`~/.private/keys/`). The two
  `AuthKey_*.p8` files that were once committed at the repo root still exist in
  git history — **revoke them** in the portal if you haven't.
- Signing is automatic (`CODE_SIGN_STYLE = Automatic`); the App Store
  distribution profile is Xcode-managed and valid to Sep 2027.
- Upload artifacts (`GardenPlanner.ipa`, `*.dSYM.zip`) are gitignored — keep
  the dSYMs (`fastlane/output/`, `.asc/artifacts/`) for crash symbolication.
- `ITSAppUsesNonExemptEncryption` is now set in the project (the app uses only
  exempt encryption), so future uploads won't hit the "Missing Compliance"
  prompt.
