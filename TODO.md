# Garden Planner — TODO

> **Updated 2026-12-17 (session 5 — dataset-integrity pass).**
>
> **✅ Suite is green: 259 tests, 0 failures, `** TEST SUCCEEDED **`, exit 0**
> (iPhone 18 Pro simulator, Xcode 27.2). The app builds and the whole suite runs.
>
> One real shipping bug was found and fixed underneath all this: **the plant
> database had been silently collapsing to 10 demo varieties** — the app shipped
> with 10 plants instead of 159. See §3.
>
> Full history: `git log` + `docs/archive/`.

## 1. ✅ Resolved — the 37 failures were all test bugs

The suite went red mid-session (5 test methods, 37 assertions) and is now green.
**Every one was a bug in the test, not in the product** — verified individually,
not assumed. Recorded because four of the five are traps worth recognising:

| Test | What was actually wrong |
|---|---|
| `testUniformDepthLiesOnAPlaneAtThatDepth` | Asserted a point at *exactly* `(0,0,depth)`. With `nx = x/(width-1)` an even-sized grid has **no** pixel on the optical axis (x would be 15.5). Now asserts the nearest sample is within 1%. |
| `testCameraTranslationMovesTheWholeCloud` | `p.x > 9.0` — but at the frame edge `nx` is exactly 1, so x lands *exactly* on 9.0. Boundary, not a bug. Now inclusive. |
| `testFrostDatesStayWithinASaneWindowForAnyInput` | Demanded a 120–300-day gap. In December the two frost dates are ~46 days apart because they straddle the **winter**, not a short season. Now bounds the span 30–330. |
| `testHeatRampRunsGreenToAmberToRed` | Three separate faults: a 10×1 grid given 2 samples; a 2×1 grid sampled at `w - w/8`, reading **past the buffer**; then a monotonicity claim on red-minus-blue when `elevationRamp` is **piecewise** (green→amber→red, so red peaks at the midpoint by design). |
| `testDatasetHasNoMixedFieldTypes` | `NSNumber(0) is Bool` is **true** in Swift, so `case is Bool` ahead of the number cases classified every `0` and `1` in the dataset as a boolean. Now discriminates by CF type id. |

**The lesson, twice over:** the product math was right every time. The depth
failure `3.4641016 != 2.0` is `2√3` — the corner distance of a plane at depth 2,
which is correct geometry. Suspect the assertion first.

**Reproduce:**

```bash
cd GardenPlanner && xcodebuild test -project GardenPlanner.xcodeproj \
  -scheme GardenPlanner \
  -destination id=B27B9B00-19C2-4823-BFCA-B9A0ACFA9543 \
  -derivedDataPath /tmp/dd_tests test
```

> **Never pass `CODE_SIGNING_ALLOWED=NO`.** It strips the CloudKit entitlement,
> the test host crashes on launch, and the suite reports a misleading result.
> This cost real time earlier in the session.

### Also verified: the untracked features are wired

TODO §4 listed 13 untracked files and flagged that the preservation views might
be unreachable. Checked by reference, not by eye — **all three are wired**:

- `PreservationMethodListView` ← `PlantDetailView`
- `TaskLibrarySheet` ← `TasksView`
- `ScanMeshPreview` ← `ScanCaptureView`

One genuine gap: `PreservationRecipe` is referenced by **no view** — it is only
used inside `PreservationLibrary`. Decide whether that is intended (a data type
behind the library) or a missing surface, before committing.

## 2. 🔒 Blocked on you — user action

### 1. Fresh App Store Connect API key (the only thing blocking the TestFlight upload)

Every `.p8` on disk returns `401 NOT_AUTHORIZED`. The two keys that were once
committed at the repo root still exist in git history — **revoke them** in the
portal if you haven't.

1. App Store Connect → *Users and Access* → *Integrations* → *App Store Connect
   API* → *Team Keys* → **Generate API Key** (App Manager role).
2. Note the **Key ID** and the **Issuer ID** (the UUID on that same page —
   *not* the team ID; a team ID there causes a silent 401 at upload).
3. Save the `.p8` to `~/.private/keys/` (outside the repo) and fill in
   `fastlane/app_store_connect_api_key.json` (gitignored) — template in README.
