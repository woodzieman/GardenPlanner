# Garden Planner — Code Audit (December 2026)

**Date:** 2026-12-16 · **Supersedes:** `CODE_AUDIT.md` (2026-10-11), which is kept for its §-references embedded in code comments.

**Scope:** All 41 Swift files (~8,157 LOC) in the `GardenPlanner` target + `GardenPlannerSpike` (~1,533 LOC), plus pbxproj/entitlements/Info.plist, fastlane, shell scripts, GitHub Pages docs, repo hygiene, and git history.

**Method — everything below was verified, not assumed:**

- ✅ Real builds on this Mac (Xcode 27, iOS 27 SDK): main app **BUILD SUCCEEDED** (Debug, `generic/platform=iOS`), zero Swift compiler warnings; only the benign `appintentsmetadataprocessor` note. Spike project also **BUILD SUCCEEDED**.
- ✅ Live API probe of Open-Meteo with the app's exact query (`curl`), plus a Swift snippet testing `ISO8601DateFormatter` against the real response format → confirmed parse failure (Finding 1).
- ✅ SwiftData persistence probe reproducing the app's exact model pattern (`Profile?` as a plain property, `[[Double]]` arrays, partial container registration) → confirmed relationships persist and previews are safe.
- ✅ `git log --all` sweep for `*.p8` / API-key files → never committed; `.gitignore` covers them; the untracked export tarball contains no secrets.
- ✅ GitHub Pages URLs from Info.plist return HTTP 200 (privacy, marketing, index).
- ✅ AST-style scan for un-gated `print()` → **0** (all 21 are `#if DEBUG`-gated).

---

## 1. Executive summary

The October audit's structural complaints are largely **fixed**: the scanner is `@MainActor`-clean, sync is now real full-content CloudKit, models are CloudKit-safe, prints are gated, generator scripts are gone, and accessibility went from 0 → 43 modifiers. Both projects build green.

The new top risks are in the code added *since* that audit:

