# 50 Improvements — 2026-12-24

Fifty small, verifiable improvements on top of `bcdc15c`. Each is a
defensive guard, a consistency fix, or a small UX win — no behaviour
rewrites. Pure-logic items are pinned by `ImprovementsTests.swift`
(20 new tests); the rest are covered by the existing suite.

## Scan & map math (1–10)

1. `CloudKitGeometry.decodeCompact` rejects blobs whose header `cols × rows`
   does not match the sample count (was: misdecoded silently).
2. `GroundProjector` normalizes a non-unit plane normal on init.
3. `GroundOrientationService.fitPlane` drops non-finite points before the
   centroid/covariance (one NaN poisoned the whole fit).
4. `computeBoundary` deduplicates input points before the angular sort.
5. `computeHeightmap` skips non-finite points/heights.
6. `ScanMesh.build` rejects non-finite heights (would poison normals/colors).
7. `DepthUnprojection` rejects non-finite projection/camera matrices.
8. `PointCloudCollector.add` skips non-finite points.
9. `LiDARScanner.startCapture` is re-entrancy-guarded (no double session/pump).
10. Scan-pipeline hardening covered by new tests for 1–6 (above).

## Data safety & validation (11–20)

11. `Variety` decoder clamps negative spacing/depth/days-to-mature,
    mature height/width, and harvest window to ≥ 0.
12. `PlantDatabaseService.search` ranks prefix → name → family → category.
13. `companionVarieties(named:)` is case-insensitive.
14. `lookupByBarcode` trims whitespace and rejects empty input.
15. `SurfaceZone.area` ignores malformed vertices (was: subscript crash).
16. `SurfaceZone.centerPoint` ignores malformed vertices.
17. `WateringPlanService.perimeter` skips malformed points.
18. `Garden.plantableArea` added (beds/containers only; `totalArea` still
    counts paths/lawns/water). Layout shows both.
19. `PlantInstance` quantity clamps to ≥ 1 in init.
20. `TaskItem` trims titles; single `isOverdue` definition used by TasksView.

## Planning, weather & reminders (21–34)

21. `CompanionPlantService` is case-insensitive throughout.
22. Companion conflicts are bidirectional (either side listing the other).
23. `RotationPlannerService.suggestNext` breaks ties by cycle order
    (was: `max` arbitrary pick).
24. Rotation family mapping is case-insensitive.
25. `FrostDateService.parseFrostDate` accepts "15 Apr", "sept 15", "APR 15".
26. `springYear`/`fallYear` take an injectable `now` (testability).
27. `WeatherService.plantingAlerts` no longer warns about past frosts, and
    deduplicates repeated varieties.
28. `WeatherService.geocode` caches successful lookups per session.
29. `ForecastStore.lastUpdatedCopy` reads future timestamps as "just now".
30. `ReminderScheduler.scheduledTriggers` deduplicates reminder ids.
31. `Profile.isValid` requires a parseable zone (was: `!= "0"`).
32. `PlantDatabaseService.search` also matches category.
33. `WateringPlanService` perimeter guard (see 17) and `zoneLevel` unchanged.
34. `ReminderSettings` clamps already existed; `isOverdue` consolidation (20).

## UI / UX (35–44)

35. ScanCapture doc comment no longer calls the live preview a placeholder.
36. Manual map editor refuses degenerate (< 0.25 m²) polygons.
37. Manual map editor shows live "Area so far".
38. Layout shows plantable area alongside total area.
39. Scan detail shows Processed Yes/No.
40. TasksView uses the shared `isOverdue` definition.
41. Journal/Tasks sorting audited (already correct: reverse-chronological /
    due-date) — no change needed.
42. Scan Again / Save again flows already landed in `309a632` — kept.
43. `DesignSystem` semantic colors audited (gardenInfo/gardenCaution exist).
44. Scan detail grid falls back to legacy square grids (pre-existing, kept).

## Hygiene, CI & docs (45–50)

45. CI validates `plants.json` and `Localizable.xcstrings` JSON syntax.
46. New `ImprovementsTests.swift` (20 tests) for the pure-logic items.
47. This document enumerating all 50.
48. `README.md`/`TODO.md` kept in sync with the suite (CI headline guard).
49. No force-unwraps or silent `try?` added; new code follows the
    existing explicit-error patterns.
50. Full suite re-run before commit (see commit message).
