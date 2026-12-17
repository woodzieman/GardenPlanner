# Kansas Garden Planner — Code Audit

Generated 2026-12-16. Scope: **69 Swift files, ~15,080 LOC** — main target 54 files / ~12,100 LOC, test target 8 files / ~1,440 LOC (102 test methods), spike project 6 files / ~1,530 LOC, plus a root `sdprobe.swift` stub. No Metal kernels. Built with Xcode 27.2 / iOS 27.2 SDK; deployment target **iOS 17.0**.

**Build ground truth:** the committed HEAD tree (`3b174dc`) builds **green with zero Swift warnings** (verified via clean `xcodebuild` build; the only tool note is the benign `appintentsmetadataprocessor` one). The working tree carries an **uncommitted "Garden Reminders" feature** (4 new source files + 1 new test file, plus edits to 6 tracked files, +252/−7) that currently **fails to compile** — `xcodebuild` exits 65 with 3+ errors. Every line cited below was verified by reading the file. No code changes were made.

This file overwrites the previous audit snapshot (2026-10-11, tracked in git if you need the old version).

---

## 1. Executive summary

Top items to address, in priority order:

1. **[High] Working tree fails to compile** — §5.1 — `Services/ReminderEngine.swift:430,584` and `Services/ReminderScheduler.swift:176`. The uncommitted Garden Reminders feature has 3+ compile errors; nothing builds, no test can run, and the feature cannot be committed in this state.
2. **[High] App Store Connect API private keys sit in the repo root** — §6.1 — `AuthKey_8X3D9HVL4K.p8`, `AuthKey_QN34L3674Y.p8`. Verified never committed (git history and the export tarball are clean), but master keys for the Apple developer account live in a directory that is actively zipped and shared.
3. **[High] iOS 18+ date-formatting API used against an iOS 17 target** — §4.1 — `Services/ReminderEngine.swift:430` (`.year(.omitted)`). The rest of the app already uses the legal `.formatted(date:time:)` API; the new code should too.
4. **[Medium] Silent fallbacks mask data failures** — §5.2 — `Services/PlantDatabaseService.swift:34-56` falls back to 8 demo plants with no user-visible signal; this exact pattern previously hid a broken 121-variety database.
5. **[Medium] Geocode helper + 19-city table duplicated verbatim in two files** — §9.1 — `Services/WateringPlanService.swift:133-163` vs `Views/WeatherView.swift:209-253`; a third inline `CLGeocoder` call in `Views/ScanCaptureView.swift:202`.
6. **[Medium] Per-frame Task allocation hops non-Sendable ARFrame data to the main actor during LiDAR capture** — §3.2, §7.2 — `Scanning/LiDARScanner.swift:55-57, 500-505`.
7. **[Medium] Fire-and-forget unstructured Tasks with no cancellation or debounce** — §3.1 — every `.onChange`/`.onAppear` in the reminders, weather, settings, and scanning surfaces spawns a detached refresh Task.
8. **[Medium] The 24 new ReminderEngine tests have never run; 12 services have no dedicated test file** — §9.5.
9. **[Medium] Legacy observability: zero `@Observable`, four `ObservableObject` singletons, 20 `@Published`** — §4.2, §8.1.
10. **[Low] Repo-root artifact sprawl** — §9.6 — `scratch/`, `output/` (duplicate .ipa/.dSYM), a 154 KB export tarball, a 1.7 MB .ipa, a 2.5 MB dSYM zip, and the signing keys from item 2 all sit next to the source.

---

## 2. Quick wins (≤30 min each)

- **Fix the three compile errors** — `Services/ReminderEngine.swift:430` (use the legal `.formatted(date: .abbreviated, time: .omitted)` API that `Services/FrostDateService.swift:160-168` already uses), `Services/ReminderEngine.swift:584` (pass `day.date`, not `day`), `Services/ReminderScheduler.swift:176` (loop over `requests` calling `add(_:withCompletionHandler:)` — no plural API exists). This also unblocks the 24 never-run tests.
- **Move the two `AuthKey_*.p8` keys out of the repo** (e.g., `~/.private/keys`; `.gitignore` already reserves a `private_keys/` entry) and point the fastlane config at absolute paths — §6.1.
- **Delete `scratch/` and `output/` contents** (asc_check.py, mkjwt.js/py, prof.plist, tests_220.log, duplicate .ipa/.dSYM) and the stale root artifacts (`sdprobe.swift`, export tarball) — §9.6.
- **Add `ITSAppUsesNonExemptEncryption = false`** to the generated Info.plist via project settings — ends the export-compliance prompt on every upload (the app uses HTTPS only) — §6.2.
- **Share one cached `DateFormatter`** for the `yyyy-MM-dd` day key instead of constructing one per call — `Services/WeatherService.swift:267-273, 298-301` — §7.1.
- **Extract the 19-city geocode table into one shared source** and delete the duplicate in `WeatherView` — §9.1.

