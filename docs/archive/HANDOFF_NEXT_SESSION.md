# Handoff — Garden Planner App (Current State)

**Date:** 2026-10-04 (updated 2026-12-16 — see top priority below)  
**Status:** ✅ Main app + Spike both build green · 42 unit tests passing · Pushed to GitHub · Ready for TestFlight

---

## ⚠️ TOP PRIORITY (found 2026-12-16 evening, during test-target work)

**CloudKit sync has never actually worked — schema validation fails on to-many optionality.**

The test-host app's console revealed the real container error (the local-only fallback added per audit §3.2 masks it):

```
CloudKit integration requires that all relationships be optional, the following are not:
Garden: plantInstances / Garden: scans / Garden: surfaceZones /
Profile: gardens / SurfaceZone: plantInstances
```

Two of three validation errors are NOW FIXED (verified by the host-app log shrinking): missing inverse on `Garden: profile` (added `Profile.gardens`) and PlanBlock's non-optional attributes without defaults (added `= ""` / `= Data()`). What remains: SwiftData marks non-optional `[T]` arrays as required relationships; CloudKit requires ALL relationships optional. Community-confirmed fix (Swift forums #80536, SO 77592493): declare to-many as `[T]?`.

**Probe results (2026-12-16):** making the 5 arrays optional compiles — inverse keypaths (`\Garden.plantInstances` etc.) ACCEPT optional arrays (only 2 model-level errors, both trivial reads). Reverted because the full blast radius is ~56 view/service call sites + 7 mutation sites (`append` on optional arrays needs read-modify-write assignment to stay tracked by SwiftData), and sync can't be verified without two physical iCloud-signed-in devices. That refactor belongs in its own session with device testing, NOT squeezed into a release-prep session.

