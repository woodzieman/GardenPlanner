# Garden Planner — TODO

> **Updated 2026-12-26.**
>
> **✅ Suite is green: 392 tests, 0 failures, `** TEST SUCCEEDED **`, exit 0**
> (iPhone 18 Pro simulator, Xcode 27.3, iOS 26 floor / Swift 6; unsigned
> `CI_UNSIGNED` path verified). 22 test files. Repo version is **2.6.0 / build 19**
> (unreleased: iOS 26 / Swift 6 migration, §5 backlog, Seed Starting tab,
> the §7 tray drag-select / Siri batch, and the full Spanish localization).
> Last uploaded build is **2.4.2 / 16** (App Store Connect/TestFlight
> 2026-12-24; ASC state `VALID`). Physical LiDAR validation remains pending.
>
> Full history: `git log` + `docs/archive/`.

## 1. Reproduce

```bash
cd GardenPlanner && xcodebuild test -project GardenPlanner.xcodeproj \
  -scheme GardenPlanner \
  -destination id=B27B9B00-19C2-4823-BFCA-B9A0ACFA9543 \
  -derivedDataPath /tmp/dd_tests \
  CODE_SIGNING_ALLOWED=NO SWIFT_ACTIVE_COMPILATION_CONDITIONS=CI_UNSIGNED test
```

> **Never pass `CODE_SIGNING_ALLOWED=NO` alone.** It strips the CloudKit
> entitlement and the test host crashes on launch (verified). Unsigned runs
> must also pass `SWIFT_ACTIVE_COMPILATION_CONDITIONS=CI_UNSIGNED`, which makes
> `ContainerSetup` skip the CloudKit tier. Signed builds need neither flag.

## 2. 🔒 Blocked on you — user action

### 1. LiDAR-device pass (needs a LiDAR iPhone/iPad)

The 2026-12-24 scan fixes are simulator-tested only. On device, verify:

- Depth unprojection with a real perspective matrix (was returning ~0.2 m
  for a 2 m depth — this is the highest-value check).
- Full walk → processing → save → **Make Zone** flow in Garden Detail /
  Layout, and `ScanDetailView` re-view (mesh + 2D map).
- Scan Again, Save again, point-cloud-full, pause/resume on backgrounding.
- VoiceOver + largest-text-size pass over the custom-drawn surfaces
  (map-editor canvas, scan preview). Semantics are implemented; this is
  the human verification.

### 2. TestFlight + App Store release

- Build 16 (2.4.2) was uploaded to App Store Connect/TestFlight on 2026-12-24;
  ASC reports `VALID`. External-group distribution and Beta App Review were
  not performed; use the `distribute` lane if needed. Privacy questionnaire:
  `docs/AppStoreConnect_Checklist.md`, `docs/privacy.html`.
- **2.6.0 / build 19** (Seed Starting + Siri/App Intents + the §7 batch +
  full Spanish localization) is committed and test-green. Upload requires a
  machine with the Apple Distribution certificate for team `2LFBN27WK8`
  (the dev environment here has none) — run `fastlane beta` there.
- Confirm whether any `AuthKey_*.p8` files were ever committed (no `.p8`
  path appears in git history — likely never) and **revoke any old keys**
  in the portal if unsure.

## 3. ✅ Closed 2026-12-24

### Fifty improvements (see `IMPROVEMENTS_2026-12-24.md`)

Scan/math hardening, data-safety clamps, case-insensitive companion
matching, rotation tie-breaks, frost-date parsing, geocoding cache,
UI guards (degenerate polygons, plantable area), CI JSON validation,
and 20 new tests in `ImprovementsTests.swift`.

### Scan pipeline (the biggest problem)

- **Depth unprojection was broken on real hardware.** The clip-vector
  formula only worked under an identity projection matrix (the only matrix
  the tests used). Now: unproject the pixel ray to the far plane, rescale
  to the measured forward depth. Regression test:
  `testPerspectiveMatrixRecoversMeasuredDepth`.
- **Scans were dead ends.** Nothing converted a scan boundary into a
  garden area — `Garden.totalArea` was always 0 after a scan. New
  `ScanZoneFactory` (boundary → `SurfaceZone`, deduped, light level from
  the shade model) and `ScanDetailView` (re-view saved scans via
  `Scan.buildMesh()`), wired into Garden Detail and Layout.
- **RANSAC** 60 → 200 iterations with early exit; keeps any up-facing
  plane instead of falling back to the lowest 20% of points.