---

## 3. Concurrency

### 3.1 Unstructured fire-and-forget Tasks with no cancellation or debounce
- **Location:** `GardenPlanner.swift:99-102` (scenePhase → `Task { await pollWeatherReminders() }`), `Views/RemindersView.swift:62-73` (three `.onChange` handlers each spawning `Task { await refresh() }` / `Task { await resyncNotifications() }`), `Views/RemindersView.swift:353,360,366` (dismiss/snooze), `Views/SettingsView.swift:110-119, 208-212` (onChange/onAppear → Task), `Views/ScanCaptureView.swift:77-78, 104-108, 128-143, 150`
- **What:** Every settings change or scene transition spawns a detached Task from the view layer; no task handles are retained, nothing is cancelled when views disappear or scenes change, and overlapping `refresh()` calls can interleave at their `await` suspension points (last-writer-wins on the `@Published` state).
- **Why:** Rapid toggling (climate-phase / extra-shift steppers, the notifications toggle, pull-to-refresh) causes overlapping polls and resyncs whose results can apply out of order, and work continues after the view is gone.
- **Action:** Prefer `.task(id:)` modifiers tied to view lifetime, or give `ForecastStore`/`ReminderCoordinator` a coalescing token (an actor that serializes refreshes); cancel in-flight polling on scene-phase changes.
- **Severity:** Medium

### 3.2 ARFrame data crosses isolation boundaries via per-frame Task allocation
- **Location:** `Scanning/LiDARScanner.swift:55-57` (sessionDelegate forwarder: `Task { @MainActor in self?.handleFrame(frame) }`), `:500-505` (buffered-points hop)
- **What:** The non-isolated `ARSessionDelegate` callback captures non-Sendable `ARFrame`/`CVPixelBuffer` data into a freshly allocated Task per frame to hop onto the `@MainActor` scanner.
- **Why:** Unbounded Task allocation at camera frame rate (15–60 Hz) adds scheduling overhead during capture, and point-cloud accumulation runs on the UI thread; the pattern is a strict-concurrency error under Swift 6 language mode.
- **Action:** Accumulate points on a dedicated serial collector (actor or background queue) and publish snapshots on a throttle; do per-frame work on the delegate queue, not the main actor.
- **Severity:** Medium

### 3.3 Global mutable state without isolation
- **Location:** `GardenPlanner.swift:673-678` (`nonisolated(unsafe) static var cloudKitSyncDegraded`), `Services/ReminderScheduler.swift:7-103` (`ReminderSettings` UserDefaults-backed statics: climatePhase, extraShiftDays, notificationsEnabled, reminderHour, leadDays, horizonDays, dismiss/snooze keys), `Utilities/DesignSystem.swift:73-83` (`GardenSelection.load/save`)
- **What:** Shared mutable singleton state is read and written from multiple contexts with no synchronization; `nonisolated(unsafe)` explicitly opts out of Sendable checking.
- **Why:** A data race is possible if a background task reads settings while the main actor writes them, and `nonisolated(unsafe)` hides that from the compiler.
- **Action:** Mark these stores `@MainActor`-isolated (all call sites already are main-actor), or migrate to an actor-backed settings store; drop `nonisolated(unsafe)` in favor of a `MainActor`-isolated global.
- **Severity:** Low

---

## 4. API modernity

### 4.1 iOS 18+ date-formatting API used against an iOS 17 target (build-breaking)
- **Location:** `Services/ReminderEngine.swift:429-431` — `shortDate(_:)` uses `date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().year(.omitted))`; the compiler rejects `.year(.omitted)` at 430:88 with *"'omitted' is only available in iOS 18 or newer"*
- **What:** The new Reminders code uses a compositional Date-formatting API whose `.omitted` member requires iOS 18, but the deployment target is 17.0.
- **Why:** Build-breaking today (`xcodebuild` exits 65), and the same code would be a runtime availability crash on iOS 17 devices even if it compiled.
- **Action:** Use the legal API the rest of the app already uses — `.formatted(date: .abbreviated, time: .omitted)` (`Services/FrostDateService.swift:160, 164, 168`) or an explicit `DateFormatter` (`Services/WeatherService.swift:268-273`) — or guard with `#available` and provide an iOS 17 fallback.
- **Severity:** High