**When fixing:** (1) make the 5 arrays `[T]?`, (2) convert reads to `?? []`, (3) convert `x.rels.append(y)` → `x.rels = (x.rels ?? []) + [y]`, (4) verify the container builds WITHOUT the fallback NSLog on a simulator, (5) test on two iCloud devices, (6) deploy the CloudKit schema in the dashboard (Production environment) with the upload, (7) consider adding `remote-notification` background mode (NotificationListener warns it's missing).

**Impact until fixed:** app runs local-only on every device (graceful fallback, no crash — same behavior as the last shipped build, which predates CloudKit). No data loss; sync silently absent.

---

## Where things stand

- **App builds clean** on Xcode 27.0 / iOS 27 SDK / Swift 6.4 (deployment target iOS 17.0, bundle `com.josephwoods.GardenPlanner`, team `VDWDUNC9R2`, version 2.0.0 (3)). Command-line `xcodebuild` → `** BUILD SUCCEEDED **`; remaining warnings are deprecation-only.
- **Repo:** https://github.com/woodzieman/GardenPlanner (public; make private if you prefer — no secrets in it: `.gitignore` excludes `*.p8` keys, `fastlane/app_store_connect_api_key.json`, fastlane output, xcuserdata, scratch).
- **Plant database (121 varieties) now actually loads** — two data/schema mismatches had been silently breaking the JSON decode and falling back to 8 demo plants. Both fixed and runtime-verified (see BETA_BUILD_STATUS.md).

## What the user needs to do (TestFlight)

1. Open `GardenPlanner/GardenPlanner.xcodeproj` in Xcode
2. Signing is already set to team `VDWDUNC9R2`; create a TestFlight distribution certificate/provisioning profile if Xcode asks (or use automatic signing)
3. Select a device destination (Any iOS Device) → Product → Archive → Distribute App → TestFlight
4. Bump MARKETING_VERSION/CURRENT_PROJECT_VERSION as needed (set in project settings; Info.plist is generated)

## Next work for agents (priority order)

1. **ScanCaptureView** is a placeholder UI (black box) — the LiDAR pipeline (`LiDARScanner.swift`, using iOS 27 `frame.sceneDepth`) is real; build a proper camera/preview UI
2. **Weather geocoding** is a small lookup table — add proper geocoding fallback
3. **PlantDetailView** — show barcode (`variety.barcode`)
4. **LayoutEditorView.isValid** is a placeholder — implement real light/moisture matching (GardenModel has a working `approximates`-based version to reuse)
5. **Spike project** is now fixed (see below) — run `GardenPlannerSpike/` on a LiDAR device, fill `SPIKE_GATE.md`

### Spike project — now buildable (fixed in this session)

The Spike project's obsolete ARKit API references (`supportedScenes`, `sceneReconstruction`, `hasIPhoneAir`, `SceneCapture`, `ARKitSession`) were replaced with iOS 27 API:
- `GardenPlannerSpike.swift`: `checkLiDARCapability()` → uses `ARWorldTrackingConfiguration.isSupported` + `supportsFrameSemantics([.sceneDepth])`
- `ScanCaptureView.swift` (CameraPreviewView): `sceneReconstruction = .mesh/.localMapped/.deviceDepth` → `frameSemantics = [.sceneDepth]`
- `ScanMapView.swift` (iOS 27 Canvas API fixes):
  - Canvas closure second param is `CGSize`, not `CGRect` — construct `CGRect` from `size`
  - `Path(rect:)` → create `Path()` then `addRect(rect)`
  - `addEllipse(at:width:height:)` → `addEllipse(in:)` with `CGRect`
  - `.color()` is a Canvas property, not a function — use `.color(color)`
  - All `Text` cases in `statusLabel` switch must have identical modifier chains (same font, no extra modifiers on one case)
- Spike Scanning files (`LiDARScanner.swift`, `PointCloudProcessor.swift`, `Geometry2DProjection.swift`) were already correctly replaced by the previous agent

## Critical iOS 27 API gotchas (verified against the iOS 27 SDK — do not regress)

- **iOS 27 SDK removed old ARKit depth APIs**: `ARFrame.depthData`, `isLiDARDepthInformationEnabled`, `supportedScenes`, `unprojectPosition`. Use `frame.sceneDepth` (CVPixelBuffer) + `camera.projectionMatrix` (property). Never use the removed ones.
- **Swift 6.4 SwiftData `@Model` macro rejects shorthand enum defaults** — write `= PlantStatus.planted`, not `= .planted`. Tuples are not persistable in `@Model`.
- `SpatialTapGesture.onEnded` hands you `Value` — read `.location` for the CGPoint.
- SwiftUI `Canvas { context, size in }` — the second parameter is **CGSize**, not CGRect.
- pbxproj: `objects` dict closes with `};`; subgroups use `path = X;` not `name = X;`. After adding/removing source files, run `python3 regenerate_pbxproj.py` (repo root).

## 2026-10-07 session

- **LiDAR battery saver** (`LiDARScanner` + `ScanCaptureView`):
  - `batterySaver` toggle — fixed 15 Hz capture via `preferredFrameRate` (sensor work scales with frame rate, so this is the biggest single drain reduction; point-cloud quality is unaffected). Normal mode uses the system-managed rate, which ARKit lowers on its own under Low Power Mode. Toggle works mid-scan (session re-run with empty options — tracking state preserved).
  - Background pause/resume: `scenePhase .background` → `pauseForBackground()`, `.active` → `resumeFromBackground()` (session re-run without `.resetTracking`, so the accumulated point cloud is kept). Fixes a silent data-loss bug when the app was switched away mid-scan. ARKit is foreground-only — "background rendering" is not possible on iOS; the battery lever is frame rate, not rendering (the view was already a non-rendering black box).
  - `cancelCapture()` on sheet dismissal — a running ARSession was previously left draining battery after Cancel.
- **Watering advice** (`WeatherService` + `WeatherView`): new "Watering" section in Weather — one row per planted variety (harvested/dead excluded), combining the 3-day precip + heat + humidity from the existing keyless Open-Meteo forecast with each plant's `WaterNeed` and its zone's wetness (the differentiator). **WeatherKit was evaluated and deferred**: it costs a WeatherKit entitlement + provisioned API key (team-scoped — collides with the unresolved team-ID confusion) and a second weather source of truth, for data we already fetch keyless. Revisit only if Open-Meteo proves unreliable (no SLA).
- All changes in existing files → no pbxproj change.
- **Upload complete (2026-10-07)**: `asc xcode archive` + `asc xcode export --wait` → build **2.0.0 (4)** uploaded to App Store Connect via the Xcode-logged-in account (team `2LFBN27WK8`, "JOSEPH TOMAS WOODS"). Processing in App Store Connect; check https://appstoreconnect.apple.com → My Apps → TestFlight. Note: the pbxproj team was temporarily set to `VDWDUNC9R2` (per the API key), but xcodebuild has **no account** for that team on this Mac, so it was reverted to `2LFBN27WK8` — the team that owns the app record and all distribution certs.
- **iOS 27 SDK gotcha (do not regress)**: ARKit removed `preferredFrameRate` / `automaticallyConfigureFrameRate` / `cameraResolution`. Battery-saver now selects the smallest `ARConfiguration.VideoFormat` from `ARWorldTrackingConfiguration.supportedVideoFormats` (type is `ARConfiguration.VideoFormat`, not `ARVideoFormat`). Session frame rate is fully system-managed.
- **appstore-cli (ohmguru/AppStoreConnectCLI)** installed from PyPI as `appstore-cli 0.1.1`; binary at `~/Library/Python/3.9/bin/appstore` (not on PATH — add it or use the full path). The brew tap formula and the repo's git build both produce a broken `UNKNOWN` package (pyproject metadata not parseable by pip 21). Its auth: `appstore auth setup`.
- **API key fix needed (user action)**: `fastlane/app_store_connect_api_key.json` has `issuer_id: "VDWDUNC9R2"` — a *team ID*, not an issuer UUID, so the `asc` CLI cannot authenticate (Apple rejects the JWT). Also that key belongs to team VDWDUNC9R2, a **different** account than the app. In the `2LFBN27WK8` portal: Users and Access → Integrations → App Store Connect API → copy the real Issuer UUID, then: `asc auth login --name GardenPlanner --key-id <KEY_ID> --issuer-id <UUID> --private-key ./AuthKey_<KEY_ID>.p8` (use `8X3D9HVL4K` if it was created under that account). Until then `asc builds info/list` and TestFlight group management don't work; uploads via `asc xcode export --wait` still do.

## Open items from the 2026-10-07 review (priority order)

1. **Spike gate** still unfilled — run `GardenPlannerSpike` on a LiDAR device and fill `SPIKE_GATE.md` (or decide manual-first).
2. **Signing team confusion**: pbxproj signs `2LFBN27WK8`, docs/generator say `VDWDUNC9R2`, two `.p8` keys on disk — pick one account, delete the other key, fix docs. (Blocks any WeatherKit entitlement work.)
3. Delete 4 of the 5 pbxproj generator scripts (they regenerate random IDs → 958-line git diffs; one hardcodes the wrong team; `GardenPlanner/regenerate.py` is broken — non-recursive file scan).
4. CloudKit sync honesty: wire `NSPersistentCloudKitContainer` + make models CloudKit-safe (`Scan.[Float]`/`[[Double]]` are not syncable), or remove the sync UI + entitlement for the beta.
5. Replace `build_for_testflight.sh` + Fastfile lanes with one `.asc/workflow.json` (asc not yet installed; the shell script's team grep is currently broken against the unquoted pbxproj line).

## Reference

- [PLAN.md](PLAN.md) — product plan · [BETA_BUILD_STATUS.md](BETA_BUILD_STATUS.md) — full build log + feature checklist · [QUICK_START_TESTFLIGHT.md](QUICK_START_TESTFLIGHT.md) · [docs/](docs) — App Store Connect checklist


---

## Session note — 2026-11-19: Season History / Rescan + export package

**Status:** Build green — BUILD SUCCEEDED, zero Swift warnings (only the benign appintentsmetadataprocessor one), zero errors.

This session added the last Phase Three gap and prepared the app for export to another machine.

### New feature: Season History (Track → Season History)
- Services/SeasonService.swift: bucket gardens by last-activity year; per-season stats (scans / plants / plantable area / last activity); season-over-season deltas; idempotent restoreSeason() that past zones + plants into the active garden (re-linking plants to their restored zone). CloudKit-safe (value types + UUIDs).
- Views/SeasonHistoryView.swift: grouped-season UI with a "Restore this season" flow; new entry in the Track hub (TrackView.swift).
- Added restoredFromGardenID: UUID? to SurfaceZone + PlantInstance (so a restore is idempotent and provable).
- Registered both files in project.pbxproj (PBXFileReference + PBXBuildFile, group children, Sources phase). Commit: 682a700.

### Verified already implemented (no new work this session)
- CloudKit full-content sync is done: single private DB (iCloud.com.josephwoods.GardenPlanner), all models registered, no .unique constraints, Scan geometry stored as a Data blob (CloudKitGeometry). Resolves prior open item #4.
- Planting calendar with indoor-start vs direct-sow (sowOffset / transplantOffset / directSowBuffer) — done in a prior session.

### Export package
- GardenPlanner-Export-20261119-143200.tar.gz (repo root): clean tracked source (app + spike via git archive), a continuation README.md, and captured build/ logs (clean build log + git history). Excluded: .p8 keys, real fastlane key, the docs marketing site, the parked on-device plant ID (MyMultiLabelImageClassifier.mlproj/), and sdprobe.swift.

### pbxproj-registration lesson (restatement — easy to regress)
New .swift files are NOT auto-included. Register each file in 4 places: PBXFileReference, PBXBuildFile (... in Sources), the group children (match the group path — Services / Views / …, which sets the on-disk path), and PBXSourcesBuildPhase.files. Copy working lines and substitute only the 32-hex UUIDs; never hand-write the trailing */ comment. Build-file / file-ref entries use 2 tabs; group-children + phase entries use 4 tabs.

### Build command (verbatim)

    xcodebuild -project "/Users/josephwoods/Documents/Garden planner app/GardenPlanner/GardenPlanner.xcodeproj" -scheme GardenPlanner -destination "platform=iOS Simulator,name=iPhone 17" build


---

## 2026-12-16 Evening — Audit Re-run & Fixes Verified

**Status:** ✅ All High/Medium findings fixed · BUILD SUCCEEDED · 40 Swift files, 7,687 LOC

### Completed fixes (19 items)

**High severity:**
- Weather parser: removed sunrise/sunset, added temperatureMax, single fetch, no Kansas default
- CloudKit container: local-only fallback on failure (no more launch fatalError)
- Plan-block seeding: store-gated idempotent + stable UUIDs for curated blocks

**Medium severity:**
- Export zone membership: zoneIndex field, version 2, backward-compatible
- Units: areaString/lengthString helpers wired into LayoutEditor, ManualMapEditor, GardenMapExporter, ScanCaptureView
- Barcode contract: onSave closure wired, fake delay removed, save confirmation added
- Dead banners: PlanApplySheet → alert, GardenExportView → alert
- TasksView: collapsible Completed section

**Additional:**
- PlantDetailView: sowMethod-branching guidance
- ScanCaptureView: garden context passed, no orphan Scans
- BarcodeScannerService: session config bug fixed
- JournalView: dead state removed
- SettingsView: LiDAR clobber removed
- DesignSystem: unused components removed
- Dead code: PointCloudProcessor.swift + Geometry2DProjection.swift deleted (Plane extracted)
- Scripts: build_for_testflight.sh, setup_certs.sh, Fastfile pilot lane fixed
- .gitignore: junk artifacts added
- Info.plist: inert file removed

### Remaining work

1. **Tests + CI (§4.5)** — Create GardenPlannerTests target, ~15 test methods, CI workflow
2. **Documentation** — Update HANDOFF, bump BETA_BUILD_STATUS version, commit green state

### Build verification

- **BUILD SUCCEEDED** (Debug, generic/platform=iOS, Xcode 27, iOS 27 SDK)
- **Zero Swift compiler errors, zero warnings**
- **30 files changed** (git status)

**Recommendation:** Commit the current green state before starting test-target work.

---

## Ground orientation & shade characteristics (2026-12-16, post-2.2.0)

**Feature:** the app can now determine the orientation of scanned ground (tilt + compass aspect) and derive shade characteristics for the area.

### What was added

- **`Scanning/GroundOrientation.swift` (new):**
  - `GroundOrientation` — tiltDegrees, aspectDegrees (compass bearing of steepest downhill), hasNorthReference, plane normal; `isFlat` / `aspectCardinal` helpers.
  - `GroundOrientationService.fitPlane` — true least-squares (PCA) plane fit via a closed-form 3×3 symmetric eigensolver (smallest eigenvalue = normal), with a scale-relative degeneracy gate (collinear/isotropic clouds fall back to a horizontal plane).
  - `GroundOrientationService.orientation(plane:hasNorthReference:)` — downhill vector → compass bearing via the verified ARKit convention: with `.gravityAndHeading`, world **+X = east, +Y = up, −Z = true north, +Z = south**; bearing = atan2(downhill.x, −downhill.z).
  - `SunGeometry` — declination/hour-angle solar position (equinox/solstice altitudes verified against hand calculations), sun vectors in the world frame, and `exposure`/`sunIndex` (0–100, normalized against flat open ground the same day → same semantic as `SurfaceZone.lightLevel`).
  - `ShadeProfile` — today's index + morning/midday/afternoon windows + winter/summer solstice indices; `label` reuses `SurfaceZone.lightLabel(for:)` bands (extracted as a static so scan-derived and manual levels label consistently).
- **`LiDARScanner.fitGroundPlane` was a stub** that always returned normal = (0,1,0) — replaced with the real fit, so tilted ground now yields tilted normals. `processToMap` computes `groundOrientation` (north reference = `.gravityAndHeading` config **and** Location Services available/enabled) and carries it on `GardenMap.orientation`.
- **`Scan.orientationData`** (new optional `Data?` property-list blob, same CloudKit pattern as `geometryData`) persists orientation; computed `Scan.groundOrientation` decodes it. `ScanCaptureView.saveScan` passes `map.orientation` through.
- **Info.plist fix (important):** added `INFOPLIST_KEY_NSLocationWhenInUseUsageDescription` to both app configs. Per Apple's docs, `.gravityAndHeading` requires location text — without it the alignment silently degrades to gravity-only and compass aspect could never work on any device. First LiDAR scan will now prompt for location; nothing is stored or shared.
- **`ScanCaptureView`:** "Ground orientation" card after processing — tilt, compass aspect (or an honest "direction unknown" for non-LiDAR/gravity-only scans), estimated sunlight with the shade summary, and a caveat that trees/fences/buildings aren't detected. Latitude is resolved best-effort via CLGeocoder from `Profile.location` (same pattern as WeatherView; falls back to 39°N Kansas).

### Verification

- `GroundOrientationTests` — 20 tests: plane fit on synthetic E/S/N-tilted planes, tilt-only without north reference, degenerate-cloud fallback, eigensolver (diagonal + isotropic), cardinal names, equinox/solstice noon altitudes (51°/74.4°/27.6° at 39°N), sunrise-east & winter-sun-south vectors, flat = 100 exposure, uncapped winter-noon incidence physics (south > flat > north), morning-east asymmetry, label bands, Scan plist round-trip.
- **78/78 tests green** (58 existing + 20 new), zero new compiler warnings, pbxproj lints clean.

### CloudKit schema note

`orientationData` is an optional scalar field — schema-safe per the 2026-12-16 lessons (defaults/optionals everywhere). Remember to **deploy the updated schema to Production** in the CloudKit dashboard when releasing, like previous schema changes.

### Future work

1. **North-align the 2D map projection** — `projectTo2D` currently uses an arbitrary plane basis (`cross(normal, (1,0,0))`); with the north convention known, the boundary/heightmap could be rendered north-up with a north arrow in LayoutEditor. Stored scans don't record their basis, so old and new maps would need a migration note or basis stamp in `GeometryBundle`.
2. **Prefill `SurfaceZone.lightLevel`** from the scan's `ShadeProfile.sunIndex` when creating zones from a scanned boundary (the `SunRequirement.approximates(lightLevel:)` matching already consumes it).
3. **Manual north calibration** for non-LiDAR (`.gravity`) scans — e.g., a "point the phone at north" step — so tilt-only scans can still get aspect + shade estimates.
4. **Obstruction shading** (trees, fences, buildings) is out of scope — ground-plane slope/aspect only; the UI says so explicitly.