- **ScanMesh** now builds ground cells (height 0) — full surface instead
  of isolated bumps; flat gardens produced no mesh before.
- Capture UX: Scan Again, Save again on failed save; manual editor
  persists its zone explicitly.
- Live capture preview: throttled, bounded point-cloud snapshots now build a
  provisional 3D mesh and a translucent distance guide during the walk. The
  final processed mesh is still authoritative; physical LiDAR validation
  remains pending.

### File splits (§9.4 / G-14, completed)

`ScanCaptureView` 660→473, `GardenPlanner.swift` 738→412,
`ReminderEngine` 625→422 (+ `ReminderModels`, `ReminderFrostMath`),
`SettingsView` 541→332, `WeatherService` 427→218, `RemindersView`
474→428. Preservation data split by family (nine `Preservation*Data.swift`
files + recipe extensions). `PreservationRecipe` is a factory (204 call
sites), not an orphan view — resolved.

### CI hardening (Improvement 3)

Xcode pinned to the 27/26 lines (fail fast otherwise), `CI_UNSIGNED`
unsigned-build path, executed-vs-defined test-count guard, README
headline-count guard, clean-tree checks before/after. **Remaining:** broader SwiftFormat style normalization; CI now pins
SwiftFormat 0.58.7 and checks trailing whitespace.

### Localization (G-10, infrastructure)

`Localizable.xcstrings` at 710 keys, Spanish complete: 373 originally
Xcode-extracted simple strings (English source; symbol generation
disabled — punctuation-only key collisions) plus 337 added since (the whole-app simple-string pass, the interpolated-string batch, the row-helper labels, the onboarding/validation captions, the multi-line main-tab pass, and the two printf-key safety-audited batches).
Interpolated keys are the printf format strings the runtime actually
looks up (`%lld plants in this garden` — verified by dumping
`LocalizedStringKey.key` via Mirror and against the compiled
`es.lproj/Localizable.strings`); es values preserve specifier count and
order, so a format mismatch can never misformat at runtime (unmatched
keys simply fall back to English). **Remaining:** the gaps documented
under §4 item 3 (skipped literals, String-typed contexts, human QA).

### Earlier closures (see git log)

Plant-database collapse (159 varieties, per-variety loader), N1–N5,
audit passes 2026-12-17 ×2 and 2026-12-18, builds 13–14 TestFlight,
reminders feature, accessibility / `@Observable` / collector migrations.

## 4. Open (not blocked)

1. ~~Full-tree SwiftFormat style normalization~~ — **closed 2026-12-26:**
   whole tree normalized with the pinned SwiftFormat 0.58.7 (the same build
   CI uses): 125/129 files, +2,769/−1,787 — 120-col wrapping, trailing
   whitespace, operator spacing, `redundantRawValues`. The config itself
   needed fixing first: 0.58.7 rejects the old option names
   (`swift-version`/`indent-width`/`max-line-length`); corrected to
   `--swift-version`/`--indent`/`--max-width`. The config had never been
   executed before this pass, and CI auto-loads `.swiftformat` from the repo
   root, so CI's lint would have failed on the old config too. Verified:
   idempotent lint (0/129), CI trailing-whitespace lint clean, string-literal
   multiset audit (only interpolation-internal wraps and name-identical
   CodingKeys raw values changed — both behavior-preserving), and the full
   suite green.
2. ~~Translations: pick up + translate the new Today / boundary-editor
   literals~~ — **closed 2026-12-26:** the catalog is at 397/397 keys with 0
   missing Spanish (verified against `Localizable.xcstrings`).
