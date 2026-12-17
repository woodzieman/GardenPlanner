# Kansas Garden Planner (3D Garden Planner)

iOS app for planning garden beds: LiDAR/manual yard scanning, surface-zone painting,
plant placement against a 121-variety plant database, planting calendar, tasks,
harvest tracking, journal, and season planning (rotation, watering, pollinators,
harvest forecast, garden health score).

- **Stack:** SwiftUI + SwiftData + CloudKit (private DB), ARKit scene depth
- **Bundle:** `com.josephwoods.GardenPlanner` · **Team:** `2LFBN27WK8` · **iOS 17+**
- **Current release:** 2.2.0 (build 9) — built, signed, TestFlight-ready; upload pending a fresh App Store Connect API key (see BETA_BUILD_STATUS.md)
- **Tests:** **102 green** across 8 files in `GardenPlannerTests` — verified 2026-12-17 with 0 failures

## 🌱 Garden Reminders (uncommitted — build green, 102/102 tests green)

Weather-driven "what to do in the garden" reminders: start-seeds dates from the
seed packets you've scanned, harden-off / transplant-out gates per plant, and
frost protection — all built from a daily-polled 16-day Open-Meteo forecast and
shifted by an El Niño / La Niña toggle plus a per-garden day fine-tune. Surfaces
at **Track → Reminders**, mirrors its settings into Settings, and feeds the Track
tab badge.

- **New:** `Services/ForecastStore.swift`, `Services/ReminderEngine.swift`,
  `Services/ReminderScheduler.swift`, `Views/RemindersView.swift`,
  `GardenPlannerTests/ReminderEngineTests.swift` (24 tests)
- **Edited:** `GardenPlanner.swift`, `Services/WeatherService.swift`,
  `Views/SettingsView.swift`, `Views/TrackView.swift`, `project.pbxproj`

The engine is a set of pure functions (frost-date math, weather gates, reminder
keys), so the whole feature is covered by the 24 `ReminderEngineTests` without a
device, a network, or a database. Notifications are scheduled per-request through
the async `UNUserNotificationCenter` API with each failure logged, and a
dismissed or snoozed reminder is never re-fired.

### Remaining work

The full prioritized checklist lives in **[TODO.md](TODO.md)** — it is the
canonical list, verified against the tree on 2026-12-17. In short:

- **Ship:** commit the feature, bump to 2.3.0 (build 10), get a fresh App Store
  Connect API key (the only thing blocking upload — every local `.p8` returns
  `401 NOT_AUTHORIZED`, see BETA_BUILD_STATUS.md), and add
  `ITSAppUsesNonExemptEncryption` to the generated Info.plist.
- **Security:** move the two `AuthKey_*.p8` keys out of the repo root, and move
  the location-keyed forecast cache out of plaintext UserDefaults.
- **Audit fixes:** the notification re-sync window, fire-and-forget Tasks,
  per-frame LiDAR Task allocation, O(n) badge scans, and accessibility labels
  (see TODO.md §3 for the full list with file references).
- **Modernize:** migrate the four `ObservableObject` singletons to `@Observable`,
  dedupe the Open-Meteo client, and split the oversized files.
- **Test:** `ReminderScheduler`, `ForecastStore`, and ten more services have no
  dedicated test files yet.

## Build & test

```bash
cd GardenPlanner
xcodebuild -project GardenPlanner.xcodeproj -scheme GardenPlanner \
  -destination 'platform=iOS Simulator,name=iPhone 17' test   # or `build`
```

Last verified run: **102 tests, 0 failures** (2026-12-17, iPhone 17 simulator,
Xcode 27.2).

## TestFlight upload (fastlane)

The `beta` lane (in `fastlane/Fastfile`) does everything headlessly:
`ensure_git_status_clean` → `increment_build_number` → `gym` (archive + export)
→ `pilot` (upload, internal testing).

```bash
HOME=/Users/josephwoods fastlane beta   # from the repo root
```

> **⚠️ Note for agent/CI terminals (learned 2026-12-16):** terminals spawned by
> Unsloth Studio override `HOME` to the project folder. That hides the login
> keychain from `security`/`codesign`, so archiving fails with
> "no identity found" even though the Apple Distribution certificate is fine.
> Prefix the command with `HOME=/Users/josephwoods` (as above). In a normal
> Terminal.app session this is not needed.

**API key config** — `fastlane/app_store_connect_api_key.json` (gitignored, never commit):

```json
{ "key_id": "QN34L3674Y", "issuer_id": "<ASC issuer UUID>", "key": "/abs/path/AuthKey_QN34L3674Y.p8" }
```

- The **Issuer ID** is a UUID from App Store Connect → *Users and Access* →
  *Integrations* → *App Store Connect API*. (It is **not** the team ID — putting
  the team ID there causes a silent 401 at upload time.)
- Signing is automatic (`CODE_SIGN_STYLE = Automatic`); the App Store distribution
  profile is Xcode-managed and currently valid to Sep 2027.
- Upload artifacts (`GardenPlanner.ipa`, `GardenPlanner.app.dSYM.zip`) are
  gitignored — keep the dSYM around for crash symbolication.
- After each upload, check App Store Connect for a **Missing Compliance** banner
  (`ITSAppUsesNonExemptEncryption` is not yet in the generated Info.plist; the
  app uses only exempt encryption, so it's a one-click answer — but adding the
  key to the project would end the prompt for good).