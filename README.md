# Kansas Garden Planner (3D Garden Planner)

iOS app for planning garden beds: LiDAR/manual yard scanning, surface-zone painting,
plant placement against a bundled plant database, planting calendar, tasks,
harvest tracking, journal, season planning (rotation, watering, pollinators,
harvest forecast, garden health score), weather-driven garden reminders, and
preserve-and-store recipes for what you actually harvest.

- **Stack:** SwiftUI + SwiftData + CloudKit (private DB), ARKit scene depth
- **Bundle:** `com.josephwoods.GardenPlanner` · **Team:** `2LFBN27WK8` · **iOS 26+** (one version behind iOS 27) · **Swift 6** language mode
- **Plant database:** **159 varieties** (dataset v2.2.0), bundled as `plants.json`
- **Current release:** **2.4.2 (build 16)** — uploaded to App Store Connect/TestFlight
  on 2026-12-24; App Store Connect reports `VALID`. Build 15 was shipped the
  same day; build 14 was shipped 2026-12-18; build 13 was distributed to the
  external TestFlight group.
- **Release contents:** live capture mesh/distance film (`7ad5509`), scan-pipeline
  fixes (`309a632`), file splits/CI/localization (`bcdc15c`), improvement batch
  (`abc7f5f`), and release build fixes (`16f5781`, `b66e44d`, `e75aff3`).
  **Tests:** **315 green, 0 failures** across
  18 files in `GardenPlannerTests` — verified 2026-12-25 (iPhone 18 Pro simulator,
  Xcode 27.3, iOS 26 floor / Swift 6). Physical LiDAR validation remains pending.
  **In development (unreleased):** Today dashboard, scan-boundary editing
  before Make Zone, health recommendations + per-bed watering tasks, Spanish
  localization, and the iOS 26 / Swift 6 migration.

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
The preservation data was later split by family (nine `Preservation*Data.swift`
tables + recipe factory extensions) with no behavior change.

## 📐 Scanning (updated 2026-12-24, shipped in build 16)

The depth unprojection only produced sane points under an identity projection
matrix; on real hardware it returned ~0.2 m for a 2 m depth. It now unprojects
the pixel ray and rescales to the measured depth. Scans also became garden
areas: `ScanZoneFactory` turns a scan's boundary into an editable zone, and
saved scans can be re-viewed (3D mesh / 2D map) from Garden Detail or Layout.
During capture, a bounded point-cloud snapshot now drives a provisional live
3D mesh and a translucent distance film; the final processed mesh remains the
authoritative, persisted result. Physical LiDAR validation is still pending.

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
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' test   # or `build`
```

Last verified run: **315 tests, 0 failures, `** TEST SUCCEEDED **`, exit 0**
(2026-12-25, iPhone 18 Pro simulator, Xcode 27.3). CI
(`.github/workflows/ci.yml`) runs the same suite on `macos-latest` for every
push/PR, with Xcode pinned to the 27/26 lines and a guard that the executed
count matches the defined test count.

> **Never pass `CODE_SIGNING_ALLOWED=NO` alone.** It strips the CloudKit
> entitlement and the test host crashes on launch. Unsigned runs (CI) must
> also pass `SWIFT_ACTIVE_COMPILATION_CONDITIONS=CI_UNSIGNED`, which makes
> `ContainerSetup` skip the CloudKit tier and use local-only storage. Signed
> builds need neither flag.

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
- The current key lives **outside** the repo (`~/.private/keys/`). Whether any
  `AuthKey_*.p8` files were ever committed could not be confirmed from git
  history (no `.p8` path appears in any commit) — **confirm and revoke any
  old keys** in the portal if you haven't.
- Signing is automatic (`CODE_SIGN_STYLE = Automatic`); the App Store
  distribution profile is Xcode-managed and valid to Sep 2027.
- Upload artifacts (`GardenPlanner.ipa`, `*.dSYM.zip`) are gitignored — keep
  the dSYMs (`fastlane/output/`, `.asc/artifacts/`) for crash symbolication.
- `ITSAppUsesNonExemptEncryption` is now set in the project (the app uses only
  exempt encryption), so future uploads won't hit the "Missing Compliance"
  prompt.
