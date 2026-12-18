# Kansas Garden Planner — Code Audit (clean pass #2)

**Date:** 2026-12-17 (evening) · **Supersedes:** `CODE_AUDIT_2026-12-17.md` (pass #1, earlier same day)
**Scope:** 56 app Swift files / 14,583 LOC · 11 test files / 2,605 LOC · **17 suites, 179 test methods**. No Metal kernels, no SPM packages, no server component.
**Tree:** `main` clean, **10 commits ahead of `origin/main`** (nothing pushed since `cf62a86`). HEAD = `b62cebe` (planting seasons, dataset v2.2.0).

## Ground truth (verified by execution, not reading)

| Check | Command | Result |
|---|---|---|
| App target builds | `xcodebuild build -scheme GardenPlanner -destination 'platform=iOS Simulator,name=iPhone 17'` | **EXIT 0, zero compiler warnings** (only the harmless `appintentsmetadataprocessor` "no AppIntents dependency" notice) |
| Test suite | `xcodebuild test … -destination 'platform=iOS Simulator,id=075DF42B-…'` | **EXIT 0 — `Executed 179 tests, with 4 tests skipped and 0 failures`** |
| Defined vs executed | `grep -rhc 'func test' GardenPlannerTests/*.swift` → 179 | **179 defined = 179 executed+skipped** — pass #1's "crashed suite summarised as green" gap is closed |
| The 4 skips | `ScanPipelineTests.swift:111` `XCTSkipIf` | All four are `DepthUnprojectionTests` — see finding N1 |
| Tree state | `git status -sb` | clean; 10 unpushed commits |
| Dataset integrity | `plants.json` parse | v2.2.0 · 159 varieties · **100% field coverage** on all 26 required keys · seasons: 131 spring / 20 evergreen / 8 fall · no offset anomalies (all ints, \|offset\| ≤ 200) · `PlantDatabaseService.version == "2.2.0"` matches the file |
| Secrets | `git ls-files` + `git log cf62a86..HEAD --name-only` | only `app_store_connect_api_key.sample.json` (template); no key material in any new commit |

---

## 1. Disposition of pass #1 findings

Every item below was re-verified against the current tree, not taken on faith from commit messages.

| # | Pass #1 finding | Status | Evidence |
|---|---|---|---|
| A1 | 30k point cap filled in <1 s | **Fixed** | `PointCloudCollector.swift:119` cap 300k + voxel dedup (~5 cm cells) |
| A2 | heightmap bucketed rows by elevation (`p.y`) | **Fixed** | `computeHeightmap` now projects through the same `GroundProjector` basis as the hull (`GardenMapMath.swift:289-320`); `testHeightmapBucketsMaxHeightAbovePlane` passes |
| A3 | capture hijacks ARView's session | **Fixed** | `LiDARSessionForwarder` chains to `previousSessionDelegate`; `restoreSessionOwnership()` runs on stop/cancel (`LiDARScanner.swift:419-421`) |
| A4 | session failures + camera denial silent | **Fixed** | `session(_:didFailWithError:)` implemented + chained (`PointCloudCollector.swift:377`); `AVCaptureDevice.requestAccess(for: .video)` before capture (`LiDARScanner.swift:380`) |
| A5 | `progress` meant two things | **Fixed** | fill-fraction only; time-based overwrite removed (`LiDARScanner.swift:289`) |
| A6 | geometry persisted+synced, never rendered | **Half-fixed** | `ScanGeometryPreview` renders boundary+heightmap — but only inside the capture flow (`ScanCaptureView.swift:95`). Saved scans are still never re-viewed → improvement 8 |
| A7 | geometry encode swallowed into empty `Data` | **Fixed** | `CloudKitGeometry.encode` throws; `ScanCaptureView.swift:219-221` surfaces it via `saveMessageIsError` |
| B1 | depth tests crash host, suite reports green | **Fixed (with residue)** | `XCTSkipIf` instead of force-unwrap crash; no more restarts. But all 4 depth tests now **skip** on simulator even though the code under test accepts a simulator-allocatable format → N1 / improvement 1 |
| B2 | `GardenMapExporter` untested | **Open** | `grep -rl GardenMapExporter GardenPlannerTests/` → 0 files. Still the only service with zero tests → improvement 2 |
| B3 | coverage shape | **Improved** | `CloudKitGeometry` round-trip test added (`GeometryTests.swift:50-55`) |
| C1 | post-processing on main actor | **Fixed** | `GardenMapPipeline` is a Sendable one-shot; `processToMap` runs it via `Task.detached` (`LiDARScanner.swift:313-328`) |
| C2 | per-frame `Task`, no backpressure | **Fixed** | single detached pump task + coalescing `frameSlot`; gate re-checked inside `collector.add` (`LiDARScanner.swift:390-408`) |
| C3 | pixel-buffer access without lock/format check | **Fixed** | `CVPixelBufferLockBaseAddress(.readOnly)` + `fdep`/`L00f` format guard (`PointCloudCollector.swift:274-286`) |
| C4 | CLLocationManager churn, recompute churn | **Fixed** | lazy cached manager (`LiDARScanner.swift:137`); `bounds`/`approximateArea` stored as `let` (`GardenMapMath.swift:48-51`) |
| D1 | README/TODO drift | **Recurring** | Both again claim 2.3.0 / build 10 / 153 tests; tree is 2.4.0 / build 12 shipped + 2 unshipped feature commits / 179 tests. TODO lists tasks 1-3 as open although `c3e6e92`, `cce4a15`, `48a6d42` closed them → improvement 7 |
| D2 | CI one commit from red, behind | **Open** | CI still `macos-latest`, no Xcode pin, no lint, no defined-vs-executed guard; **10 commits unpushed** — CI has never seen the scan pipeline, timing model, or seasons work → improvement 3 |
| D3 | ipa + dSYM in repo root | **Open** | `GardenPlanner.ipa` (2.4 MB) + `GardenPlanner.app.dSYM.zip` (3.3 MB) still beside the source → improvement 10 |
| E2 | `fatalError` on container failure | **Fixed** | 4th tier: `isStoredInMemoryOnly` container + `storageDegraded` banner (`GardenPlanner.swift:95-115`, `:297`); remaining `fatalError` documented unreachable |
| E3 | `nonisolated(unsafe)` global | **Fixed** | removed; comment at `GardenPlanner.swift:25` confirms. Residue: `WeatherService.swift:260` `byVariety[name]!` still there (safe by construction) → improvement 10 |
| E4 | dead `meshURL` field | **Fixed** | removed (`VarietyModel.swift:421` comment) |
| E5 | `UIScreen.main` deprecated | **Half-fixed** | `ScanCaptureView` fixed; `SeedScannerView.swift:86` still `UIScreen.main.bounds` → improvement 10 |
| F1 | oversized files | **Worsening** | `GardenPlanner.swift` 769 → **827**; `ReminderEngine.swift` 750 → **788** → improvement 9 |

---

## 2. New findings (this pass)

### N1. The 4 depth tests skip for a reason the code under test no longer has
- **Location:** `GardenPlannerTests/ScanPipelineTests.swift:101-113` vs `Scanning/PointCloudCollector.swift:274-277`
- **What:** `makeDepthBuffer` creates `kCVPixelFormatType_DepthFloat32` **plus** `kCVPixelBufferIOSurfacePropertiesKey` — the exact combination that fails to allocate on the iOS 27 simulator — then `XCTSkipIf`s. But `DepthUnprojection.worldPoints` now explicitly accepts `kCVPixelFormatType_OneComponent32Float` ('L00f'), and its own comment calls L00f *"the bare 32-bit-float layout the unit tests synthesize."* The production side was generalised; the test helper never was.
- **Why it matters:** the unprojection math (sphere mapping, out-of-range rejection, camera translation, stride) has **zero CI coverage** — it is only ever verified on a LiDAR device, which is exactly the class of finding pass #1 said devices should not have to catch.
- **Action:** switch the helper to `OneComponent32Float` without IOSurface properties. Verify it allocates on the simulator during the change; if it does not, the skip stands but the `worldPoints` comment must be corrected — either way the mismatch resolves. ~15 min.

### N2. `PlantInstance.sowDate` back-cast conflates two reference points
- **Location:** `Models/PlantInstanceModel.swift:47-55`, displayed at `Views/PlantingCalendarView.swift:212`
- **What:** for direct-sow crops it computes `plantedDate + variety.directSowBuffer` — but `directSowBuffer` is **frost-relative** (negative for hardy crops = *before* frost), and for a direct-sow crop the sow date and the planting date are the *same event*. The comment ("place in the ground relative to the last frost") describes a different calculation than the code performs.
- **Why it matters:** the calendar row "· Sow \<date\>" shows a semantically wrong date for every direct-sow planting (e.g. a hardy crop planted on its ideal date displays a sow date 60 days *earlier* than itself).
- **Action:** drop the direct-sow branch (show nothing — sowing *was* planting) or back-cast through the variety's `PlantingWindow` like the indoor branch does. ~30 min + test.

### N3. USDA zone is free text; `Int(zone) ?? 5` mis-zones silently, and both frost tables drift from their own comments
- **Location:** `Views/SettingsView.swift:350,384` · `Services/FrostDateService.swift` (`lastSpringFrostDate`, `firstFallFrostDate`)
- **What:** the zone field is an unvalidated `TextField("USDA Growing Zone (1-10)")` stored raw. `Int("5b")`, `Int("abc")`, `Int("99")` all behave badly: "5b" silently becomes zone 5 (fine by luck), "99" produces a first frost of **Sep 15 + 1,344 days (~2029)** and a last frost in **2022** — absurd dates, zero feedback. Separately, the table comments don't match the formulas: comment says zone 5 first frost = Oct 15, formula gives Oct 13; zone 10 comment Jan 1, formula Dec 22 (and the spring table drifts similarly).
- **Action:** parse leading digit, clamp 3...10, reject/notify otherwise; reconcile comments with formulas (or vice versa); add tests for "5b", "abc", "99", boundaries. ~30 min.

### N4. `ScanGeometryPreview.elevationImage` is "pure and testable" — and untested
- **Location:** `Views/ScanCaptureView.swift:490+` — the comment says so; `grep -rn "elevationImage\|ScanGeometryPreview" GardenPlannerTests/` → 0 hits.
- **Action:** nil-cases (empty grid, `maxH <= 0`, `count != edge*edge`) + heat-ramp monotonicity. Rides with improvement 2.

### N5. Nothing guards `PlantDatabaseService.version` against `plants.json` `version`
- Both are "2.2.0" today — by hand-checked coincidence, not by test. The About screen and the dataset have already disagreed once (pass #1 D1). A two-line test closes it permanently. Rides with improvement 7.

### N6. The TestFlight build predates the two newest feature commits
- **Verified:** `a5ec4f1` ("Release 2.4.0 (build 12) shipped to TestFlight external group") is *older* than `a1f99e7` (timing model v2.1.0) and `b62cebe` (seasons v2.2.0). External testers are running a build where garlic and tulips are still scheduled in April — the exact bug the seasons work fixed. → improvement 5.

---

## 3. The 10 improvements (ordered by value)

1. **Un-skip the depth tests (15 min).** Point `makeDepthBuffer` at `OneComponent32Float` ('L00f') without IOSurface — the format `worldPoints` already accepts and its comment already says tests synthesize. Turns 4 simulator-skipped tests into 4 running ones; the unprojection math stops being device-only. If L00f also fails to allocate, fix the `worldPoints` comment instead — but verify first.
2. **Close B2 for good (1-2 h).** `GardenMapExporter` (307 LOC) is still the only zero-test service, and `elevationImage` (N4) is untested despite its own comment. Tests: `tempFileURL(format:)` uniqueness/extension, `Format.fileExtension`, non-empty `data(for:format:)` smoke over `PreviewData`; `elevationImage` nil-cases + ramp monotonicity.
3. **Push, then harden CI (1 h).** 10 commits — the entire scan pipeline, the timing model, and seasons — have never been seen by CI; the first red build will be a surprise. Pin the Xcode version, add the defined-vs-executed(+skipped) guard from pass #1 B1 (a crashing suite was once summarised green — that failure mode must stay impossible), add `ensure_git_status_clean`, and a swift-format/SwiftLint step.
4. **Refresh README/TODO + add drift guards (30 min).** Both claim 2.3.0/build 10/153 tests; reality is 2.4.0/build 12 shipped + 2 unshipped commits, 179 tests. TODO still lists tasks 1-3 as open although three commits closed them. This is the *second* consecutive audit with the same drift — add the N5 version-match test and a CI check that README's test count equals `grep -c 'func test'`.
5. **Ship build 13 (release engineering).** Testers have build 12, which lacks signed frost-relative offsets and planting seasons. Bump, re-run the suite, upload via the fastlane lane — then the README "Current release" line finally matches reality. Scope the LiDAR device pass (TODO blocked-on-you §2) to also cover the new `ScanGeometryPreview`, the collector pump, and voxel dedup — not just session-3's map editor.
6. **Fix the `sowDate` back-cast (30 min + test).** N2: stop adding a frost-relative buffer to a planting date for direct-sow crops; drop the branch or back-cast via `PlantingWindow`. Display-only today, but it renders a wrong date on every direct-sow planting row.
7. **Validate the USDA zone input (30 min + tests).** N3: free-text zone → `Int() ?? 5` silently mis-zones ("99" → frost dates in 2022/2029). Parse-leading-digit + clamp 3...10 + user feedback; reconcile the frost-table comments with the formulas.
8. **Let saved scans be re-viewed (2-3 h).** A6 is half-fixed: `ScanGeometryPreview` renders once in the capture flow, then each scan's 16 KB heightmap + hull is persisted and CloudKit-synced with no view ever reading it again. Surface scan geometry in a detail/history surface (or as a map-editor overlay) — otherwise the sync cost buys nothing after the first minute.
9. **Split the two files that grew past the threshold (2-3 h, mechanical).** TODO task 4 is still open and both got *worse* since pass #1: `GardenPlanner.swift` 769→827, `ReminderEngine.swift` 750→788. The LiDARScanner split (564 → 462 + GardenMapMath + PointCloudCollector) is the template: extract `ContainerSetup` (4-tier fallback, ~110 lines) and `DeviceDiagnostics` from `GardenPlanner.swift`; extract ENSO/`ClimatePhase` + frost date math from `ReminderEngine.swift`. The 179-test suite is the guard rail.
10. **Clear the residue (30 min).** Delete `GardenPlanner.ipa` + `GardenPlanner.app.dSYM.zip` from the repo root (or point `gym` output outside the repo — D3, open since pass #1); fix `SeedScannerView.swift:86` `UIScreen.main.bounds` (E5 residue — use the view's own bounds like `ScanCaptureView` now does); `WeatherService.swift:260` `byVariety[name]!` → `compactMap` (E3 residue).

---

## 4. Verified clean (no action)

- **Suite is a trustworthy oracle again:** 179 defined = 179 executed+skipped, 0 failures, no host restarts.
- **All prints still `#if DEBUG`-gated** (17 across 5 files, each verified inside a DEBUG block).
- **Zero `try!` / zero `as!`**; one safe-by-construction force unwrap left (`WeatherService.swift:260`, improvement 10).
- **Dataset v2.2.0 is internally consistent:** 159/159 rows carry all 26 required fields; season distribution sane; no offset outliers; service version matches file version.
- **Season/timing code reads correctly:** `anchorFrost` falls back to last frost when no first frost is configured (fall crops degrade, never vanish); ENSO first-frost shifts have the right signs (El Niño → later first frost); `parseFrostDate` rolls past dates to next season; `frostPhrase` quotes the right frost per season.
- **No secret material** in tracked files or in any of the 10 new commits.
- **Save paths surface errors and roll back** (`saveMessageIsError`, `previousScans` restore); geometry encode is throwing end-to-end.

## 5. What was NOT audited

- **Anything requiring a LiDAR device** — voxel dedup behaviour, pump throughput under sustained scan, `ScanGeometryPreview` against real clouds.
- **Live CloudKit schema validation** and the container-fallback tiers under real failure.
- **`plants.json` agronomic correctness** (structure/decode verified; horticulture was not).
- **GitHub-side history of `origin`** (local history clean; remote uninspectable from here).
- **App Store listing / privacy questionnaire** against current data flows.

## 6. Verification

```bash
cd "/Users/josephwoods/Documents/Garden planner app"

# build (expect EXIT 0, zero warnings)
xcodebuild build -project GardenPlanner/GardenPlanner.xcodeproj \
  -scheme GardenPlanner -destination 'platform=iOS Simulator,name=iPhone 17' -quiet

# tests (expect EXIT 0: "Executed 179 tests, with 4 tests skipped and 0 failures")
xcodebuild test -project GardenPlanner/GardenPlanner.xcodeproj \
  -scheme GardenPlanner \
  -destination 'platform=iOS Simulator,id=075DF42B-300A-41FD-BEBB-FCC0017E18DE'

# defined-vs-executed guard (expect 179)
grep -rhc 'func test' GardenPlanner/GardenPlannerTests/*.swift | paste -sd+ - | bc

# dataset integrity (expect version 2.2.0, 159, all-required-fields 159/159)
python3 -c "import json; d=json.load(open('GardenPlanner/GardenPlanner/plants.json')); \
print(d['version'], d['plantCount'], sum(1 for v in d['varieties'] if len(v)>=26))"
```

*No code was changed while producing this audit. Every citation was verified by reading the file; every build/test/dataset claim was reproduced by running the command shown.*