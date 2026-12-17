# Garden Planner — TODO

> **Verified 2026-12-17:** build green · tests **102/102** (iPhone 17 simulator,
> Xcode 27.2). Every item below was re-verified against the current tree; audit
> findings already fixed are listed in the table at the bottom, not above.
> Source: `CODE_AUDIT.md` (2026-12-16) + this session's fixes.

## Status snapshot

| Area | State |
|---|---|
| Build & tests | ✅ Green — 102/102 across 8 test files |
| Garden Reminders feature | 🟡 Code complete, **uncommitted** (5 new files + 10 tracked edits) |
| Release | 2.2.0 (build 9) · next planned: 2.3.0 (build 10) |
| TestFlight upload | 🔴 Blocked — every local `.p8` returns `401 NOT_AUTHORIZED` (see BETA_BUILD_STATUS.md) |

---

## 1. Ship the Reminders feature

- [ ] **Commit + push** — the entire feature is uncommitted. Last commit: `3b174dc`
      (ground orientation & shade). New files: `ForecastStore.swift`,
      `ReminderEngine.swift`, `ReminderScheduler.swift`, `RemindersView.swift`,
      `ReminderEngineTests.swift`; edited: `GardenPlanner.swift`, `WeatherService.swift`,
      `SettingsView.swift`, `TrackView.swift`, `project.pbxproj`, and 6 more.
- [ ] **Bump to 2.3.0 (build 10)** — `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`
      in `project.pbxproj` (currently 2.2.0 / 9).
- [ ] **Get a fresh App Store Connect API key** and point
      `fastlane/app_store_connect_api_key.json` at its absolute path — this is the
      only thing blocking the TestFlight upload.
- [ ] **Add `ITSAppUsesNonExemptEncryption = false`** to the generated Info.plist via
      project settings (audit §6.2) — ends the export-compliance prompt on every
      upload. The app uses HTTPS only, so the answer is "No".
- [ ] **Decide on background refresh** — `ForecastStore` polls on launch/foreground
      only. True background polling needs Background Modes +
      `BGTaskSchedulerPermittedIdentifiers`, which the generated Info.plist can't
      express; notifications are pre-scheduled `horizonDays` (10) ahead so they
      still arrive with the app closed.
- [ ] **Expose the hidden tuning knobs** — `ReminderSettings.reminderHour`,
      `.leadDays` and `.horizonDays` are persisted and used by the scheduler but
      have no UI (verified: the only mention in the interface is a read-only
      "reminders arrive at N:00 each morning" label in RemindersView). Either
      expose them in Settings or drop the dead knobs.

## 2. Security & privacy

- [ ] **Move the two `AuthKey_*.p8` keys out of the repo root** (audit §6.1,
      **High**) — e.g. to `~/.private/keys` or the keychain, referenced by absolute
      path in the fastlane config. `.gitignore` already reserves a `private_keys/`
      entry. Rotate via the App Store Connect portal if this folder was ever shared
      or zipped. Verified never committed, but the folder is actively zipped/shared.
- [ ] **Move the forecast cache out of plaintext UserDefaults** (audit §6.3) —
      `ForecastStore.swift:24` (`"forecast.dailyCache.v1"`) archives the user's
      garden city + 16-day forecast into the prefs plist (backed up by default,
      not evictable). Move to Caches/ keyed by location.

## 3. Audit fixes — behavior & performance

- [ ] **§5.4** — `removeAllPendingNotificationRequests()` before re-adding:
      reminders are lost if the process is killed mid-resync
      (`ReminderScheduler.swift`). Add the new set first, or re-add on launch.
- [ ] **§5.2 (remainder)** — `PlantDatabaseService.isDegraded` is set on fallback
      and read by SettingsView, but the audit's ask was the same treatment as
      `cloudKitSyncDegraded`: a visible banner, not just a settings row. Also
      verify the `BarcodeMatcherService` save-error result (`SeedRecordSaveResult`)
      is surfaced in the UI, not only logged.
- [ ] **§3.1** — Fire-and-forget `Task { await refresh() }` with no cancellation
      or debounce: 6 call sites in `RemindersView.swift` alone, plus
      `SettingsView.swift` and `ScanCaptureView.swift`. Replace with
      `.task(id:)` / task handles per audit §10.3.
- [ ] **§3.2 / §7.2** — `LiDARScanner.swift`: each ARFrame is forwarded via a
      newly allocated Task that hops onto the main actor, where accumulation runs
      on the UI thread (15–60 Hz). Accumulate on a serial background collector
      and publish throttled snapshots.
- [ ] **§3.3** — Global mutable state without isolation: audit the singleton
      surfaces (`ForecastStore`, `ReminderStatus`, `PlantDatabaseService`,
      `BarcodeScannerService`).
- [ ] **§7.3** — Synchronous UserDefaults I/O on the main actor during refresh
      (`ForecastStore.saveCache`/`restoreCache`): move encode/decode off the main
      actor, or document the acceptance (payload is small).
