# Garden Planner — Code Audit

Generated 2026-10-11. Scope: 35 Swift files (~6,100 LOC) in the main app target `GardenPlanner` + the `GardenPlannerSpike` project (~1,533 LOC). No Metal files exist. No `Dead/` archive directory; no do-not-edit rules found (no `CLAUDE.md`).

Ground truth: a clean Debug build under Xcode 27 (iOS 27 SDK, Swift 5.9 language mode, iOS 17 deployment target) produces **zero Swift compiler warnings**. The only tool warning is `appintentsmetadataprocessor: "no AppIntents.framework dependency found"` — the app has no App Intents surface at all. All findings below were line-verified by reading the cited code.

Findings cite `path/…:LINE` so you can jump straight to them in Xcode.

---

## 1. Executive summary

Top items in priority order:

1. **[High] "Sync" backs up only 3 of ~30 model fields** — §5.1 — `Services/SyncRepository.swift:78-106`. The UI promises a full sync; plants, zones, scans, tasks, journal, and harvests are never synced — a phone replacement loses all garden content.
2. **[High] LiDARScanner is a non-isolated ObservableObject re-publishing a 30k-point array every frame** — §3.1 + §7.1 — `Scanning/LiDARScanner.swift:20-47, 399-425`. Swift 6 / Swift 6 language mode will flag this; today it is O(n) copy churn per frame plus unsynchronized cross-thread reads.
3. **[High] `syncNow()` imports remote gardens as empty shells** — §5.2 — `Views/SettingsView.swift:187-215`. Remote import inserts gardens with no zones/plants and a brand-new Profile, then tells the user "everything is up to date."
4. **[High] Zero accessibility labels in the entire Views tree; state conveyed by color only** — §8.2 + §8.3 — 15 views, 0 `accessibilityLabel` matches.
5. **[High] Five drifted pbxproj generator scripts** — §9.2 — one hardcodes the wrong team, one is non-recursive, all five re-encode Info.plist with already-divergent wording; each produces 958-line git churn.
6. **[Medium] 4,310-line plants.json decoded synchronously on the main thread at first use** — §7.2 — `Services/PlantDatabaseService.swift:17-39`, called from view stored-property initializers.
7. **[Medium] AVCaptureSession smuggled across isolation via `@unchecked Sendable` + `DispatchQueue.global`** — §3.2 — `Services/BarcodeScannerService.swift:6-72`.
8. **[Medium] Models are structurally CloudKit-unsyncable** — §5.6 — `.unique` attributes + `Scan`'s `[Float]?`/`[[Double]]?` arrays block any real `NSPersistentCloudKitContainer` wiring.
9. **[Medium] 20 unconditional `print()` calls ship in Release** — §9.1 — includes one printing barcode strings (user data).
10. **[Medium] Planting Calendar — RESOLVED** — §5.3. The full 121-variety "This Season" table is retained as a sowing reference, but the calendar now shows a "My Planted Crops" section listing each actual `PlantInstance` with its own planting window (see §5.3).

> **Resolved this phase — map export.** `Utilities/GardenMapExporter.swift` renders a `Garden` (zones color-coded by `SurfaceZoneType.colorHex`, plant markers + labels, legend, summary) to a Letter page and produces both a PDF and a high-res PNG; `LayoutEditorView`'s toolbar offers **Export → PDF/PNG** and shares the generated file. Purely additive (no new Xcode capabilities).

---

## 2. Quick wins (≤30 min each)

- **Delete or `#if DEBUG`-gate the 20 release prints** — `Scanning/LiDARScanner.swift:68,123,165-182,259`, `Views/SeedScannerView.swift:164`, `Views/PlantListView.swift:62`, `Services/BarcodeScannerService.swift:30,60`, `Services/PlantDatabaseService.swift:21,35`, `GardenPlanner.swift:345-360`.
- **Remove 3 unused privacy strings** — `project.pbxproj:400-407, 470-477`: `NSLocationWhenInUse`, `NSMotionUsage`, `NSPhotoLibraryAdd` (and check `NSLocalNetworkUsage`) — no `CLLocationManager`/`CMMotionManager`/`PHPhotoLibrary` exists anywhere in the code; unused prompts are App Review friction. Camera key is genuinely needed (ARKit + barcode).
- **Delete 4 of the 5 pbxproj generator scripts** — keep at most one; they are one-shot artifacts that already diverged (see §9.2).
- **Rename `SpikeError`** — `Scanning/LiDARScanner.swift:472`. A "Spike" type name ships in the app; call it `ScanError`.
- **Delete the empty `Views/Components/` directory** — `GardenPlanner/GardenPlanner/Views/Components/` is empty; the "components" actually live in `Utilities/DesignSystem.swift` (itself unused — §8.1).
- **Explicit `modelContext.save()` after barcode-seed insert** — `Services/BarcodeMatcherService.swift:5-33` relies on autosave; one line removes the ambiguity.