3. ~~Spanish coverage for the seed-tray / Siri surfaces~~ — **closed
   2026-12-26, scope widened to a whole-app simple-string pass:** 184 keys
   added to `Localizable.xcstrings` (397 → 581; pure additions, en == key,
   `extractionState: manual` like the rest of the manual catalog). Covered:
   the seed-tray/Siri surfaces (view labels, dialogs, intent titles via
   `LocalizedStringResource`, `@Parameter` titles/descriptions) plus every
   other simple (non-interpolated) view-API literal the sweep found — LiDAR
   scan detail, plan library, watering plan, task library, journal timeline,
   frost alerts, map editor, export, onboarding/save alerts — including
   ternary branches (`? "A" : "B"`). Terminology matched to the existing
   catalog (boundary→límite, mesh→malla, frost→helada, zone→zona, plan→plan,
   garden→huerto, journal→diario) and its tú-imperative register for
   sentences / infinitive for labels. Verified: `json.tool` clean (CI's
   check), build + full suite green (actool compiles the catalog).
   **Interpolated strings — closed 2026-12-26** (no Xcode extraction pass
   needed after all): 58 keys added (581 → 639). The runtime lookup key
   for `Text("…\(expr)…")` is the *printf format* string — `%lld` for
   Int, `%@` for String/`.formatted(...)`, `%lf`/`%f` for Double/Float
   (verified by dumping `LocalizedStringKey.key` through Mirror;
   `LocalizedStringResource` — used by intent dialogs — uses the same
   mechanism), so the manual keys are exactly what Xcode extraction would
   write; a future extraction pass will find them already present. es
   values keep specifier count + order (safety: keys that don't match fall
   back to English, and a matched key always agrees on argument count, so
   a bad translation can't crash or misformat). Skipped by design:
   plural-hybrid literals (`cell\(count == 1 ? "" : "s")` — the ""/"s"
   hack can't produce grammatical Spanish; needs a source refactor to
   String-Catalog plural variations), optional-chain / Bool / unknown-type
   interpolations (Bool & Optional hit a deprecated *unlocalized* fallback
   in `LocalizedStringKey` anyway), `Summary("…\(\.$param)")` parameter
   references, and String-typed contexts the catalog can't localize
   (`statRow`/`infoRow` labels, enum `.label`s, `DisplayRepresentation`,
   `SeedTrayIntentError.message`, SpotlightIndexer attributes, `Text`
   ternaries with String branches, `LabeledContent(value:)`, and the
   service-generated `Recommendation`/`GardenReminder` strings — all
   plain `String`). The row helpers (`statRow`/`infoRow`) were converted
   to `LocalizedStringKey` labels (+4 keys: Trays/Cells/Sown/Type,
   catalog → 643); `SeedTrayIntentError.message` stays `String` on
   purpose — its messages are asserted verbatim in `GardenIntentsTests`
   and the Siri error surface gains little from localization. **Still open:** a human Spanish QA pass across the remaining screens.
   The Spanish-locale render pass is done: the app was relaunched on the
   iPhone 18 Pro simulator with `-AppleLanguages "(es-ES)"`, onboarding
   renders in Spanish, and the pass surfaced the last onboarding gaps —
   six interpolated strings the extractor had skipped as unknown-typed
   (`Zone %lld — used for all planting dates`, the two `… from %lld to
   %lld …` zone captions, `Onboarding progress: Step %lld of %lld`, and
   the two frost-date validation captions) plus `checkLiDARStatus()`'s
   four status strings (String-returning, so never localized) — all
   fixed (+10 keys, catalog → 653; `checkLiDARStatus` now returns
   `LocalizedStringKey`). Re-render confirmed: "Zona 5 — se usa para
   todas las fechas de plantación". Suite green (392 tests, iPhone 18
   Pro).
   A second render pass over the main tabs (Huertos/Semillero clean;
   Plantas and Ajustes had gaps) closed them: the PlantListView
   scope/sort pickers now render `option.label` (LocalizedStringKey)
   instead of `option.rawValue`, `ClimatePhase.summary` returns
   `LocalizedStringKey` (`label` stays String — identical in Spanish,
   and reminder bodies interpolate it), and nine multi-line-call
   literals the original same-line extractor missed (search prompts,
   dialog titles, scan captions, the El Niño footer) joined the
   catalog (+15 keys, → 668); both tabs re-render clean.
   The interpolated-string inventory (179 UI-context literals) was then
   triaged by a balanced-paren tokenizer that assembles each runtime
   printf key and infers its specifier from the expression: 30 are
   pure numbers/symbols (nothing to translate) and 32 complex/ternary
   literals are deferred. Of the 36 cleanly-typed translatable
   literals, 24 were already in the catalog; the 8 genuinely missing
   were added (area/width `%@` strings, `Vertex %lld`, the task-library
   footer) → 676. The 81 declaration-dependent literals were then
   resolved — String-vs-Int enum `.rawValue`, bare locals, and method
   return types all verified against their declarations — of which 37
   were already present and the 34 genuinely missing were added
   (health-score, pollinator, scan/mesh, preservation-method, and
   map-editor strings) → 710. A whole-catalog safety audit confirms
   all 107 printf keys have es values whose specifiers exactly mirror
   the en key (0 mismatches = no format-string crash risk).
   **Remaining:** the 32 complex/ternary interpolated literals (e.g.
   `Delete "\(name)…"`, plural-ternary counts) are deferred as
   lower-value; the pure-number literals need no translation.