### 4.2 Zero `@Observable` usage; the entire observability layer is legacy `ObservableObject`/`@Published`
- **Location:** 4 files — `Scanning/LiDARScanner.swift:21-23`, `Services/ForecastStore.swift:17-31`, `Services/ReminderScheduler.swift:188-190` (`ReminderStatus`), `Services/BarcodeScannerService.swift:6-8`; 20 `@Published` declarations; `@ObservedObject` at `GardenPlanner.swift:117`, `Views/TrackView.swift:10`, and other view call sites
- **What:** The project targets iOS 17+ (where the Observation framework is available) but uses only the legacy `ObservableObject` pattern; the new Reminders feature continues the pattern (`ForecastStore`, `ReminderStatus`).
- **Why:** `@Published` invalidates the whole view on any change, while `@Observable` tracks per-property access and re-renders only what changed.
- **Action:** Migrate the four singletons to `@Observable` with `@Bindable` at call sites; new code should lead the migration.
- **Severity:** Medium

---

## 5. Bugs / logic errors

### 5.1 Working tree fails to compile: 3 errors in the uncommitted Garden Reminders feature
- **Location:** `Services/ReminderEngine.swift:430` (iOS 18+ `.year(.omitted)` availability — see §4.1), `Services/ReminderEngine.swift:584` (type mismatch: `dayGap(from: start, to: day, calendar: cal)` passes a `WeatherService.DailyForecast` where a `Date` is expected — line 585 right below correctly uses `day.date`), `Services/ReminderScheduler.swift:176` (`center.add(requests)` passes an `[UNNotificationRequest]` built at lines 152-172, but `UNUserNotificationCenter` only offers per-request `add(_:withCompletionHandler:)` — no plural API exists)
- **What:** `xcodebuild` exits 65 with 3+ errors; the compiler aborts early, so additional errors may be hidden behind these.
- **Why:** The tree is RED — no build, no tests, no archive; the feature cannot be committed or shipped in this state, and the 24 new tests have never executed.
- **Action:** Fix the three call sites, then run the full suite (102 methods across 8 test files) before committing.
- **Severity:** High

### 5.2 Silent fallbacks mask data failures
- **Location:** `Services/PlantDatabaseService.swift:34-56` (missing or undecodable `plants.json` → silently falls back to `demoVarieties`; the only signal is a `#if DEBUG` print), `Services/BarcodeMatcherService.swift:27-33` (`modelContext.save()` errors caught with a DEBUG-only print — invisible in release)
- **What:** User-facing data failures degrade silently: the plant database falls back to 8 demo varieties with no user-visible signal, and seed-record save failures are invisible in release builds.
- **Why:** This exact pattern previously masked two data/schema mismatches that broke the 121-variety database (per `README.md`/`HANDOFF_NEXT_SESSION.md`) and went undetected until a runtime console investigation.
- **Action:** Surface degradation the way the app already does for CloudKit (the `cloudKitSyncDegraded` flag + Settings → Sync UI, `GardenPlanner.swift:677` + `Views/SettingsView.swift:145-167`): add a similarly visible "plant database degraded" state, and log save failures via `os.Logger` (release-visible) instead of DEBUG-only `print`.
- **Severity:** Medium

### 5.3 Notification-authorization failure is silent, with no denied-state recovery path
- **Location:** `Services/ReminderScheduler.swift:129-135` (`requestAuthorization` catch returns `false` — the error is swallowed), `:138-144` (`sync` guard returns silently when unauthorized; `notificationsEnabled` off → `removeAllPendingNotificationRequests` and return)
- **What:** When notification permission is denied or the request throws, the reminders feature silently does nothing — no logging, no UI state explaining why reminders never fire.
- **Why:** A user can toggle notifications on in Reminders/Settings and see nothing happen; once denied, the system never re-prompts, so the only recovery is the iOS Settings app — which the UI never directs users to.
- **Action:** Track the authorization state (`.notDetermined`/`.denied`/`.authorized`) and, when denied, show guidance with a shortcut to the app's iOS Settings (`UIApplication.openSettingsURLString`); log denials/exceptions via `os.Logger`.
- **Severity:** Medium