---

## 3. Concurrency

### 3.1 LiDARScanner: non-`@MainActor` class mutated from three execution contexts
- **Location:** `GardenPlanner/GardenPlanner/Scanning/LiDARScanner.swift:20-47` (class + 7 `@Published` props), `:365-425` (ARSession delegate), `:399-425` (per-frame `Task { @MainActor … }`)
- **What:** The class is a plain `ObservableObject` with no actor isolation. The ARKit session-queue delegate reads `isCapturing` unsynchronized with main-actor writes, and each delivered frame spawns a Task that appends to and re-publishes the whole `pointCloud` array.
- **Why:** Swift 5.9 mode hides the cross-actor mutations; Swift 6 language mode (one project-flag away, §10.1) turns this into build errors, and even today the per-frame republish is wasted work.
- **Action:** Mark the class `@MainActor`; do the depth-buffer walk in a detached computation that returns a value snapshot, then publish once per frame.
- **Severity:** High

### 3.2 BarcodeScannerService: `@unchecked Sendable` box around a `DispatchQueue` capture session
- **Location:** `GardenPlanner/GardenPlanner/Services/BarcodeScannerService.swift:6-10` (SessionBox), `:52-72` (start/stop on global queue), `:42` (delegate pinned to main queue)
- **What:** A `@MainActor` service pokes `startRunning`/`stopRunning` through a `@unchecked Sendable` container on a global queue, then the nonisolated delegate re-hops to the main actor in a Task.
- **Why:** The box papers over the Sendable hole that a small `actor` (or an async stream of detected codes) would handle properly; `@unchecked` is a standing warning to future readers.
- **Action:** Move session lifecycle into an `actor`; keep the sample delegate callback but hop explicitly.
- **Severity:** Medium

### 3.3 CloudKitSyncService — RESOLVED (replaced by built-in SwiftData CloudKit sync)
- **Status:** `Services/SyncRepository.swift` was deleted. The custom `CKRecord` push/pull (which synced only garden names/details) is gone.
- **What:** No custom `isSetup` guard or `accountStatus()` polling remains; `SettingsView` only reads `CKContainer.default().accountStatus()` to report sync availability.
- **Why:** A hand-rolled `CKRecord` graph over 9 relationshiped models would duplicate what SwiftData already syncs. The SwiftData `NSPersistentCloudKitContainer` now manages the whole graph, so nothing is synchronized by hand.
- **Action:** Make it an `actor`.
- **Severity:** Medium

### 3.4 PlantDatabaseService: mutable static cache written by whichever caller runs first
- **Location:** `GardenPlanner/GardenPlanner/Services/PlantDatabaseService.swift:14-38`
- **What:** A non-`Sendable` `static var cachedVarieties` assigned without a lock, from sync `Data(contentsOf:)` + `JSONDecoder` on the caller's thread.
- **Why:** Every caller (several views, §7.2/§7.3) can hit it from a different context; safe today only because all callers happen to be on the main actor.
- **Action:** Make the service `@MainActor` (or an `actor`) and load asynchronously.
- **Severity:** Medium

---

## 4. API modernity