4. **GitHub push** remains separate from the App Store Connect upload; push
   the release commits if you want CI to see them (`origin` =
   `github.com:woodzieman/GardenPlanner`).

## 5. Improvement backlog — 2026-12-24

The 50-item GUI/app brainstorm is now tracked here. The first implementation
batch is small and verifiable:

- [x] Add a reload action to `PlantDatabaseDegradedBanner`; reload clears the
  session cache and reports whether the full database recovered.
- [x] Make the Plan Library empty state actionable with a **Create Garden**
  sheet instead of a dead-end message.

Next backlog items — completed 2026-12-25 (iOS 26 / Swift 6, 315 tests green):

- [x] Dynamic Type and VoiceOver pass over fixed-size charts and custom drawing.
  `@ScaledMetric` on the scan/mesh/map canvases and manual-editor canvas,
  GeometryReader-sized scanner aim frame; canvases already expose
  `accessibilityLabel`/`accessibilityValue` summaries.
- [x] Today dashboard (`TodayView` + pure `TodayService`): overdue/due-today
  tasks, frost risk from the cached forecast, harvest readiness, health
  recommendations, and upcoming tasks. First tab; offline, no fetch on load.
- [x] Garden-health recommendations (`GardenHealthService.recommendations`,
  surfaced in Planting Health and Today) and per-bed watering reminders
  (urgent beds → deduplicated due-today tasks from `WateringPlanView`).
- [x] Edit scan boundaries before converting (`ScanBoundaryEditorView`:
  drag vertices, tap edges to insert, vertex steppers; `ScanZoneFactory`
  boundary helpers + edited-boundary `createZone`).
- [x] Remaining GUI/feature items from the 2026-12-24 brainstorm that were
  tractable offline: Spanish localization (373/373), SwiftFormat config +
  CI Swift 6, deployment floor iOS 26 / Swift 6 language mode. The
  device-only items (LiDAR pass, VoiceOver human pass) stay in §2.

## 6. LiDAR improvements — 2026-12-25 (30 items, all implemented)

Audited the capture → unprojection → collector → RANSAC → heightmap → mesh →
persistence chain and fixed what was actually wrong or wasteful. Pure helpers
are pinned by `LiDARImprovementsTests.swift`; hardware-only behavior (real
depth/confidence buffers on a LiDAR device) still needs the §2 device pass.

### Capture & collector (1–10)

- [x] 1. **Depth-confidence filtering** — `DepthUnprojection.worldPoints`
  drops low-confidence (`0`) pixels when `sceneDepth.confidenceMap` is
  supplied; medium/high still count. `LiDARScanner` passes it through.
- [x] 2. **Named depth window** — `minDepthMeters` / `maxDepthMeters`
  replace the magic `0.001` / `25` in the pixel loop.
- [x] 3. **Target-based stride** — `sampleStride(width:height:targetPoints:)`
  aims at ~1024 points/frame on both axes (was `width / 32`); existing
  32×32 and 256×256 tests still pass exactly.
- [x] 4. **Tracking-state guard** — frames with `trackingState != .normal`
  are skipped in `processFrame`; relocalizing frames no longer poison the cloud.
- [x] 5. **Frame throttle** — `CaptureFrameThrottle` caps unprojection at
  30 Hz (15 Hz in battery-saver mode) on the delegate queue.
- [x] 6. **Sampled median distance** — `medianCameraDistance` samples up to
  512 evenly-spaced points instead of sorting every frame's distances.
- [x] 7. **Live-preview sampling cap** — `sampleForLivePreview` uses
  `ceil(count / max)`; the old floor division returned *more* than the cap
  for counts just above it.
- [x] 8. **Voxel overflow guard** — `VoxelCell.init` is failable; bad edges
  or out-of-range coordinates skip the point instead of collapsing into cell 0.
- [x] 9. **Distance only on append** — the collector records
  `currentCameraDistance` only when a batch actually added a point.
- [x] 10. **Stop re-entrancy guard** — `stopCapture` only runs from
  capturing/paused/pointCloudFull; a double-tap can no longer drain a
  published cloud and overwrite `.ready` with a spurious error. Sub-3-point
  clouds get a specific error instead of a generic processing failure.

### Math, mesh & orientation (11–20)

- [x] 11. **Seeded RANSAC** — `extractGroundPlane(points:seed:)` with a
  SplitMix64 generator; production uses the system generator, tests pin a seed.
- [x] 12. **`ScanError` is `LocalizedError`** — user-facing guidance per
  failure (no cloud / no ground plane / no boundary) instead of raw errors.