- [ ] **§7.4** — O(n) badge/filter scans per render (`GardenPlanner.swift`
      `overdueTaskCount`; `TrackView.swift` `dueTaskCount` /
      `readyHarvestCount`): pre-compute counts in the store or cache per poll cycle.
- [ ] **§8.3** — Accessibility: icon-only buttons rely on default labels;
      custom-drawn surfaces (map editor, scan preview) have no semantics. Label
      controls, group related ones, and test with VoiceOver at the largest text sizes.

## 4. Modernization & refactor

- [ ] **§4.2 / §8.1** — Migrate the four `ObservableObject` singletons
      (`LiDARScanner`, `ForecastStore`, `ReminderStatus`,
      `BarcodeScannerService`; 20 `@Published` declarations) to `@Observable` +
      `@Bindable` at call sites.
- [ ] **§9.2** — Dedupe the Open-Meteo client: `WeatherService.swift` carries
      `forecast()` (7-day, line 145) and `dailyForecast()` (16-day, line 368) as
      near-identical URL→`URLSession`→`JSONSerialization` pipelines. Extract one
      private `fetchOpenMeteo(query:)` returning the raw daily dictionary, then two
      thin mappers.
- [ ] **§9.4** — Split oversized files (>350 LOC): `ReminderEngine.swift` (750),
      `GardenPlanner.swift` (708), `Scanning/LiDARScanner.swift` (564),
      `SettingsView.swift` (425), `WeatherService.swift` (424),
      `RemindersView.swift` (394). Audit §9.4 has per-file split proposals.
- [ ] **§9.3** — Delete or archive `GardenPlannerSpike/` (~1,530 LOC, a diverged
      fork of the scanning stack) once the main scanner is confirmed stable on a
      LiDAR device.
- [ ] **§9.7** — Magic constants: every constant the audit named is now a named
      constant (`baseURL`, `maxCacheAge`, `dripLineWasteFactor`,
      `cloudKitPhotoMaxPixelSize`, `cloudKitPhotoJPEGQuality`, `defaultLatitude`,
      solstice days, `maxScheduled`). Sweep for any new ones introduced since.

## 5. Housekeeping

- [ ] **§9.6** — Delete `scratch/` and `output/` contents and the stale root
      artifacts: `GardenPlanner-Export-20261119-143200.tar.gz`,
      `GardenPlanner.ipa`, `GardenPlanner.app.dSYM.zip`, `sdprobe.swift`,
      `MyMultiLabelImageClassifier.mlproj/`. Add an explicit `output/` entry to
      `.gitignore` (currently covered only by wildcards).
- [ ] **Consolidate the duplicate docs at root** — `CODE_AUDIT.md` plus
      `CODE_AUDIT_2026-12-16.md`, `CODE_AUDIT_2026-12-16_RERUN.md`,
      `AUDIT_RERUN_COMPLETE.txt`, `HANDOFF_NEXT_SESSION.md`,
      `SESSION_COMPLETE_2026-12-16.md`, `TEST_TARGET_PLAN.md`,
      `GUI_IMPROVEMENTS_2026-12-16.md`, `IDEAS_2026-12-16.md`,
      `BETA_BUILD_STATUS.md`. Keep one canonical audit + one living TODO (this
      file) and archive the rest. *(Needs your call on what to keep.)*

## 6. Test coverage gaps (audit §9.5)

- [ ] **`ReminderScheduler` + `ForecastStore`** — the audit's top additions: both
      are pure logic, trivially unit-testable, and currently have no dedicated test
      file.
- [ ] Ten more services with no dedicated tests: `PlantDatabaseService`,
      `BarcodeScannerService`, `BarcodeMatcherService`, `CompanionPlantService`,
      `PollinatorService`, `RotationPlannerService`, `SeasonService`,
      `WateringPlanService`, `GardenHealthService`, `GardenMapExporter`.

---

## Already fixed (verified 2026-12-17)

| Audit item | Where the fix lives |
|---|---|
| §4.1 / §5.1 compile errors (3) | `shortDate(_:)` now uses the iOS 17-legal `.formatted(date:time:)` API; the scheduler loops per-request through the async `add(_:withCompletionHandler:)` form and logs each failure |
| §5.3 silent authorization failure | `RemindersView` shows denied / not-determined recovery guidance (`NotificationStatus` state) |
| §5.5 / §8.2 `try!` in previews | No `try!` anywhere in the app (verified by grep) |
| §5.6 force-unwraps on `.first`/`.last` | Gone — guarded access and explicit indexing (verified by grep) |
| §7.1 per-call `DateFormatter` | `WeatherService` caches its `yyyy-MM-dd` day-key formatter |
| §9.1 duplicated geocode table | The 19-city table now exists only in `WeatherService` (verified by grep) |