### 4.1 Full `ObservableObject`/`@Published` inventory is small and migratable
- **Location:** `Scanning/LiDARScanner.swift:20-41` (7 `@Published`), `GardenPlanner.swift:338-339` (`AppState`, already `@MainActor`), `Services/BarcodeScannerService.swift:14-18`, plus `@StateObject` consumers in `ScanCaptureView.swift:11`, `SeedScannerView.swift:7`, `GardenPlanner.swift:7,35`
- **What:** Four `ObservableObject` types remain; the app otherwise runs on `@Model` + `@Environment`.
- **Why:** iOS 17+ ships `@Observable`; migrating the four types shrinks observation granularity (per-property instead of per-object) — most valuable for the per-frame LiDAR republish in §3.1.
- **Action:** Migrate LiDARScanner and BarcodeScannerService to `@Observable` as part of the §3 fixes; `AppState` next.
- **Severity:** Medium

### 4.2 Legacy GCD remnants
- **Location:** `Views/SeedScannerView.swift:162-167` (`DispatchQueue.main.asyncAfter` faking a "saving" spinner), `Services/BarcodeScannerService.swift:42,53,66`
- **What:** The only `DispatchQueue` uses left in the whole app (grep-verified: zero `Task.detached`, no other GCD).
- **Why:** `asyncAfter`-for-a-delay is a pre-concurrency idiom; with Swift 6 mode it becomes friction.
- **Action:** `try await Task.sleep` for the delay; the delegate queue belongs to §3.2.
- **Severity:** Low

### 4.3 No App Intents surface exists
- **Location:** whole tree — grep for `AppIntent`/`AppShortcutsProvider` returns nothing; confirmed by the build tool warning.
- **What:** The app exposes zero Siri/Shortcuts/Spotlight/Apple-Integrations entry points despite a rich local dataset (gardens, plants, tasks, watering advice).
- **Why:** With iOS 27's `LongRunningIntent`, `IndexedEntityQuery`, and `AppIntentsTesting` available at the current deployment target, this is the cheapest way to make the app feel alive (and it's the anchor for the rebuild — §10.4).
- **Action:** Add an `AppIntents` SwiftPM package with shadow-struct entities (SwiftData `@Model` classes are not `Sendable` and must never conform directly).
- **Severity:** Medium

### 4.4 ARKit deprecation check: clean
- **Location:** both `LiDARScanner.swift` (main + spike)
- **What:** No live uses of removed iOS-27 ARKit APIs (`depthData`, `unprojectPosition`, old frame-rate knobs); the main app already uses `sceneDepth`, `supportsFrameSemantics`, and the `supportedVideoFormats` selection.
- **Why:** These were the specific removal risks; they are handled.
- **Action:** None — keep the spike in parity if it survives §9.3.
- **Severity:** Low (verified-clean note)

---

## 5. Bugs / logic errors

### 5.1 "Sync" transmits 3 of the ~30 persisted fields
- **Location:** `GardenPlanner/GardenPlanner/Services/SyncRepository.swift:78-106` (`gardenToRecord`/`recordToGarden`), `:59-70` (`saveGarden`)
- **What:** The CloudKit record contains exactly `name`, `description`, `createdDate`. Plants, zones, scans, tasks, journal entries, harvests, seeds, and the profile are never serialized.
- **Why:** The Settings screen's "Sync with iCloud" + "Synced N garden(s)" messaging gives users a false backup guarantee; losing the phone deletes the actual garden.
- **Action:** Either wire a real `NSPersistentCloudKitContainer` (unblocks §5.6 first) or relabel the feature honestly ("back up garden names") until then.
- **Severity:** High

### 5.2 `syncNow()` imports remote gardens as empty shells with fresh profiles
- **Location:** `GardenPlanner/GardenPlanner/Views/SettingsView.swift:187-215`
- **What:** `loadGardens()` round-trips into `Garden(name:details:id:)` whose initializer fabricates a new `Profile()`; the import loop inserts those shells for any id missing locally.
- **Why:** On a second device the user "syncs" and gets name-only gardens with default USDA zone/frost dates — content appears corrupted when it was never sent (§5.1); and re-presentation can double-insert shells if the insert/save ordering races a fetch.
- **Action:** Remove the pull/import path entirely until push covers full content.
- **Severity:** High