4. Upload: `HOME=/Users/josephwoods fastlane beta` from the repo root.

**This now matters more than it did:** external testers are on build 12, which
predates the timing-model and planting-season commits (audit N6). They are
running a build where garlic and tulips are still scheduled in April. Ship 13
as soon as §1 is green and the key exists.

### 2. LiDAR-device pass (needs a LiDAR iPhone/iPad)

- On-device scan regression pass — map-editor zoom/pan and scan-flow changes.
- Cover the newer surfaces too: `ScanGeometryPreview`, the collector pump, voxel
  dedup.
- VoiceOver + largest-text-size pass over the custom-drawn surfaces (map-editor
  canvas, scan preview). The *semantics* are already implemented (§3); this is
  the human verification that they read correctly.

### 3. App Store release (after TestFlight sign-off)

- Submit with the privacy questionnaire; `docs/AppStoreConnect_Checklist.md`
  has the listing steps and `docs/privacy.html` is the privacy-policy page.

## 3. ✅ Closed this session

### The one that mattered: the plant database was collapsing to demo data

38 of 159 varieties in `plants.json` carried `"antagonists": "Potatoes"` — a
bare **string** where `Variety.antagonists` is `[String]`. One `Decodable`
failure failed the whole file, and the loader's catch block replaced all 159
varieties with the 8-variety demo set. Every feature keyed off the database —
search, companions, planning, the preservation catalog — went dark with nothing
but an `NSLog` to show for it.

Those 38 rows are exactly the +38 varieties added in `a1f99e7` (timing model
v2.1.0), so **the bug shipped with that commit.**

Fixed three ways:

1. **Data repaired** — 38 string fields → arrays; `—`/empty → `[]`; the
   `spacing`/`depth` int-vs-float drift normalised so every field has one type.
2. **Loader hardened** — `PlantDatabaseService.loadCachedVarieties()` now
   decodes **per-variety** via `JSONSerialization`, so one bad row costs one
   plant instead of the database. Skipped rows are named in the log and
   exposed via `skippedVarietyNames`.
3. **Guarded by tests** — `testBundledDatasetIsNotTheDemoFallback` (this is the
   test that *found* the bug), `testNoVarietyIsSilentlySkipped`,
   `testDatasetHasNoMixedFieldTypes`, `testCompanionAndAntagonistFieldsAreArrays`.

### Audit findings closed

- **N1** — the 4 depth tests no longer skip. `makeDepthBuffer` now asks for
  `OneComponent32Float` ('L00f') with no IOSurface properties, the format
  `worldPoints` already accepts and its comment already names as what tests
  synthesize. The unprojection math — sphere mapping, out-of-range rejection,
  camera translation, stride — had **zero CI coverage** and is now covered.
  This is what exposed the dataset bug and the wrong plane/sphere premise.
- **N2** — `PlantInstance.sowDate` no longer adds the frost-relative
  `directSowBuffer` to a planting date for direct-sow crops. Sowing *was*
  planting: one event, one date. A hardy crop planted on its ideal date used to
  display a sow date 60 days earlier than itself.
- **N3** — USDA zone parsing. `FrostDateService.parseZone` takes the leading
  digits (so `"5b"`→5, `"10"`≠1), clamps to 3…10, returns nil only with no
  digit at all. Settings normalises on save and shows what the value will be
  used as *before* saving. `"99"` used to produce a first frost in 2029 and a
  last frost in 2022 with zero feedback.
- **N3 (comments)** — the frost-table comments contradicted their own formulas
  (zone 5 first frost: comment Oct 15, formula Oct 13; zone 10: Jan 1 vs
  Dec 22). Comments now carry the values the formula actually produces, and
  `testDocumentedFrostTableMatchesTheFormula` pins them so they cannot drift
  again.