- [x] 13. **Boundary simplification** — Douglas–Peucker on hulls over 32
  vertices (tolerance = max(0.05 m, half a cell)) so noisy ground edges
  don't bloat the synced blob or the boundary editor.
- [x] 14. **`projectTo2D` skips non-finite points** (was appending NaN
  projections downstream consumers had to filter).
- [x] 15. **`ShadeProfile` input guards** — latitude clamped to ±90°
  (default when non-finite); non-finite normals fall back to horizontal.
- [x] 16. **Percentile mesh color scale** — 95th percentile of positive
  heights instead of the max, so one fence spike doesn't wash out relief.
- [x] 17. **`pointInPolygon` filters malformed vertices first** (a bad
  vertex could skip its edges and flip inside/outside).
- [x] 18. **Mesh build guards** — index reserve capacity, and
  `sceneKitGeometry` rejects non-multiple-of-3 index arrays.
- [x] 19. **Live preview uses RANSAC** — `LiveScanMeshBuilder` fits ground
  via `extractGroundPlane` (lowest-fifth fallback) and bounds the grid by
  ground inliers, like the final pipeline, instead of the lowest fifth by y.
- [x] 20. **`fitPlane` fallback through the centroid** — <3 points used to
  return a plane through the origin (`distance: 0`), misplacing every height.

### Persistence & UI (21–30)

- [x] 21. **Encode rejects non-finite heights** (`GeometryError.nonFiniteHeightmap`).
- [x] 22. **Decode rejects non-finite heights** in compact blobs.
- [x] 23. **`canMakeZone`** — Make Zone / Edit Boundary gate on
  `ScanZoneFactory.isValidBoundary`, not `hasGeometry` (a 2-vertex boundary
  rendered but could never convert).
- [x] 24. **Scan stamped with walk start time** (`scanner.scanStartDate`)
  instead of save time.
- [x] 25. **Indeterminate processing indicator** — the fill-fraction bar
  no longer shows a misleading full bar during pipeline processing.
- [x] 26. **No-depth guidance** — idle state explains the manual-map-editor
  path when `DeviceDiagnostics.sceneDepthAvailable` is false.
- [x] 27. **Zone names include the time** (`yyyy-MM-dd HH:mm`) so two
  same-day scans are distinguishable.
- [x] 28. **Frame throttle resets with battery-saver toggle** mid-scan.
- [x] 29. **Scan Quality section** in `ScanDetailView` — boundary vertices,
  height samples, mesh triangles (or why there is no mesh).
- [x] 30. **Test batch** — `LiDARImprovementsTests.swift` (18 tests) pins
  the pure helpers above; full suite stays green.

## 7. Tray drag-select + Siri/App Intents expansion — 2026-12-26

- **Tray grid drag-select** (`SeedTrayDetailView`): drag across cells to
  select whole rows/columns; bulk bar (Sow… / Mark… / Clear…) with select-all
  and a per-cell selection overlay.
- **App Intents expansion** (`GardenIntents.swift`): status, task
  add/complete, harvest, journal, and open-garden/open-tray intents. Loose
  task matching (exact → contains → word-overlap) now filters stopwords, so
  "water the tomatoes" can no longer match "Prune the roses" on "the" alone.
- **One AppShortcutsProvider, max 10 shortcuts**: the App Intents metadata
  processor rejects a second provider and caps the app at 10 shortcuts.
  `SeedTrayShortcuts` was merged into `GardenPlannerShortcuts`; the "Tray
  Status" phrase was dropped (Garden Status already folds in the tray
  roll-up). `SeedTrayStatusIntent` + its tested service stay for a free slot.
- **Deep links** (`DeepLinkRouter`) + **Spotlight** (`SpotlightIndexer`):
  Siri can open a specific garden/tray; scene wiring consumes pending routes.
- **Tests**: `GardenIntentsTests` (+35, in-memory container via the
  `CI_UNSIGNED` path); `LiDARImprovementsTests` compile errors fixed (tuple
  equality, real `ARCamera.TrackingState` cases, actor isolation) and two
  wrong expectations corrected (live-preview retention, collinear
  simplification). Suite 315 → **392 green**.

## Closed in sessions 1–4 (pointers)

Repo cleanup, spike-project removal, doc archiving, README rewrite
(session 4); the reminders feature, all §2–§8 audit fixes, key relocation
to `~/.private/keys/`, `ITSAppUsesNonExemptEncryption`, and the session-3
GUI batch (sessions 1–3). Per-item evidence: `git log` and
`docs/archive/`.