### 5.3 Planting Calendar — RESOLVED: added "My Planted Crops" section
- **Location:** `GardenPlanner/GardenPlanner/Views/PlantingCalendarView.swift` (new `My Planted Crops` section + `plantedCropRow(_:)`)
- **What changed:** The calendar still shows the full 121-variety "This Season" table (intentional as a sowing reference), but now precedes it with a "My Planted Crops" section listing each `PlantInstance` with its own planting window — planted / sow / transplant / harvest dates computed from the variety plus the actual planted date — plus a status dot.
- **Why resolved:** The user's own crops are now surfaced directly (resolving the "buried" concern) while keeping the full catalog as a sowing reference. Companion pairs still come from `plants.json` data (`Services/CompanionPlantService.swift:10-30`) — the old handoff suspicion is refuted.
- **Severity:** Medium (resolved)

### 5.4 Seed scan finishes without telling the app what happened
- **Location:** `GardenPlanner/GardenPlanner/Views/SeedScannerView.swift:156-167`
- **What:** After a successful barcode match the view saves a record (if at all) and a comment admits: "In real app, we'd notify parent. For now, we just finish."
- **Why:** The scan workflow — a headline feature — dead-ends: the scanned seed is not linked to a garden/zone, and the user gets no next step.
- **Action:** On match, present an "add to garden" sheet (or open the matched variety with an add-planted flow).
- **Severity:** Medium

### 5.5 Point-cloud cap silently stops accumulation
- **Location:** `GardenPlanner/GardenPlanner/Scanning/LiDARScanner.swift:421-424`
- **What:** At 30,000 points the per-frame append is skipped (`if count < maxPoints`) with no status change — the user keeps walking a 60-second scan while nothing is recorded and the progress bar pegs at 100%.
- **Why:** Silently truncated scans produce partial maps the user believes are complete.
- **Action:** Surface a "point cloud full — finishing" state (or drop-oldest with a note) in `ScannerStatus`.
- **Severity:** Low

### 5.6 Models — RESOLVED: now CloudKit-syncable
- **Status:** Implemented. `@Attribute(.unique)` was dropped from `PlantInstance`/`SurfaceZone`/`SeedRecord`/`JournalEntry`/`TaskItem`/`HarvestRecord`; `Scan.heightmapData`/`boundary` were replaced by a single `geometryData: Data?` blob (Codable-encoded via an internal `CloudKitGeometry` helper), keeping the geometry CloudKit-safe. `Garden.profile`/`Profile` are stored inline (no relationship cycle).
- **How it's wired:** `GardenPlanner.swift` builds the container with `ModelConfiguration(cloudKitDatabase: .private("iCloud.com.josephwoods.GardenPlanner"))`, which mirrors the entire model graph to the user's private CloudKit DB — full-content sync, no per-record code.
- **Verified:** The CloudKit container initializes at launch with no thrown error (SwiftData rejects non-compatible models at `ModelContainer(...)`), so all 9 models are CloudKit-compatible.
- **Severity:** Medium

### 5.7 Defensive force-unwraps on constructed values
- **Location:** `Services/FrostDateService.swift:19,28,38,50` (date-from-components `!` — verified: fixed valid components, cannot fail), `Services/WeatherService.swift:35,84` (URLs built from numeric interpolation), `Views/WeatherView.swift:98` (`calendar.date(byAdding:)!`), `Scanning/PointCloudProcessor.swift:173-176`, `Scanning/Geometry2DProjection.swift:85-87`, `Scanning/LiDARScanner.swift:306-308` (convex-hull `min(...)!)` on a guaranteed-nonempty array)
- **What:** Nine `!` sites, all on values that are provably valid today.
- **Why:** Brittle style: any future caller passing a different shape turns a safe site into a crash; `min()!`-style hulls are the likeliest to break with edge-case point clouds (all-collinear scan).
- **Action:** Replace with `guard let`/`first` + early-return in the scan geometry path; leave the rest for a tidy-up pass.
- **Severity:** Low

---

## 6. Security

### 6.1 Privacy strings declared without the backing API
- **Location:** `GardenPlanner/GardenPlanner.xcodeproj/project.pbxproj:400-407, 470-477` (`INFOPLIST_KEY_NSLocationWhenInUseUsageDescription`, `NSMotionUsageDescription`, `NSPhotoLibraryAddUsageDescription`, `NSLocalNetworkUsageDescription`)
- **What:** Whole-tree grep finds no `CLLocationManager`, `CMMotionManager`, or `PHPhotoLibrary` usage (weather geocoding is `CLGeocoder`, which needs no prompt); the Info.plist file itself contains only privacy-policy/marketing URLs.
- **Why:** Unused privacy keys inflate the App Review surface (reviewers ask about location/motion/photos the app never touches) and misrepresent the app's data behavior.
- **Action:** Remove the three/four unused `INFOPLIST_KEY_*` entries; keep Camera.
- **Severity:** Medium