- **N4 / improvement 2** — `GardenMapExporter` (the only zero-test service) and
  `ScanGeometryPreview.elevationImage` (whose own comment called it "pure and
  testable" while nothing tested it) now have
  `GardenMapExporterTests.swift`: format extensions, temp-file uniqueness and
  location, non-empty render smoke, **PDF/PNG signature checks** (so a swapped
  format can't pass a non-empty check), and elevation-image nil-cases plus
  ramp direction.
- **N5** — `PlantDatabaseService.version` vs `plants.json` `version` is now
  guarded by a test.

### Stale TODO items — verified already done, now struck

Three of the five "open" engineering tasks below were **already complete**; the
TODO had been wrong about them for two sessions. Verified by reading the code:

- ~~§8.3 accessibility~~ — `DrawingCanvas` and the AR preview both already have
  `.accessibilityElement(children: .ignore)` + label + value + hint.
- ~~§3.2 LiDAR serial collector~~ — `PointCloudCollector` exists and is wired
  into `LiDARScanner` (`collector`, `captureGate`).
- ~~§4.2/§8.1 `@Observable`~~ — all four classes are `@Observable`:
  `LiDARScanner`, `ForecastStore`, `ReminderStatus` (in `ReminderScheduler.swift`),
  `BarcodeScannerService`.

## 4. ⚠️ Uncommitted work — 13 untracked files

None of this is in git. Two full features and three test files exist only on
disk:

**Preservation** — `PreservationMethod.swift`, `PreservationGardenData.swift`,
`PreservationLibrary.swift`, `PreservationLibraryData.swift`,
`PreservationRecipe.swift`, `PreservationMethodListView.swift`

**Task library** — `TaskLibrary.swift`, `TaskLibrarySheet.swift`,
`TaskLibraryTests.swift`

**Scan mesh** — `ScanMesh.swift`, `ScanMeshPreview.swift`

**New tests** — `GardenMapExporterTests.swift`, `PreservationLibraryTests.swift`

Also modified but uncommitted: `plants.json` (the repair above),
`PlantDatabaseService.swift`, `PlantInstanceModel.swift`, `FrostDateService.swift`,
`SettingsView.swift`, and 4 test files. Version is **2.4.0 / build 12**;
README still claims 2.3.0 / build 10 / 153 tests (improvement 4).

> Commit once §1 is green. The preservation/task-library views were unreachable
> from any view when first checked — confirm they're wired before committing.

## 5. 🔧 Open engineering tasks

1. **Commit the uncommitted work** (§4) — 13 untracked files, two whole features,
   plus the `plants.json` repair. Resolve the `PreservationRecipe` question first.
2. **§9.4 + G-14 file splits** — `GardenPlanner.swift` (**827**) → extract
   `ContainerSetup` (4-tier fallback) and `DeviceDiagnostics` to
   `Utilities/`; `ReminderEngine.swift` (**788**) → extract ENSO/`ClimatePhase`
   + frost-date math; `VarietyModel.swift` (**743**). Borderline:
   `SettingsView` (503), `RemindersView` (474), `WeatherService` (427).
   The `LiDARScanner` split (564 → 462 + `GardenMapMath` + `PointCloudCollector`)
   is the template. Mechanical; the 259-test suite is the guard rail.
3. **Improvement 3 — CI hardening** — pin the Xcode version; add the
   defined-vs-executed(+skipped) guard (a crashing suite was once summarised
   green — that failure mode must stay impossible); `ensure_git_status_clean`;
   a format/lint step. 10+ commits have never been seen by CI.
4. **Improvement 4 — README/TODO drift** — README claims 2.3.0/build 10/153
   tests; reality is 2.4.0/build 12 and 259. This is the *third* consecutive
   audit with the same drift. Add a CI check that the README test count equals
   `grep -c 'func test'`.
5. **Improvement 8 — let saved scans be re-viewed** — `ScanGeometryPreview`
   renders once in the capture flow, then each scan's ~16 KB heightmap + hull is
   persisted and CloudKit-synced with no view ever reading it again. Surface it
   in a detail/history surface or as a map-editor overlay.
6. **G-10 localization** — no `Localizable.xcstrings` exists yet; ~600
   user-facing strings across 35 views. A dedicated pass once copy is frozen.

## Closed in sessions 1–4 (pointers)

Repo cleanup, spike-project removal, doc archiving, README rewrite (session 4);
the reminders feature, all §2–§8 audit fixes, key relocation to
`~/.private/keys/`, `ITSAppUsesNonExemptEncryption`, and the session-3 GUI batch
(session 1–3). Per-item evidence: `git show cf62a86:TODO.md`, the TODO as it
stood before this rewrite, and the commit messages leading to it.