1. **[High] The entire Weather feature is silently broken** — the forecast parser cannot read the live API's `sunrise`/`sunset` format, so every day is dropped, the 7-day forecast / frost alerts / watering advice render empty, and no error is shown. Verified against the live API. `Services/WeatherService.swift:54-62`.
2. **[High] `fatalError` is the only outcome if the CloudKit container fails to build** — a schema or entitlement problem becomes a launch crash-loop for every user, and one un-verified CloudKit risk remains (`SurfaceZone.polygonPoints: [[Double]]` nested array, while `Scan`'s geometry was deliberately converted to a `Data` blob). `GardenPlanner.swift:38`.
3. **[High] Plan-block seeding duplicates across devices and can permanently fail on one** — the `@AppStorage` seed flag is per-device while blocks sync through CloudKit, and the flag is set before the inserts are saved. `GardenPlanner.swift:105-106`, `Models/PlanBlockModel.swift:115-123`.
4. **[Medium] Garden import flattens zone membership** — every imported plant lands in the first plantable zone. `Services/GardenExportService.swift:167`.
5. **[Medium] Barcode scanning is demo-only** — all 121 bundled barcodes are synthetic (`GP0000100`-style); real seed packets are EAN-13/UPC, so `lookupByBarcode` can never match a physical packet.
6. **[Medium] Still zero tests and zero CI** — no test target exists; `.github/workflows/` is empty.

Quick wins and full details follow. Findings cite `path:LINE`.

---

## 2. Verification of the October audit (2026-10-11)

| Old finding | Status |
|---|---|
| §3.1 LiDARScanner non-isolated, per-frame republish | ✅ **Fixed** — `@MainActor`, `LiDARSessionForwarder`, single publish on stop (`Scanning/LiDARScanner.swift:20,399-425`) |
| §3.2 `@unchecked Sendable` capture session | ✅ **Fixed** — `SessionActor` (`Services/BarcodeScannerService.swift:63-77`) |
| §5.1/5.2 Sync backs up 3 fields / `syncNow()` empty shells | ✅ **Fixed** — `SyncRepository` deleted; real full-content CloudKit sync (`GardenPlanner.swift:24-40`) |
| §5.6 Models CloudKit-unsyncable | ✅ **Mostly fixed** — UUID ids, no `.unique`, `Scan.geometryData` + `PlanBlock.itemsData` blobs. ⚠️ `SurfaceZone.polygonPoints: [[Double]]` remains (Finding 2) |
| §7.2 4,310-line plants.json decoded sync on main thread | ✅ **Fixed** — cached + async `loadVarieties()`; `loadVarietiesSync()` remains but cache is warm from the Plants tab |
| §8.2/8.3 Zero accessibility | 🟡 **Mostly fixed** — 43 label/hint/value/hidden modifiers; residual gaps in Finding 15 |
| §9.1 20 release `print()`s | ✅ **Fixed** — 0 un-gated prints (script-verified) |
| §9.2 Five drifted pbxproj generators | ✅ **Fixed** — deleted |
| Unused privacy strings in plist | ✅ **Fixed** — only `INFOPLIST_KEY_NSCameraUsageDescription` remains |
| `SpikeError` naming / empty `Components/` dir / DesignSystem unused | ✅ **Fixed** — `ScanError`; `Components/` gone; `Font.garden*`/`Color.garden*` now used (component structs still unused — Finding 10) |
| BarcodeMatcherService autosave ambiguity | ✅ **Fixed** — explicit `modelContext.save()` |
| Weather geocoding lookup table | ✅ **Fixed** — `CLGeocoder` + fallback table (`Views/WeatherView.swift:199-241`) |
| ScanCaptureView black-box placeholder | ✅ **Fixed** — live `ARView` preview, battery saver, background pause/resume, cancel-on-dismiss |
| Spike gate (`SPIKE_GATE.md`) | ❌ **Still unfilled** — spike builds green (verified), but no on-device test run recorded |

---

## 3. High severity

### 3.1 Weather pipeline silently returns an empty forecast — VERIFIED against the live API

- **Location:** `Services/WeatherService.swift:54-62`
- **What:** `forecast()` parses `sunrise`/`sunset` with a default `ISO8601DateFormatter()` and `continue`s past any day that fails. Open-Meteo (with `timezone=auto`) returns `"2026-12-16T07:13"` — no seconds, no timezone. A default `ISO8601DateFormatter` returns `nil` for that string (verified by direct test on this Mac: `formatOptions 1907` → `nil`).
- **Effect:** *every* day is skipped → `forecast` returns `[]` without throwing → "7-Day Forecast" is empty, frost alerts never fire, watering advice short-circuits (`forecast.count >= 2` guard), and `WeatherView` shows no error. The whole Weather tab is dead but looks healthy.
- **Fix (pick one):**
  1. `Forecast.sunrise`/`sunset` are **never rendered anywhere** — drop them from the query and from the parse guard entirely (simplest, removes the failure mode).
  2. Or parse with a `DateFormatter` using `dateFormat = "yyyy-MM-dd'T'HH:mm"` and `Calendar.current` (the API's `timezone=auto` makes them location-local).
- **Also while in here:** `checkFrostRisk()` calls `forecast()` a second time (two identical network hits, no cache) — fetch once and derive both.

### 3.2 `fatalError` on CloudKit container failure + one unverified schema risk

- **Location:** `GardenPlanner.swift:27-40`
- **What:** The single `ModelContainer` is built with `cloudKitDatabase: .private(...)` and `fatalError`s if it throws. The comment says "fail loudly so it is fixed before shipping" — but in production a throw means a **crash-loop for every user** (e.g. entitlement/container mismatch on a mis-signed build), with no recovery path.
- **Unverified risk:** `SurfaceZone.polygonPoints: [[Double]]` is a *nested* array. `Scan`'s geometry was deliberately converted to a `Data` blob because "arbitrary-size arrays are problematic," but zones kept the nested array. SwiftData→CloudKit mapping of nested arrays is not documented; if it's rejected, the container throws → `fatalError` → launch crash. This has presumably not been exercised on a real iCloud-signed-in device this cycle.
- **Action:**
  1. Replace `fatalError` with a logged fallback to a local-only `ModelConfiguration` (sync degrades; the app lives).
  2. Run one on-device launch test with iCloud signed in and CloudKit schema push enabled; watch for container errors.
  3. For consistency and safety, encode `polygonPoints` into a `Data` blob exactly like `Scan.geometryData` / `CloudKitGeometry`.

### 3.3 Plan-block library seeding: cross-device duplicates + can fail permanently

- **Location:** `GardenPlanner.swift:104-107` (`MainTabView.onAppear`), `Models/PlanBlockModel.swift:115-123`
- **What:** Two bugs in the same three lines:
  1. `planLibrarySeeded` is `@AppStorage` (per-device), but `PlanBlock`s sync through CloudKit. On a second device, the synced library arrives *and* the device seeds its own copies (fresh UUIDs) → the user sees **10 plan blocks** (5 duplicated). Every additional device adds 5 more.
  2. `planLibrarySeeded = true` is set immediately after `seedIfNeeded`, but `seed()` never saves the context. If the app is killed before autosave, the inserts are lost **and** the flag prevents re-seeding → an empty Plan Library on that device forever.
- **Fix:** Gate on store state instead of a device flag — e.g. seed only when `fetch(FetchDescriptor<PlanBlock>()).isEmpty`, or give curated blocks **stable UUIDs** and skip ids that already exist; `try? context.save()` inside `seed()` before anything marks itself done.

---

## 4. Medium severity

### 4.1 Garden import flattens zone membership
- `Services/GardenExportService.swift:167` — `PlantExport` doesn't record which zone a plant was in; `makeGarden` assigns **every** plant to `zones.first(where: isPlantable)`. A multi-zone garden imported from a partner's export loses all placement logic (and `PlantingHealth`/zone-warnings then evaluate against the wrong zone). Add a `zoneIndex: Int?` (or zone name) to `PlantExport` and re-link per plant; keep the first-plantable fallback for `nil`.

### 4.2 `UnitSystem.imperial` is a promise the app doesn't keep
- Onboarding says "This affects all measurements throughout the app" (`Views/OnboardingView.swift:107`), but the only consumer is `SeasonHistoryView.areaString`. `LayoutEditorView` (m²), `GardenMapExporter` footer (m²), `ManualMapEditorView` (meters), `PlantDetailView` (own cm/in heuristics) all ignore the profile. Either thread `profile.units` through those four spots or soften the copy.

### 4.3 Barcode scanning can never match a real seed packet
- All 121 varieties ship synthetic barcodes (`GP0000100`… — not valid EAN/UPC), so `lookupByBarcode` only ever matches the app's own codes. Real packets are EAN-13/UPC-A. Additionally: `SeedRecord`s are saved with `gardenID: nil`; `SeedScannerView.onScanComplete` is **never invoked** (the parent closure only DEBUG-prints); `ResultCard.saveSeed()` shows a fake 1-second spinner and gives no save confirmation or dismiss. Decide: source real barcodes, or re-label the feature as a demo and wire the completion contract.

### 4.4 Dead feedback UI (two places)
- `Views/PlanLibraryView.swift:255-266` — `apply()` sets `appliedCount`/`skippedVarieties`, renders `resultBanner`, then immediately `dismiss()`es → the banner (including "Couldn't find: …" for unmatched varieties) is **never visible**. Same pattern in `Views/GardenExportView.swift:129-131` ("Imported N garden(s)" set, then dismiss). Show the summary as a post-dismiss `.alert`, or keep the sheet open until the user acknowledges.

### 4.5 Zero tests, zero CI
- No test target exists (`xcodebuild -list` shows one target), and `.github/workflows/` is empty. Highest-value unit tests, all pure logic: `FrostDateService` date math, `PlantingWindow` sow/transplant/harvest dates, `Scan.boundaryArea` shoelace, `SeasonService.restore` idempotency, `GardenExport` encode→decode→`makeGarden` round-trip, `Variety` tolerant decoder. Plus a minimal CI workflow that runs the Debug build + tests on push (the build itself takes seconds incrementally).

### 4.6 Completed tasks vanish
- `Views/TasksView.swift` — all three sections filter `!$0.completed`, so once a task is checked it's unreachable: no way to review or un-complete it. Add a collapsed "Completed" section (or keep completed items with strikethrough as they appear to intend).

---

## 5. Low severity / hygiene

1. **Dead code compiled into the app target (~430 LOC):** `Scanning/PointCloudProcessor.swift` and `Scanning/Geometry2DProjection.swift` have **zero** call sites (verified symbol-by-symbol) — `LiDARScanner` re-implements RANSAC, convex hull, and projection inline. The global `projectTo2D` also shadows the scanner's private method of the same name. Delete both files (and their pbxproj entries) or move them to the spike where they belong.
2. **Other dead code:** `JournalView`'s `newDate/newNote/selectedPlant/saveEntry` are superseded by `NewJournalEntrySheet`'s own state; `DesignSystem.swift`'s `GardenButton/GardenCard/GardenSlider/GardenBadge` components are unused (the `Font.garden*`/`Color.garden*` extensions *are* used); empty `Views/SeedScannerView/` directory.
3. **Broken tooling scripts:** `build_for_testflight.sh:50` greps for quoted `DEVELOPMENT_TEAM = "..."` but the pbxproj has unquoted `DEVELOPMENT_TEAM = 2LFBN27WK8;` → the script always exits with "Team ID is empty" (known from HANDOFF, still broken). `fastlane/scripts/setup_certs.sh` uses `grep -oP` (PCRE — unavailable in macOS grep) plus the same quoting bug. `fastlane/Fastfile` `beta` lane: `pilot(api_key_path:)` expects a `.p8` path but is pointed at the JSON config, and `app_store_connect_api_key(key_path:)` isn't a valid option; the JSON's `issuer_id` is a team ID, not an issuer UUID (per HANDOFF). `asc` CLI auth is currently expired (`.asc/artifacts/export.log`). Recommend: delete or fix one documented path; the Xcode/`asc xcode export` route already works.
4. **`GardenPlanner/Info.plist` is inert:** `GENERATE_INFOPLIST_FILE = YES` with no `INFOPLIST_FILE` set means the file is never read — and `NSPrivacyPolicyURL`/`NSAppStoreMarketingURL` aren't real Info.plist keys anyway (both are App Store Connect settings; the Pages URLs themselves return 200 ✅). Delete the file or convert to real keys. Related: `INFOPLIST_KEY_CFBundleDisplayName = "3D Garden Planner"` while everything else (product name, App Store record, in-app titles) says "Garden Planner" — the home-screen label will disagree with the brand.
5. **Repo hygiene:** untracked-but-not-ignored junk at the root — `GardenPlanner-Export-20261119-143200.tar.gz` (154 KB project snapshot; verified no secrets inside), `sdprobe.swift` (scratch file that wouldn't compile — references a nonexistent `ModelConfiguration(cloudKitContainers:)`), `MyMultiLabelImageClassifier.mlproj` (unreferenced Create ML project). A `git add -A` would sweep them in. Delete or gitignore. Two `.p8` keys sit on disk (gitignored ✅, never in history ✅) — the team confusion (`VDWDUNC9R2` vs `2LFBN27WK8`) is still unresolved; delete the unused key.
6. **WeatherView details:** unknown locations silently fall back to Kansas-center coords (`:241`) — wrong data presented as local for non-US users; `Forecast.temperature` is the daily **min** but is labeled "Temperature"; watering's `maxTemp` is the max-of-mins; day labels assume index 0 = today (correct, but re-derive from the API's `time` array to be safe); emoji prefixes in `PlantingCalendarView` rows are read aloud by VoiceOver.
7. **`PlantDetailView.swift:97`** says "Sow indoors X days before last frost" for *all* varieties, including the 56 classified `directSow` — contradicts the calendar's own sow-method logic. Branch on `variety.sowMethod`.
8. **`ScanCaptureView.saveScan`** attaches the scan to the first garden by `createdDate` regardless of where the user came from, and silently inserts an orphan `Scan` when no garden exists. Pass the garden in from `LayoutEditorView`.
9. **`BarcodeScannerService.setupSession:19-24`** — early-returns *after* `beginConfiguration()` when no camera device exists, leaving the session locked in configuration state (no `commitConfiguration`); `isScanning` is set `true` even when outputs failed to attach.
10. **Profile semantics:** "Edit Profile" edits `gardens.first`'s profile only, and Weather/Calendar also read `gardens.first` — for multi-garden users the app-wide-looking profile silently belongs to one alphabetically-first garden. `SettingsView.onAppear` also overwrites `profile.hasLiDAR` from the *current device* on every visit, so a second device rewrites the synced flag. Make the profile per-garden in the UI, or a true singleton; treat `hasLiDAR` as a per-device `@AppStorage`, not synced state.
11. **Accessibility residuals:** Settings rows, `GardenDetailView` info rows, and `TaskRow` due dates lack labels; status colors are always paired with text/icons (good). Overall: 43 modifiers vs 0 in October — the big gap is closed; polish the remainder.
12. **Docs drift:** `HANDOFF_NEXT_SESSION.md`'s "next work" list is stale (ScanCaptureView placeholder and geocoding are both done); `BETA_BUILD_STATUS.md` says 2.0.0 (3) while the project is 2.0.0 (7); `SPIKE_GATE.md` still unfilled despite the spike building green.
13. **Swift 6 readiness:** the codebase is now concurrency-clean in practice (`@MainActor` scanner, actor-serialized capture session, `@Sendable` frame forwarder). Flipping `SWIFT_VERSION` to 6 would lock that in and catch regressions.

---

## 6. Security & privacy posture

- ✅ No secrets in git history (checked `--all` for `*.p8`, API-key JSON); `.gitignore` covers keys, fastlane config, `.asc/`, build output.
- ✅ Entitlements wired in both build configurations (`CODE_SIGN_ENTITLEMENTS`), iCloud container matches `ModelConfiguration`.
- ✅ Camera usage description present via `INFOPLIST_KEY_NSCameraUsageDescription` (no stale unused purpose strings).
- ✅ Privacy policy (live on Pages) mentions CloudKit, camera, and location handling; no analytics/trackers in code; weather is keyless Open-Meteo; no backend.
- ⚠️ Geocoding sends the user's typed location to Apple (`CLGeocoder`) — worth one line in the privacy policy if not already covered.
- ⚠️ The export tarball + `.asc/` artifacts on disk are fine but should be gitignored/deleted (Finding 5.5).

---

## 7. Recommended action order

1. **Fix the weather parser** (3.1) — smallest diff, restores an entire tab; delete the unused sunrise/sunset fields.
2. **De-fatalError the container + device smoke-test CloudKit** (3.2) — before the next TestFlight upload.
3. **Fix plan-block seeding** (3.3) — stable UUIDs or count-gated seeding + explicit save.
4. **Add zone identity to garden export/import** (4.1) before sharing exports with partners.
5. **Decide the barcode feature's fate** (4.3) and wire `onScanComplete`.
6. **Delete dead code + junk files** (5.1, 5.2, 5.5) — ~430 LOC + 3 root artifacts.
7. **Add a test target with the pure-logic tests listed in 4.5 + a CI build workflow.**
8. Tidy tooling/docs (5.3, 5.12): one working release path, refreshed HANDOFF/BETA status, fill or drop `SPIKE_GATE.md`.

*Audit performed by reading every source file, building both projects, and verifying the two riskiest assumptions (Open-Meteo response format, SwiftData relationship persistence) with live probes on 2026-12-16. No source files were modified.*