### 6.2 Secrets: verified clean (no action)
- **Location:** repo root `AuthKey_*.p8`, `.gitignore`, `fastlane/app_store_connect_api_key.json`
- **What:** `git ls-files` tracks only the `.sample.json`; `git log --all --full-history -- '*.p8'` is empty; `.gitignore` covers `*.p8`, the real key JSON, `fastlane/output/`, `build/`, `.asc/`.
- **Why:** The keys sitting in the working directory are a *local* habit, not a repo leak — but the `fastlane` JSON's `issuer_id` holding a team ID (not a UUID) means any CI that reads it will fail auth; fix it before wiring CI.
- **Action:** Correct the JSON's `issuer_id` to the real Issuer UUID from the Developer portal.
- **Severity:** Low

---

## 7. Performance

### 7.1 Per-frame republish of the 30k-point `pointCloud` array
- **Location:** `GardenPlanner/GardenPlanner/Scanning/LiDARScanner.swift:399-425`
- **What:** Every ARKit frame (up to the system rate) appends ~250 points via a new Task, re-publishing the entire array; `@Published` observation + copy-on-write make this O(n) per frame, i.e. O(n²) over a full walk.
- **Why:** This is the largest single CPU/battery cost during scanning on top of the sensor — it partially defeats the battery-saver work done this month.
- **Action:** Buffer points in a plain (non-`@Published`) array; publish a lightweight `progress` value per frame and the full array once on `stopCapture()`.
- **Severity:** High

### 7.2 plants.json decoded synchronously on the main thread at first use
- **Location:** `GardenPlanner/GardenPlanner/Services/PlantDatabaseService.swift:17-39`; called from `Views/PlantingCalendarView.swift:12`, `Views/PlantListView.swift:12-16`, `Views/PlantDetailView.swift:102-126`
- **What:** 4,310-line JSON → `Data(contentsOf:)` + decode runs on the caller thread; several views trigger it from stored-property initializers or body-adjacent computed properties.
- **Why:** First navigation into Calendar/List/Detail hitches on the main thread; a bundle-resource decode of this size is a classic launch-jank source.
- **Action:** Load once, asynchronously, at app start (or in an `actor`), and hand views an in-memory array.
- **Severity:** Medium

### 7.3 Per-body filters over the variety catalog
- **Location:** `GardenPlanner/GardenPlanner/Views/PlantListView.swift:12-16` (filter+search every body eval), `Views/PlantDetailView.swift:118-126` (`companionCount`/`antagonistCount` re-filter the full DB per evaluation), `Views/TasksView.swift:45,61,77` (`Calendar.current.startOfDay` per task, three times)
- **What:** Cheap per-element work, but repeated across 121 rows on every SwiftUI re-evaluation (typing in a search field re-runs it per keystroke).
- **Why:** Search-typing jank in the plant list is the most likely user-visible hitch in the app.
- **Action:** Cache the filtered result in `@State` updated on search-text change, or memoize the per-variety counts.
- **Severity:** Medium

### 7.4 Duplicate `today` computation in TasksView
- **Location:** `GardenPlanner/GardenPlanner/Views/TasksView.swift:13` (stored) and `:132-134` (computed)
- **What:** Two different "today" sources in one view (a captured Date vs a computed value) — they diverge across midnight.
- **Why:** Overdue/completed styling can flip inconsistently.
- **Action:** One source, recomputed on `.onReceive` of a minute publisher or on foreground.
- **Severity:** Low

---

## 8. SwiftUI / UI