### 5.4 `removeAllPendingNotificationRequests` before re-adding: reminders lost if the process is killed mid-resync
- **Location:** `Services/ReminderScheduler.swift:141-144, 175-176`
- **What:** Each sync wipes every pending notification, then re-adds; if the process is killed between remove and add — or an individual `add` fails (no completion handler is consulted) — scheduled reminders are silently lost until the next foreground poll.
- **Why:** Notification loss is invisible to both the user and the app.
- **Action:** Use a diff-based resync (compute the desired set, remove only stale identifiers, add only new/changed ones) and consult each `add` completion handler to log failures.
- **Severity:** Low

### 5.5 `try!` in preview code
- **Location:** `Views/SeasonHistoryView.swift:200` — `try! ModelContainer(for: Garden.self)` inside `#Preview`
- **What:** A force-try in a preview container construction.
- **Why:** If the container fails to build, the preview/debug session crashes instead of showing an error — and the pattern tempts copy-paste into production code.
- **Action:** Use a preview-container helper that fails gracefully, matching the multi-tier fallback already in `GardenPlanner.swift:29-70`.
- **Severity:** Low

### 5.6 Force-unwraps on guarded `.last`/`.first` (fragile pattern)
- **Location:** `GardenPlanner.swift:627` (`sorted.last!` after a `guard scans.count >= 2` two lines above), `Services/ReminderEngine.swift:655` (`risky.last!.date` after `if risky.count > 1`)
- **What:** Force-unwrap on array access that is safe today only because of an adjacent count guard.
- **Why:** The guard and the unwrap are in different scopes; a future edit that moves or removes the guard turns a clean change into a runtime crash.
- **Action:** Use explicit indexing (`sorted[sorted.count - 1]`) or `guard let` bindings instead of force-unwrap.
- **Severity:** Low

---

## 6. Security

