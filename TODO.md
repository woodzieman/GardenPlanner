# Garden Planner — TODO

> **Updated 2026-12-24.**
>
> **✅ Suite is green: 295 tests, 0 failures, `** TEST SUCCEEDED **`, exit 0**
> (iPhone 18 Pro simulator, Xcode 27.2; unsigned `CI_UNSIGNED` path and signed
> build both verified). 16 test files. Current release is **2.4.2 / build 16**
> (uploaded to App Store Connect/TestFlight on 2026-12-24; ASC state `VALID`).
> Build 16 includes the live capture preview/distance film and the prior
> scan-pipeline and release fixes. Physical LiDAR validation remains pending.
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

`Localizable.xcstrings` generated with 373 static UI strings, English
source; symbol generation disabled (punctuation-only key collisions).
**Remaining:** add non-English translations.

### Earlier closures (see git log)

Plant-database collapse (159 varieties, per-variety loader), N1–N5,
audit passes 2026-12-17 ×2 and 2026-12-18, builds 13–14 TestFlight,
reminders feature, accessibility / `@Observable` / collector migrations.

## 4. Open (not blocked)

1. **Broader SwiftFormat style normalization** (optional; CI now checks
   trailing whitespace with pinned SwiftFormat 0.58.7).
2. **Translations** for `Localizable.xcstrings` beyond English.
3. **GitHub push** remains separate from the App Store Connect upload; push the
   release commits if you want CI to see them.

## Closed in sessions 1–4 (pointers)

Repo cleanup, spike-project removal, doc archiving, README rewrite
(session 4); the reminders feature, all §2–§8 audit fixes, key relocation
to `~/.private/keys/`, `ITSAppUsesNonExemptEncryption`, and the session-3
GUI batch (sessions 1–3). Per-item evidence: `git log` and
`docs/archive/`.