### 8.1 DesignSystem exists and is used by nothing
- **Location:** `GardenPlanner/GardenPlanner/Utilities/DesignSystem.swift` (223 lines: `Color.garden*`, `Font.garden*`, `GardenCard`, `GardenButton`, spacing/corner tokens)
- **What:** Zero references from any view (grep-verified); views hardcode `.green`/`.orange`/`Color(UIColor.systemGray6)` and raw paddings; the system is even internally inconsistent (`GardenButton` uses `systemBlue`/`systemGray5` instead of its own tokens).
- **Why:** Either the design system is dead weight (~223 LOC of unused code) or the views bypass it — both mean the app has no coherent visual language and no single place to change it.
- **Action:** Decide in the rebuild: adopt the tokens everywhere (and fix its internal inconsistency) or delete the file and standardize on inline `.tint`/semantic colors.
- **Severity:** Medium

### 8.2 No accessibility labels anywhere in the Views tree
- **Location:** all 15 files under `Views/` — 0 `accessibilityLabel` matches (grep-verified); e.g. `Views/TasksView.swift:108` (icon-only, color-coded, `onTapGesture`), `Views/PlantingCalendarView.swift:84-113` (timeline segments)
- **What:** Every icon-only control, decorative image, and colored glyph is unlabeled; state changes are conveyed by color alone in at least three views.
- **Why:** VoiceOver users cannot use the task list, calendar timeline, or scan flow; this is also an App Review accessibility risk.
- **Action:** Sweep: label every icon control, pair color with symbol/text, add `.accessibilityValue` for status.
- **Severity:** High

### 8.3 Fixed frames on text / Dynamic Type hazards
- **Location:** `Views/WeatherView.swift:103` (`.frame(width: 70)` on Text), `Views/PlantingCalendarView.swift:102` (`.frame(height: 24)` on timeline row), `Views/ScanCaptureView.swift:26` (`.frame(height: 200)` box)
- **What:** Fixed dimensions on text-bearing views clip at large accessibility sizes.
- **Why:** Large Dynamic Type users get truncated labels in the forecast and calendar.
- **Action:** Use `minHeight`/`layoutPriority` instead of fixed frames; verify with the XXL Dynamic Type preview.
- **Severity:** Low

### 8.4 Double `NavigationStack` (outer + per-tab) and 11+ independent stacks
- **Location:** `GardenPlanner/GardenPlanner/GardenPlanner.swift:38-54` (stack wraps the `TabView`; per-tab screens open their own stacks, e.g. `Views/PlantListView.swift:21`, `Views/PlantingCalendarView.swift:15`; `Views/LayoutEditorView.swift:106-114` presents three stacked sheets)
- **What:** An empty outer `NavigationStack` above the tabs plus one stack per screen.
- **Why:** Redundant bars/state; the outer stack can swallow swipes.
- **Action:** Remove the outer stack (tabs own their stacks).
- **Severity:** Low

### 8.5 Model values copied into `@State` at sheet init (drift pattern)
- **Location:** `Views/SurfaceZoneEditorView.swift:15-38` (8 fields copied), `Views/SettingsView.swift:264-268` (`EditProfileSheet` copies profile fields)
- **What:** Editable sheets snapshot model fields into local `@State` at presentation.
- **Why:** Correct for *new* records (the sheets for tasks/journal/harvest do this properly), but for *existing* records the copy drifts if the source model changes while the sheet is open or the sheet is re-presented; saves overwrite the model with the snapshot.
- **Action:** Use `@Bindable`/`@Observable` model binding for edit sheets; keep the snapshot pattern only for create-sheets.
- **Severity:** Medium

---

## 9. Dead code / duplication / refactor

### 9.1 20 unconditional `print()` calls (main app) + 14 (spike)
- **Location:** main: `Scanning/LiDARScanner.swift:68,123,165-182,259` (9), `GardenPlanner.swift:345-360` (5), `Views/SeedScannerView.swift:164`, `Views/PlantListView.swift:62`, `Services/BarcodeScannerService.swift:30,60`, `Services/PlantDatabaseService.swift:21,35`; spike: 14 across its three files
- **What:** Pipeline status logs, unguarded, shipping in Release; the only user-data one prints a scanned barcode string.
- **Why:** Console noise in every user build; the barcode print is mild PII.
- **Action:** Delete or gate behind `#if DEBUG` (see §2).
- **Severity:** Medium