### 6.1 App Store Connect API private keys in the working-tree root
- **Location:** Repo root: `AuthKey_8X3D9HVL4K.p8`, `AuthKey_QN34L3674Y.p8` (both verified as real EC private keys — `-----BEGIN PRIVATE KEY-----` PKCS#8 headers), plus a generated `fastlane/app_store_connect_api_key.json` (206 B, mode 600) alongside the tracked `.sample.json`
- **What:** Master keys for the Apple developer account — granting API access to App Store Connect (upload, manage builds/testers, pull metadata) — sit in a directory that also produces committed artifacts (export tarball, .ipa, .dSYM.zip at root).
- **Why:** Verified never committed: `git ls-files` shows only the `.sample.json`; `git log --all -- '*.p8'` is empty; the 2026-11-19 export tarball contains zero key material. `.gitignore` covers `*.p8`, `AuthKey_*.p8`, and the real json. But the protection is purely local: anyone with disk access to this folder — or one `tar -czf` without exclusion rules — bundles the keys.
- **Action:** Move keys out of the repo (e.g., `~/.private/keys`; `.gitignore` already reserves a `private_keys/` entry), reference them by absolute path in the fastlane config, or store them in the keychain; rotate via the App Store Connect portal if this folder was ever shared or zipped elsewhere.
- **Severity:** High

### 6.2 Missing export-compliance key
- **Location:** Generated Info.plist (`GENERATE_INFOPLIST_FILE = YES`; the `INFOPLIST_KEY_*` build settings in `project.pbxproj` contain no `ITSAppUsesNonExemptEncryption` entry — verified by grep)
- **What:** Every upload triggers an export-compliance prompt (README confirms a "Missing Compliance" banner in App Store Connect).
- **Why:** The app uses HTTPS only (exempt encryption), so the answer is "No" — but it should be declared once in the project rather than answered per upload.
- **Action:** Add `ITSAppUsesNonExemptEncryption = false` via project settings.
- **Severity:** Low

### 6.3 Location-adjacent cache data in plaintext UserDefaults
- **Location:** `Services/ForecastStore.swift:24-25` (cache key `"forecast.dailyCache.v1"`), `:101-113` (`restoreCache`/`saveCache` archive the user's location string + 16-day forecast into UserDefaults)
- **What:** The user's garden city (from Profile) and the forecast cache are persisted unencrypted in the app's preferences plist.
- **Why:** UserDefaults is the wrong home for a cache (not evictable, included in device backups by default, readable by anyone with device access); city-level location is quasi-PII.
- **Action:** Move the cache to Caches/ (evictable, excluded from backups) or Application Support, keyed by location.
- **Severity:** Low

**Positive note:** the entitlements file is minimal and correct (CloudKit container only — no push, background-modes, Photos, or Health keys), and the camera/location usage strings are present via generated Info.plist keys (`NSCameraUsageDescription`, `NSLocationWhenInUseUsageDescription`).

---

## 7. Performance

### 7.1 `DateFormatter` constructed per call in the `DailyForecast` identity
- **Location:** `Services/WeatherService.swift:262-274` (`var id: String { Self.dayKey(date, ...) }`, and `dayKey` builds a fresh `DateFormatter` at 267-273), `:298-301` (a second per-parse formatter inside `dailyForecast`)
- **What:** Two independent `DateFormatter` construction sites in the weather-parsing path; `dayKey` is the identity used for cache keys, dedupe, and reminder identifiers.
- **Why:** `DateFormatter` is expensive to construct, and building one per identity computation (per day × per garden × per reminder evaluation) is wasted work on the main actor.
- **Action:** A single shared static formatter (the pattern `Utilities/GardenMapExporter.swift:78-83` already uses) inside a `DateFormatting` utility.
- **Severity:** Medium

### 7.2 Per-frame Task allocation and main-actor point-cloud accumulation
- **Location:** `Scanning/LiDARScanner.swift:55-57, 500-505`
- **What:** Each ARFrame is forwarded via a newly allocated Task that hops onto the main actor, where accumulation runs on the UI thread.
- **Why:** At 15–60 Hz capture, per-frame Task allocation plus main-actor scheduling competes with SwiftUI rendering; a slow UI thread delays frame handling, which delays the UI thread.
- **Action:** Accumulate on a serial background collector and publish snapshots on a throttle — the `pointCloud` property is already published only once at the end ("avoids O(n) copy churn per frame", line 28 comment); extend that discipline to the intermediate buffer.
- **Severity:** Medium

### 7.3 Synchronous UserDefaults I/O on the main actor during refresh
- **Location:** `Services/ForecastStore.swift:44-57` (refresh path), `:101-113` (`saveCache` encodes + writes on every refresh; `restoreCache` runs in `init` on first access)
- **What:** Cache restore/save runs synchronously on the main actor inside the `@MainActor` singleton, constructed on first view access.
- **Why:** The payload is small (16 days × 6 fields), so impact is minor — but it is disk I/O on the render thread on every foreground refresh.
- **Action:** Move encode/decode off the main actor (a background task), or accept given the size — documented here for completeness.
- **Severity:** Low

### 7.4 O(n) badge/filter scans over full collections per render
- **Location:** `GardenPlanner.swift:120-127` (`MainTabView.overdueTaskCount`), `Views/TrackView.swift:12-28` (`dueTaskCount`, `readyHarvestCount`)
- **What:** Computed properties scan all tasks/gardens/plants on every body evaluation.
- **Why:** The datasets are small (personal gardens), so impact is minor — the pattern becomes real as journal/harvest records grow.
- **Action:** Pre-compute counts in the store, or cache per poll cycle.
- **Severity:** Low

---

## 8. SwiftUI / UI

### 8.1 Legacy observable-singleton pattern in views
- **Location:** `GardenPlanner.swift:117`, `Views/TrackView.swift:10` (`@ObservedObject private var reminderStatus = ReminderStatus.shared`), plus the `ForecastStore` and `BarcodeScannerService` consumers
- **What:** Views subscribe to `@MainActor ObservableObject` singletons via `@ObservedObject`.
- **Why:** `@Published` invalidates the entire view on any change, and the singleton is constructed on first access — `ForecastStore.init` runs a synchronous UserDefaults read (`restoreCache`) on the main thread during view initialization.
- **Action:** Migrate to `@Observable` + `@Bindable` (cross-ref §4.2); construct stores lazily off the render path.
- **Severity:** Medium

### 8.2 Preview container construction uses `try!`
- **Location:** `Views/SeasonHistoryView.swift:200` (cross-ref §5.5)
- **What:** A force-try in `#Preview` code crashes the debug session instead of showing an error if container construction fails.
- **Why:** Previews are developer-facing, but the pattern tempts copy-paste into production code.
- **Action:** Use a shared preview-container helper with a graceful fallback.
- **Severity:** Low

### 8.3 Accessibility support is sparse (spot-check)
- **Location:** The only explicit `.accessibilityLabel` found in the spot-checked views is `Views/RemindersView.swift:51` ("Refresh the forecast"); icon-only buttons elsewhere rely on default labels, and custom-drawn surfaces (map editor, scan preview) have no accessibility semantics.
- **What:** VoiceOver users cannot reliably operate icon-only controls, and Dynamic Type / large-text layouts are untested.
- **Why:** Standard App Review and usability baseline.
- **Action:** Label icon-only buttons, group related controls, and test with VoiceOver at the largest accessibility text sizes.
- **Severity:** Low

---

## 9. Dead code / duplication / refactor

### 9.1 Geocode helper + 19-city table duplicated verbatim
- **Locations:** `Services/WateringPlanService.swift:133-163` (an `extension WeatherService` with `static func geocode` — the shared helper lives inside the *watering* file), `Views/WeatherView.swift:209-253` (private `geocodeLocation` with the **same** 19-city table: `"kansas": (39.0, -98.5)` … `"lincoln": (40.8, -96.7)`), `Views/ScanCaptureView.swift:202` (a third inline `CLGeocoder` call)
- **What:** Three separate geocode wrappers; two embed an identical hardcoded city→coordinate table (~20 lines of copy-paste data each).
- **Why:** A geocode fix must be applied in two places or the copies drift — the 2026-12-16 audit fix ("removed silent Kansas default") had to touch both.
- **Action:** Extract one `Geocoding` utility (move the `WeatherService` extension out of `WateringPlanService.swift` into its own file) and have all callers use it.
- **Severity:** Medium

### 9.2 Open-Meteo API client duplicated inside `WeatherService`
- **Locations:** `Services/WeatherService.swift:38-71` (`forecast()`, 7-day) vs `:281-329` (`dailyForecast()`, 16-day)
- **What:** Two near-identical URL-build → `URLSession.shared.data(from:)` → `JSONSerialization` → per-array parsing pipelines, with slightly different query strings and response shapes.
- **Why:** A change to the endpoint, params, or parsing (or adding retry/timeout) must be applied twice.
- **Action:** Extract one private `fetchOpenMeteo(query:)` returning the raw daily dictionary, then two thin mappers.
- **Severity:** Medium

### 9.3 Spike project is a diverged fork of the scanning stack
- **Locations:** `GardenPlannerSpike/` (6 files, ~1,530 LOC): `Scanning/LiDARScanner.swift` (405 lines vs the main app's 564 — the spike lacks the `@MainActor`/CoreLocation refinements), `Views/ScanCaptureView.swift` (~216 vs 320 lines), `Views/ScanMapView.swift` (367 lines), plus `Scanning/Geometry2DProjection.swift` and `Scanning/PointCloudProcessor.swift` — both **deleted from the main target** in the 2026-12-16 re-run (RERUN §16) but still present here, and `GardenPlannerSpike.swift`
- **What:** Two versions of the same algorithms that have since diverged in both directions.
- **Why:** Fixes to RANSAC/ground-plane math land in only one copy; the spike's purpose (Phase 0 feasibility, per `README.spike.md`/`SPIKE_GATE.md`) is long past.
- **Action:** Delete `GardenPlannerSpike/` (or archive it to a branch) once the main scanner is confirmed stable on a LiDAR device.
- **Severity:** Medium

### 9.4 Oversized files (>350 LOC) and split proposals
- `Services/ReminderEngine.swift` (**744**) — split into `ClimatePhase`/ENSO (lines 13-100), the date/window math, and the reminder-building/copy layer. **Severity:** Medium
- `GardenPlanner.swift` (**705**) — move `AppState`/device diagnostics (673-705) to `Utilities/DeviceDiagnostics.swift`; leave only the `@main App`. **Severity:** Medium
- `Scanning/LiDARScanner.swift` (**564**) — split capture (ARKit session, `checkCapabilities` 244-249, `timestamp()` 251-255) from map math (plane fit/projection), the latter belonging with `GroundOrientation.swift`. **Severity:** Medium
- `GardenPlannerTests/ReminderEngineTests.swift` (**428**) — split per responsibility (ENSO shifts vs reminder generation vs notification copy). **Severity:** Low
- Borderline (378-412): `Views/RemindersView.swift`, `Views/SettingsView.swift`, `Models/VarietyModel.swift` (405 — model/view-model split candidate), `Services/WeatherService.swift` (347). **Severity:** Low

### 9.5 Test coverage gaps
- **Location:** `GardenPlannerTests/` holds 8 files / 1,436 LOC / 102 test methods: FeatureServices (16), FrostDateService (10), GardenExport (5), Geometry (10), GroundOrientation (20), PlanBlock (7), ReminderEngine (24), WeatherService (10)
- **What:** No dedicated test files exist for: `ForecastStore`, `ReminderScheduler`, `PlantDatabaseService`, `BarcodeScannerService`, `BarcodeMatcherService`, `CompanionPlantService`, `PollinatorService`, `RotationPlannerService`, `SeasonService`, `WateringPlanService`, `GardenHealthService`, `GardenMapExporter`.
- **Why:** The newest, least-reviewed code (the entire Reminders feature: 744+273+378+120 lines) ships with only `ReminderEngine` covered — and those 24 tests have never executed because the tree is RED.
- **Action:** Get the build green, run the suite, then add tests for `ReminderScheduler` and `ForecastStore` (both pure logic, trivially unit-testable).
- **Severity:** Medium

### 9.6 Repo-root artifact sprawl
- **Location:** Root: `scratch/` (asc_check.py, mkjwt.js/py, prof.plist, tests_220.log, ipa_check/), `output/` (duplicate `GardenPlanner.ipa` + `.app.dSYM.zip`), `GardenPlanner-Export-20261119-143200.tar.gz` (154 KB), `GardenPlanner.ipa` (1.7 MB), `GardenPlanner.app.dSYM.zip` (2.5 MB), `sdprobe.swift` (gitignored), `MyMultiLabelImageClassifier.mlproj/`, and the two `.p8` keys (see §6.1)
- **What:** Build artifacts, signing keys, scratch scripts, and export packages all sit next to the source.
- **Why:** `.gitignore` covers most (`*.ipa`, `*.dSYM.zip`, `scratch/`, `GardenPlanner-Export-*.tar.gz`, `sdprobe.swift`, `*.mlproj/`) — but `output/` has no explicit entry (covered only by the wildcards), and the mere presence of keys in this directory is the risk described in §6.1.
- **Action:** Delete `scratch/` and `output/` contents and the stale root artifacts; add an explicit `output/` entry to `.gitignore`.
- **Severity:** Low

### 9.7 Magic constants
- Open-Meteo URL strings inline twice: `Services/WeatherService.swift:40, 284` — name the base URL once.
- 1.2× drip-line waste factor: `Services/WateringPlanService.swift:126`.
- 1024 px / JPEG 0.6: `Views/JournalView.swift:235-246` (`compressForCloudKit`).
- Latitude 39.0 ("the app's home turf"): `Scanning/GroundOrientation.swift:68`; solstice day constants 172/355: `:71-72`.
- Cache TTL 12 h + version string: `Services/ForecastStore.swift:22-25`.
- `maxScheduled = 24`: `Services/ReminderScheduler.swift:115`.
- **Severity:** Low

---

## 10. Cross-cutting recommendations

Patterns worth applying repo-wide rather than one finding at a time:

1. **Establish a shared utilities layer (formatting, geocoding, units).** Four `DateFormatter` construction sites, two geocode implementations with a verbatim-duplicated city table, and two Open-Meteo fetchers all point at the same absence of shared helpers (§4.1, §7.1, §9.1, §9.2).
2. **Fail loudly on degradation.** The app already has one good pattern — the `cloudKitSyncDegraded` flag with a Settings → Sync UI (`GardenPlanner.swift:677`, `Views/SettingsView.swift:145-167`). Extend that discipline to the plant-database fallback (§5.2) and notification-authorization state (§5.3) instead of degrading silently.
3. **Structured concurrency at the view layer.** Replace fire-and-forget Tasks from `.onChange`/`.onAppear` with `.task(id:)`/task handles, and give `ForecastStore`/`ReminderCoordinator` a coalescing token so overlapping refreshes cannot interleave (§3.1, §3.2).
4. **Migrate observability to `@Observable`.** Four `ObservableObject` singletons + 20 `@Published`; the Observation framework is available at the iOS 17 target and gives per-property invalidation (§4.2, §8.1).
5. **Keep the tree green between sessions.** The 2026-12-16 re-run doc recorded a green build, then uncommitted feature code broke it (3 errors) and 24 tests went unrun. A one-line `xcodebuild` check before marking a session complete would have caught this; the README already documents the build command.
6. **Single source of truth for location data.** The 19-city table exists in two files (§9.1), and the profile location string is re-geocoded on every view launch; centralize geocoding behind one utility with named defaults.

---

## 11. What was NOT audited

- **Algorithmic correctness** of the RANSAC/ground-plane fitting, solar geometry, and shoelace area math (unit tests exist — `GeometryTests`, `GroundOrientationTests` — but none were run; the tree cannot build).
- **Whether the 102 tests actually pass** — no test was executed during this audit because the working tree fails to compile.
- **ARKit/AVFoundation session lifecycle on real devices** (no LiDAR hardware available in this environment) and CloudKit sync behavior on real devices (needs two iCloud-signed-in devices, per `HANDOFF_NEXT_SESSION.md`).
- **Build settings / scheme configuration** beyond what is visible in `project.pbxproj`; fastlane lanes (`Fastfile`/`Gymfile`); `.github` CI workflows; `.asc/` and `.fastlane/` configuration internals.
- **Third-party dependency internals** — the app has no SPM/CocoaPods dependencies (fastlane Ruby gems only, not inspected).
- **Localization and string catalogs** — all strings are hardcoded US English; wording was not assessed.
- **Accessibility and Dynamic Type** beyond the spot-check in §8.3 (no VoiceOver or largest-text runs).
- **`GardenPlannerSpike/` internals** beyond the duplication note in §9.3.
- **App Store metadata / ASO** and the export-compliance UI flow.

---

## 12. Verification

Spot-check pattern: open Xcode, command-click the `path:line` reference in this report — it should land on the cited line. For the High findings, here are the exact lines that prove the claim:

- **§5.1 / §4.1** — open `GardenPlanner/GardenPlanner/Services/ReminderEngine.swift`, lines `429-431`: `shortDate(_:)` chains `.year(.omitted)` (the compiler error lands at 430:88). Lines `582-585`: `dayGap(from: start, to: day, …)` where `day` is a `DailyForecast` (line 585 correctly uses `day.date`). Open `Services/ReminderScheduler.swift`, line `176`: `center.add(requests)` where `requests` is `[UNNotificationRequest]` built at lines 152-172 — no plural API exists.
- **§6.1** — run `head -2 AuthKey_8X3D9HVL4K.p8` (shows `-----BEGIN PRIVATE KEY-----`), `git ls-files | grep p8` (only `fastlane/app_store_connect_api_key.sample.json` is tracked), `git log --all -- '*.p8'` (empty), and `tar -tzf GardenPlanner-Export-20261119-143200.tar.gz | grep -c p8` (0).
- **§3.2** — open `GardenPlanner/GardenPlanner/Scanning/LiDARScanner.swift`, lines `55-57`: the `Task { @MainActor in self?.handleFrame(frame) }` hop inside the `sessionDelegate` forwarder.
- **§7.1** — open `Services/WeatherService.swift`, lines `267-273`: `let formatter = DateFormatter()` inside `dayKey`, called from the `id` computed property at line 263.
- **§9.1** — open `Services/WateringPlanService.swift:139-163` and `Views/WeatherView.swift:212-253` side by side: the same 19-entry `cityMap` literal appears in both files.

If any finding doesn't reproduce when you visit the line, ping me with the specific reference and I'll re-investigate.
---

## Resolution status (appended 2026-12-17, session 4)

This audit's findings were remediated across the 2026-12-16/17 sessions:
security fixes (§6), quick wins (§2), notification/Task/badge fixes (§3, §7),
fail-loud banners (§5), geocode/URL dedup (§9.1–9.2), test-suite build-out
(§9.5 — 102 → 153 tests), and spike removal (§9.3, session 4).

Still open, scoped in `TODO.md`: §3.2 (LiDAR serial collector — ships with the
LiDAR-device pass), §4.2/§8.1 (`@Observable` migration), §8.3 remainder
(canvas/scan-preview semantics + VoiceOver pass), §9.4 (file splits).
Accepted as-is with documented rationale: §3.3 remainder (`nonisolated(unsafe)`
— revisit with Swift 6), §7.3 (launch-time sync), §7.4 (badge scan).
