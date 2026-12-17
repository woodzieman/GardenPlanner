# Kansas Garden Planner (3D Garden Planner)

iOS app for planning garden beds: LiDAR/manual yard scanning, surface-zone painting,
plant placement against a bundled plant database, planting calendar, tasks,
harvest tracking, journal, season planning (rotation, watering, pollinators,
harvest forecast, garden health score), and weather-driven garden reminders.

- **Stack:** SwiftUI + SwiftData + CloudKit (private DB), ARKit scene depth
- **Bundle:** `com.josephwoods.GardenPlanner` · **Team:** `2LFBN27WK8` · **iOS 17+**
- **Current release:** 2.3.0 (build 10) — staged, build green. The only thing
  blocking the TestFlight upload is a fresh App Store Connect API key
  (TODO.md → *Blocked on you*).
- **Tests:** **153 green** across 10 files in `GardenPlannerTests` —
  verified 2026-12-17 (iPhone 17 simulator, Xcode 27.2)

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

## Repo layout

| Path | What |
|---|---|
| `GardenPlanner/` | Xcode project — app + `GardenPlannerTests` |
| `TODO.md` | Living status: *Blocked on you* items + scoped engineering tasks |
| `CODE_AUDIT.md` | Canonical code audit (2026-12-16); resolution status appended at the end |
| `GUI_AUDIT.md` | GUI audit; resolution status appended at the end (§6) |
| `PLAN.md` | Product plan & market context (historical reference) |
| `docs/` | `AppStoreConnect_Checklist.md`, marketing/privacy pages, `docs/archive/` (superseded session docs) |
| `fastlane/` | `beta` lane (gym → pilot); `output/` holds the staged archive + dSYM (gitignored — keep the dSYMs for crash symbolication) |
| `build_for_testflight.sh` | One-shot build/export script (pre-fastlane) |

## Build & test

```bash
cd GardenPlanner
xcodebuild -project GardenPlanner.xcodeproj -scheme GardenPlanner \
  -destination 'platform=iOS Simulator,name=iPhone 17' test   # or `build`
```

Last verified run: **153 tests, 0 failures** (2026-12-17, iPhone 17 simulator,
Xcode 27.2). CI (`.github/workflows/ci.yml`) runs the same suite on
`macos-latest` for every push/PR.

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