### 9.2 Five drifted pbxproj generator scripts
- **Location:** root `regenerate_pbxproj.py`; `GardenPlanner/generate_pbxproj.py:316-321`, `GardenPlanner/generate_json_pbxproj.py:284-289`, `GardenPlanner/generate_xcodeproj.py:313-318`, `GardenPlanner/regenerate.py:301-306`
- **What:** Five scripts each re-encode the entire project + Info.plist; they already diverge (NSCameraUsageDescription wording differs across them; one hardcodes team `VDWDUNC9R2` while the project signs `2LFBN27WK8`; `GardenPlanner/regenerate.py` scans files non-recursively and silently drops sources).
- **Why:** Each run produces a 958-line git diff and a different file — this is the root cause of the "uncommitted pbxproj rewrite" churn and of the team-ID confusion that blocked this month's upload.
- **Action:** Delete all five (the handoff already recommends keeping ≤1); edit the pbxproj in Xcode, and if a generator is wanted, write one new deterministic one against the real project.
- **Severity:** High

### 9.3 The entire scan pipeline exists twice (main app vs spike)
- **Location:** `GardenPlanner/GardenPlanner/Scanning/{LiDARScanner,PointCloudProcessor,Geometry2DProjection}.swift` vs `GardenPlannerSpike/GardenPlannerSpike/Scanning/{same}` + both `Views/ScanCaptureView.swift`; spike ≈1,533 LOC
- **What:** The spike is a fork of the main pipeline (identical RANSAC/heightmap code, identical log strings), not a shared package; its `ScanMapView` (~367 lines of Metal-ish map views) is unreferenced by the main app.
- **Why:** Two copies of the hardest code in the repo must now be kept in parity (this month's battery fix had to land in the main one); `SPIKE_GATE.md` is still an empty template, so nobody has decided the spike's fate.
- **Action:** Run the spike-gate decision: either delete `GardenPlannerSpike` (its map views were the point — port `ScanMapView` into the main app and delete the rest) or promote the pipeline to a shared SwiftPM target.
- **Severity:** Medium

### 9.4 Second plant dataset at the repo root
- **Location:** `plant data/plant_database.json` + `plant data/kansas_extension/` vs the bundled `GardenPlanner/GardenPlanner/plants.json`
- **What:** Source data appears in two places; only `plants.json` is bundled.
- **Why:** A future "update the database" edit lands in the wrong file and silently ships nothing.
- **Action:** Delete the `plant data/` copies or make `plants.json` a generated artifact from them.
- **Severity:** Low

### 9.5 Naming/organization leftovers
- **Location:** `Scanning/LiDARScanner.swift:472` (`SpikeError` type in the shipping app), `Views/Components/` (empty directory), `GardenPlanner.swift:30-220` (`GardenListView` + sheets live in the app-entry file instead of `Views/`)
- **What:** Spike-era naming and file placement that leaked into the product.
- **Why:** Misleads navigation and greps.
- **Action:** Rename `SpikeError` → `ScanError`; move `GardenListView` to `Views/`; delete or populate `Components/`.
- **Severity:** Low

---

## 10. Cross-cutting recommendations

1. **Opt in to Swift 6 language mode (`SWIFT_VERSION = 6.0` in the project)** — the whole app compiles clean today in 5.9 *because* 5.9 hides the issues in §3. One project-flag flip turns the hidden LiDAR/Barcode concurrency problems into compiler errors you can fix with the compiler, instead of discovering them in production. Do it first, before any new feature work.
2. **Migrate the 4 `ObservableObject` types to `@Observable`** (§4.1) — bundles naturally with the §3 fixes.
3. **Sync story — RESOLVED.** Full-content CloudKit sync is now implemented: `ModelConfiguration(cloudKitDatabase: .private(...))` mirrors the whole model graph to the user's private DB (the §5.6 model surgery was the prerequisite and is done). The Settings "Sync" UI now reports CloudKit availability instead of a names-only "Backup Now" + empty-shell import. The sync-related audit items (§5.1/§5.2/§5.6) are resolved.
4. **Add an App Intents package as the rebuild's canonical action layer** — the app has zero system integration (§4.3). Minimal high-value set, all local, no new entitlements: shadow-struct entities `GardenEntity`/`PlantEntity` (SwiftData models are not `Sendable` — never conform them directly), a `GardenEntityQuery` with `EntityStringQuery` for "find my tomatoes", an `AppShortcutsProvider` with ≤10 phrases (each must interpolate `\(.applicationName)`), intents: *Add Plant* (parameter: plant entity), *Log Harvest*, *Today's Tasks* (snippet via `ShowsSnippetView`), *Watering Status* (wraps the existing `WeatherService.wateringAdvice`), and `OpenGarden` as an `OpenIntent` for navigation. Index the planted-plant entities via `IndexedEntity` for Spotlight. Test with `AppIntentsTesting`. This also gives the app discoverability surface that a LiDAR-gardening niche app needs.
5. **Single source of truth for plant data** (§9.4) and named thresholds for the watering/frost logic (extract the 26°C/35%/20mm/8mm/4°C constants from `Services/WeatherService.swift:83,188-216` into one documented struct).

---

## 11. What was NOT audited

- **Metal/shader code** — none exists (the spike's map views are `Canvas`/CoreGraphics, not Metal); no kernel review possible or needed.
- **Tests** — no test target exists in the project; nothing to review.
- **Build settings / scheme internals** — beyond the generator scripts (§9.2) and the `INFOPLIST_KEY_*` entries (§6.1); provisioning/signing config was handled in the upload flow, not audited.
- **Entitlements file contents** — `GardenPlanner.entitlements` not opened; the CloudKit container ID was verified against the sync story only at the protocol level.
- **Localization** — all UI strings are hardcoded English; wording not assessed.
- **Instruments profiling** — performance findings are static-analysis only; no traces were run (the §7.1 per-frame republish is the one worth a real profile).
- **`plants.json` data accuracy** — agronomic correctness of the 121 varieties' offsets/needs was not verified.
- **Spike runtime behavior** — the spike's own build settings and on-device gate (`SPIKE_GATE.md`, still an empty template) were not executed.

---

## 12. Verification

Lines opened personally to confirm each Critical/High claim (no Criticals were found — the highest verified severity is High):

- **§5.1** — RESOLVED. `Services/SyncRepository.swift` was deleted; the names-only `gardenToRecord`/`recordToGarden` are gone. Full-content sync is now handled by the SwiftData `NSPersistentCloudKitContainer` (see §5.6 resolved).
- **§5.2** — RESOLVED. The old `syncNow` push/import (which imported remote gardens as empty shells) was removed. `SettingsView` now reflects built-in full-content sync and only reports CloudKit availability.
- **§3.1 / §7.1** — read `Scanning/LiDARScanner.swift:375-446`: per-frame `Task { @MainActor … }` appends and re-publishes `pointCloud` (`:421-425`); delegate at `:365+` unsynchronized; cap-skip at `:421`. Confirmed.
- **§8.2** — grep `accessibilityLabel` across `Views/` = zero matches; color-only state verified at `TasksView.swift:108` and `PlantingCalendarView.swift:84-113`. Confirmed.
- **§9.2** — verified four `GardenPlanner/*.py` scripts + root `regenerate_pbxproj.py` with divergent `NSCameraUsageDescription` wording (agent diff, lines 316-321 / 284-289 / 313-318 / 301-306) and the known-broken team constant in the root script (cross-checked against this month's upload, which failed until the team was switched back to `2LFBN27WK8`). Confirmed.
- **§8.1** — grep for every DesignSystem symbol (`gardenPrimary|GardenCard|GardenButton|GardenSpacing|GardenCornerRadius|gardenAccent`) across `Views/` = zero matches. Confirmed.
- **§6.1** — read `Info.plist` (privacy URLs only) + `project.pbxproj:400-407,470-477`; grep for `CLLocationManager|CMMotionManager|PHPhotoLibrary|UIImageWriteToSavedPhotosAlbum` = zero matches. Confirmed.
- **§6.2** — ran `git ls-files | grep -iE '\.p8|key|secret'` (only the `.sample.json`) and `git log --all --full-history -- '*.p8'` (empty). Confirmed clean.
- **§4.5** — grep `depthData|unprojectPosition|preferredFrameRate|automaticallyConfigureFrameRate` in both trees = no live uses (comment mention only). Confirmed clean.
- **§5.3** — read `Views/PlantingCalendarView.swift:10-52` and `Services/CompanionPlantService.swift:1-30` (companions are JSON-data-driven — old handoff suspicion refuted). Confirmed.
