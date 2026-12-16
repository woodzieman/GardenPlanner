# Garden Planner — Test Target Implementation Plan

**Date:** 2026-12-16  
**Priority:** Medium (structural gap from audit §4.5)  
**Estimated effort:** 2-3 hours

## Objective

Create `GardenPlannerTests` target with ~15 test methods covering pure-logic code paths, then enable CI test execution.

## Scope

### Test files to create

1. **`GardenPlannerTests/FrostDateServiceTests.swift`** (~6 tests)
   - `parseFrostDate`: "Apr 15" → April 15 this year (or next if passed)
   - `parseFrostDate`: invalid input → nil
   - `lastSpringFrostDate`: zone 5 → Apr 15, zone 3 → May 15, zone 9 → Feb 15
   - `firstFallFrostDate`: zone 5 → Oct 15, zone 3 → Sep 15, zone 9 → Dec 15
   - `PlantingWindow.sowDate`: indoor-start → lastFrost - sowOffset
   - `PlantingWindow.harvestDate`: sowDate + daysToMaturity

2. **`GardenPlannerTests/WeatherServiceTests.swift`** (~4 tests)
   - `frostAlerts`: forecast with temp < 0°C → warning severity
   - `frostAlerts`: forecast with temp < 4°C → watch severity
   - `wateringAdvice`: rain3d > 12mm → skip
   - `wateringAdvice`: maxTemp > 30°C + low humidity → heat stress

3. **`GardenPlannerTests/GeometryTests.swift`** (~3 tests)
   - `Scan.boundaryArea`: shoelace formula on known polygon
   - `SurfaceZone.area`: polygon area calculation
   - `GardenMap.bounds`: min/max extraction from boundary points

4. **`GardenPlannerTests/PlanBlockTests.swift`** (~3 tests)
   - `PlanBlockCodec`: encode → decode round-trip preserves items
   - `PlanBlock.seedIfNeeded`: second call with same context → no duplicates
   - `PlanBlock.curatedLibrary`: stable UUIDs match expected values

5. **`GardenPlannerTests/GardenExportTests.swift`** (~2 tests)
   - `GardenExport` v2: zoneIndex preserved through encode/decode
   - `makeGarden`: legacy v1 export (no zoneIndex) → first plantable zone

### Xcode project changes

1. Create new target: `GardenPlannerTests` (Unit Testing Bundle)
2. Set `TEST_HOST` to `$(BUILT_PRODUCTS_DIR)/GardenPlanner.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/GardenPlanner`
3. Set `BUNDLE_LOADER` to `$(TEST_HOST)`
4. Add target dependency on `GardenPlanner` target
5. Add test files to target
6. Update scheme to include test action

### In-memory ModelContainer setup

Tests that need SwiftData will use:
```swift
let container = try ModelContainer(
    for: Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
    SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
    HarvestRecord.self, PlanBlock.self,
    configurations: ModelConfiguration(isStoredInMemoryOnly: true)
)
let context = container.mainContext
```

### CI integration

Uncomment test step in `.github/workflows/ci.yml`:
```yaml
- name: Run Tests
  run: |
    cd GardenPlanner
    xcodebuild -project GardenPlanner.xcodeproj \
      -scheme GardenPlanner \
      -destination 'platform=iOS Simulator,name=iPhone 15 Pro' \
      test \
      CODE_SIGNING_ALLOWED=NO
```

## Verification

1. `xcodebuild test` passes locally on iPhone 18 Pro simulator
2. GitHub Actions CI runs tests on push to main
3. All ~15 tests pass with zero failures

## Out of scope (future work)

- UI tests (XCUITest)
- CloudKit sync tests (require device + iCloud account)
- LiDAR scanner tests (require device + ARKit session)
- Snapshot/regression tests

## References

- Audit report: `CODE_AUDIT_2026-12-16_RERUN.md` §4.5
- Existing code: `GardenPlanner/Services/FrostDateService.swift`, `WeatherService.swift`, `Models/PlanBlockModel.swift`, `Services/GardenExportService.swift`
