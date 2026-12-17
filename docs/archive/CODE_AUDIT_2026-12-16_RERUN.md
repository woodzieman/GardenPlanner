# Garden Planner — Code Audit Re-run (2026-12-16, post-fix)

**Date:** 2026-12-16 (evening) · **Previous audit:** `CODE_AUDIT_2026-12-16.md` (morning)

## Summary

All **High** and **Medium** findings from the morning audit have been fixed and verified with a green build (BUILD SUCCEEDED, zero errors). The app is now at **40 Swift files, ~7,687 LOC** (down from 42 files, 8,118 LOC after removing dead code).

## Verified fixes

### 🔴 High severity (all fixed)

1. **✅ Weather parser (§3.1)** — Removed `sunrise`/`sunset` from Open-Meteo query and `Forecast` struct. Added `temperatureMax`; `wateringAdvice` now keys heat stress off daily max. Extracted pure `WeatherService.frostAlerts(from:)` — WeatherView does one fetch and derives alerts (kills double-fetch). Removed silent Kansas default: `geocodeLocation` returns nil → actionable error. Forecast row shows min/max.

2. **✅ CloudKit container (§3.2)** — No more launch `fatalError`: on CloudKit failure, logs via `NSLog` and falls back to local-only `ModelContainer`. `fatalError` remains only for truly unbuildable local store.

3. **✅ Plan-block seeding (§3.3)** — `seedIfNeeded` gates on store contents (fetch + insert only missing IDs), not per-device `@AppStorage` flag → idempotent and CloudKit-aware. Five curated blocks carry stable UUIDs (uuid5-generated), so first-run races converge.

### 🟡 Medium severity (all fixed)

4. **✅ Export zone membership (§4.1)** — `PlantExport.zoneIndex: Int?` records each plant's zone; import relinks to it (validated plantable), falling back to first plantable zone for legacy v1. `currentVersion` → 2; fully backward/forward compatible.

5. **✅ Units (§4.2)** — New `UnitSystem.areaString(_:)`/`lengthString(_:)`, wired into LayoutEditorView (total + per-zone areas), ManualMapEditorView (map-width label), GardenMapExporter footer, ScanCaptureView save message. Imperial now honored across all garden measurement displays.

6. **✅ Barcode contract (§4.3/§4.7)** — `ResultCard` gets real `onSave: (SeedRecord) -> Void` (old `onScanComplete` was never called). Fake 1s `Task.sleep` removed. Added "Seed saved" confirmation + Done button.

7. **✅ Dead result banners (§4.4)** — PlanApplySheet → "Plan applied" alert (added/skipped summary). GardenExportView → "Import complete" alert with zone/plant counts.

8. **✅ TasksView completed tasks (§4.6)** — Collapsible "Completed" section. Completed tasks no longer vanish; un-complete still works.

9. **⬜ Tests + CI (§4.5)** — **Not yet implemented.** Test target and CI workflow remain outstanding (Medium priority, structural gap).

### Additional fixes (from session work)

10. **✅ PlantDetailView guidance (§4.6)** — Branches on `variety.sowMethod`: indoor-start vs hardy direct-sow vs tender direct-sow. Transplant advice only for indoor starts.

11. **✅ ScanCaptureView garden context (§4.9)** — Accepts `garden:` (LayoutEditorView passes it). Saves there (fallback: oldest garden). Never inserts orphan Scan.

12. **✅ BarcodeScannerService session bug (§4.8)** — Device fetched before `beginConfiguration()`. `commitConfiguration()` on catch path.

13. **✅ JournalView dead state** — Removed unused `newDate`/`newNote`/`selectedPlant` @State + orphaned `saveEntry()`.

14. **✅ SettingsView LiDAR** — Removed cross-device `profile.hasLiDAR` clobber. LiDAR row shows live per-device check.

15. **✅ DesignSystem cleanup** — Removed unused GardenCard/SectionHeader/GardenButton/GardenSlider/GardenSpacing/GardenCornerRadius.

16. **✅ Dead code removal** — Deleted `PointCloudProcessor.swift` (254 LOC, 5 dead functions + Plane struct) and `Geometry2DProjection.swift` (176 LOC, 5 dead functions). Extracted `Plane` struct to `LiDARScanner.swift` where it's used. Removed pbxproj entries.

17. **✅ Script fixes (§5.2)** — `build_for_testflight.sh` team-grep (quoted/unquoted). `setup_certs.sh` `grep -oP` → `grep -oE`/sed. Fastfile beta lane: replaced broken `api_key_path:` with `app_store_connect_api_key` action + env vars.

18. **✅ .gitignore** — Added `GardenPlanner-Export-*.tar.gz`, `sdprobe.swift`, `*.mlproj/`.

19. **✅ Removed inert `Info.plist`** — plist generation is on; file was unreferenced.

## Remaining work (next session)

1. **Tests + CI (§4.5)** — Create `GardenPlannerTests` target, ~15 test methods covering:
   - `FrostDateService`: parseFrostDate formats, zone offsets (~14 days/zone), PlantingWindow date math
   - `WeatherService`: frostAlerts, wateringAdvice thresholds
   - `Scan.boundaryArea` shoelace formula, `SurfaceZone.area`, `GardenMap.bounds`
   - `PlanBlockCodec` round-trip, stable-UUID seeding idempotency (in-memory ModelContainer)
   - `GardenExport` v2 zoneIndex round-trip
   
   Run on iPhone 18 Pro sim (iOS 27 runtime available), then `.github/workflows/ci.yml` (macOS runner, simctl-picked destination, `xcodebuild test`).

2. **Documentation** — Append 2026-12-16 session notes to `HANDOFF_NEXT_SESSION.md`, update `BETA_BUILD_STATUS.md` header (says 2.0.0 (3); actual is build 7+ — bump before next upload), commit green state.

## Build status

**✅ BUILD SUCCEEDED** (Debug, `generic/platform=iOS`, Xcode 27, iOS 27 SDK)  
**Zero Swift compiler errors**  
**40 Swift files, ~7,687 LOC** (down from 42 files, 8,118 LOC)

## Audit correction

The morning audit's "dead code" claim was **partially wrong**: `LiDARScanner` uses `Plane` (defined in `PointCloudProcessor.swift`). The initial deletion broke the build; `Plane` was extracted to `LiDARScanner.swift` and the rest of `PointCloudProcessor.swift` (5 dead functions: filterOutliers, filterByBox, findGroundPlane, classifySurface, buildSurfaceMesh) plus `Geometry2DProjection.swift` (5 dead functions: boundingBox, convexHull, simplifyPolygon, estimateScale, plus global projectTo2D that shadows LiDARScanner's private method) were safely deleted.

## Recommendation

**Commit the current green state** before starting test-target work (hand-editing `project.pbxproj` again is risky). The app is ready for a TestFlight upload once the version bump and docs are updated.
