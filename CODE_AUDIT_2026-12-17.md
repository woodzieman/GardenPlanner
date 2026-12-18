# Kansas Garden Planner — Code Audit (clean pass)

**Date:** 2026-12-17 · **Supersedes:** `CODE_AUDIT.md` (2026-12-16) and its resolution appendix
**Scope:** 67 Swift files, ~16,120 LOC — app target 56 files / ~13,680 LOC, test target 11 files / ~2,440 LOC (**168 test methods** across 17 suites). No Metal kernels, no SPM packages, no server component.
**Toolchain:** Xcode 27.2 / iOS 27.2 SDK · deployment target iOS 17.0 · `SWIFT_VERSION = 5.9` (no strict-concurrency mode).

## Ground truth (verified by execution, not reading)

| Check | Command | Result |
|---|---|---|
| App target builds | `xcodebuild build -scheme GardenPlanner -destination 'platform=iOS Simulator,name=iPhone 17'` | **EXIT 0, zero warnings** |
| Test suite | `xcodebuild test … -destination 'platform=iOS Simulator,id=075DF42B-…'` | **EXIT 65** — 5 assertion failures, 4 test-host restarts |
| Tree state | `git status -sb` | `main` **ahead of `origin/main` by 6 commits**; 3 modified + 3 untracked files uncommitted |
| Secrets in history | scanned every commit **and** all 5 dangling commits for `*.p8` / `AuthKey*` / `*api_key.json` / `*.p12` / `*.mobileprovision` | **clean** — no key material in any local object |
| Secrets tracked | `git ls-files` | only `app_store_connect_api_key.sample.json` (template) and asset `Contents.json` files |

> **The test run is not a reliable pass/fail oracle right now.** 168 test methods are defined; the run reports `Executed 147 tests, with 1 failure`; the log records **5** assertion failures; and `DepthUnprojectionTests` is reported as **`passed`** despite 4 errors logged against it, alongside 4 × `Restarting after unexpected exit, crash, or test timeout`. A crashed suite can be summarised as green. Fix §B1 before trusting any "166/166 green" claim.

---

## 1. Executive summary

Ordered by severity. "Verified" = reproduced by running code or reading a specific line; "inferred" = derived from constants/structure and needs the device pass to confirm.

1. **[High] The 30,000-point cap is reached in under a second** — the scan feature cannot complete a garden walk. §A1
2. **[High] `computeHeightmap` buckets rows by elevation (`p.y`) instead of depth (`p.z`)** — confirmed by a failing test; the bug predates the refactor. §A2
3. **[High] The depth-unprojection tests crash the test host and are reported as passing** — 21 tests never execute. §B1
4. **[Medium-High] `startCapture(with: arView.session)` hijacks RealityKit's `ARView` session** — replaces its delegate and re-runs its configuration. §A3
5. **[Medium-High] ARKit session failures and camera-permission denial are silently swallowed** — no `didFailWithError`, no `requestAccess`. §A4
6. **[Medium] `processToMap` runs RANSAC and an `atan2`-comparator hull sort on the main actor** — the "Processing…" state will freeze the UI. §C1
7. **[Medium] Audit §3.2 is only half-fixed** — per-frame work left the main actor, but a `Task` is still allocated per frame with no backpressure. §C2
8. **[Medium] `scanner.progress` means two different things** — fill fraction during capture, `elapsed/60` after; the VoiceOver summary and progress bar become wrong. §A5
9. **[Medium] The heightmap and boundary are computed, persisted, and CloudKit-synced — then never rendered anywhere.** §A6
10. **[Medium] `CloudKitGeometry.encode` converts failures into empty `Data`** — the same silent-failure class as the garden/scan save bugs fixed on 2026-12-17. §A7
11. **[Medium] `GardenMapExporter` (307 LOC) has zero test coverage** — the only service with none. §B2
12. **[Medium] README and TODO are stale** — both claim 2.3.0 / build 10 / 153 tests; the tree is 2.4.0 / build 11 / 168 defined. §D1
13. **[Medium] CI goes red the moment these files are committed**, and `origin/main` is 6 commits behind. §D2

### Verified clean (no action)

- **No secret material anywhere in local git history**, including dangling objects. `fastlane/app_store_connect_api_key.json` is gitignored, mode `0600`, and untracked.
- **All 18 `print` calls are `#if DEBUG`-gated** (verified individually, including the four in `GardenPlanner.checkLiDARCapability`, which sit inside a wider `#if DEBUG` block).
- **Zero `try!` and zero `as!` in app code.** Exactly one force unwrap total (§E3).
- **App target compiles with zero warnings.**
- `NSCameraUsageDescription`, `NSLocationWhenInUseUsageDescription`, and `ITSAppUsesNonExemptEncryption = NO` are all present in both configurations.
- `ENABLE_USER_SCRIPT_SANDBOXING = YES`.
- Both persist paths (garden create, scan save) surface errors and roll back; `PlantDatabaseService` degradation is user-visible via `isDegraded`.
- All CloudKit to-many relationships are optional.
- 16 of 17 test suites pass.

---

## A. Correctness

### A1. [High] The point-cloud cap is hit in ~0.5–1 s, so a scan can never cover a garden
- **Location:** `Scanning/PointCloudCollector.swift:64` (`defaultMaxPoints = 30_000`), `Scanning/PointCloudCollector.swift:149` (`sampleStride = 32`), `Scanning/LiDARScanner.swift:101-104` (`.pointCloudFull` transition)
- **Verified:** inferred from constants + the stride loop at `PointCloudCollector.swift:172-176`.
- **What:** ARKit scene depth is typically 256×192. With `sampleStride = 32`: `strideX = 256/32 = 8`, `strideY = 192/32 = 6` → `32 × 32 = 1,024` samples per frame. At 30 fps that is ~30,700 points/second; at 60 fps, ~61,400. The 30,000 cap is therefore reached in **roughly 0.5–1.0 seconds of walking** — about 29 frames.
- **Why it matters:** the user taps Start, and within a second the status flips to `.pointCloudFull`, processing begins on a cloud that covers only the first surface the camera saw, and `progress` races to 100 % immediately. The feature is unusable for its stated purpose ("walk around the garden"). The cap also makes `batterySaver` pointless — a lower frame rate only delays the same cap by a fraction of a second.
- **Action:** raise `defaultMaxPoints` by ~10× (300 k ≈ 3.6 MB of `SIMD3<Float>`, acceptable), **and** decimate spatially rather than by frame count — a voxel/grid filter that keeps at most one point per ~5 cm cell would both bound memory and improve cloud quality. Confirm the real depth-buffer resolution during the device pass and re-derive the numbers.
- **Note:** `testStrideReducesSampleCount` (256×256 → 32×32) confirms the 1,024/frame arithmetic, so this is not a misreading of the stride code.

### A2. [High] `computeHeightmap` uses elevation for the row index
- **Location:** `Scanning/GardenMapMath.swift:203`
```swift
let gz = Int((Double(p.y) - minZ) / dz)   // p.y is elevation (y-up world); should be p.z
```
- **Verified:** reproduced — `GardenMapMathTests.testHeightmapBucketsMaxHeightAbovePlane` fails with `("0.0") is not equal to ("2.0")` at `ScanPipelineTests.swift:207`.
- **What:** `bounds` is the 2D hull in projected `(x, z)` space, and `gx` correctly uses `p.x`. The row index uses `p.y`, the *height above the ground*, so rows encode elevation and columns encode world-x. Every point lands in a cell derived from its own height — the grid is scrambled, not merely shifted.
- **Provenance:** `git show HEAD:…/LiDARScanner.swift` confirms the pre-refactor code had the identical bug. The §9.4 move was faithful; the new tests are what exposed it. **This is not a regression introduced by the refactor.**
- **Action:** change `p.y` → `p.z`. Then correct the test's own arithmetic: with `dx = 10/63 ≈ 0.1587`, the point `(1.2, 2.0, 1.1)` lands in column `Int(1.2/0.1587) = 7`, row `Int(1.1/0.1587) = 6` → cell `6*64+7`, while `(1, 0.5, 1)` lands in `6*64+6` with height 0.5. Assert `map[6*64+6] == 0.5` and `map[6*64+7] == 2.0` (or move the second point to x, z ≤ 1.1 so both share cell (6,6)). Do **not** relax the assertion to make it pass — the current expectation is wrong in a way that would hide the fix.

### A3. [Medium-High] Capture steals RealityKit's `ARView` session
- **Location:** `Views/ScanCaptureView.swift:34` (`@State private var arView = ARView(…)`), `:121` (`startCapture(with: arView.session)`), `Scanning/LiDARScanner.swift:111-115`, `:156-159`
- **Verified:** by reading; needs the device pass to characterise.
- **What:** `LiDARScanner` takes the `ARSession` owned by an `ARView` and (a) overwrites `session.delegate` with `LiDARSessionForwarder`, and (b) calls `session.run(config, options: [.resetTracking, .removeExistingAnchors])` with its own `ARWorldTrackingConfiguration`. `ARView` drives rendering and tracking through that same session; `setBatterySaver` then re-runs it *again* with `options: []`.
- **Why it matters:** the viewfinder can freeze or go black, tracking state can be reset mid-walk, and the two owners fight over configuration. Nothing restores the previous delegate or configuration on stop/cancel.
- **Action:** pick one owner. Either let `ARView` keep its session and observe frames through a separate mechanism, or hand the scanner a private `ARSession` and drive the preview from it — and restore the prior delegate/config in `cancelCapture`/`stopCapture`. Verify on device that the preview keeps rendering while `.capturing`.

### A4. [Medium-High] Session failures and camera denial are silent
- **Location:** `Scanning/PointCloudCollector.swift:217-228` (`LiDARSessionForwarder` implements only `session(_:didUpdate:)`)
- **Verified:** by reading — `ARSessionDelegate.session(_:didFailWithError:)` is not implemented anywhere in the codebase, and `AVCaptureDevice.requestAccess(for: .video)` is never called (grep returns no hits).
- **What:** if the camera is denied, tracking fails, or the session cannot start, ARKit reports it through `didFailWithError` — which nobody receives. `status` stays `.capturing` forever with zero points and no error.
- **Why it matters:** this is the exact failure mode the 2026-12-17 TestFlight report complained about ("a scan save that silently failed used to report success"), one layer earlier. A first-run user who taps "Don't Allow" on the camera prompt gets a dead scan with no explanation.
- **Action:** implement `session(_:didFailWithError:)` on the forwarder and route it to a `@MainActor` status update (`.error(message:)`); request camera access explicitly before `startCapture` and surface a denied-state recovery path (Settings deep link), mirroring the notifications handling in `ReminderScheduler`.

### A5. [Medium] `progress` has two incompatible meanings
- **Location:** `Scanning/LiDARScanner.swift:100` (fill fraction), `:204-206` (`elapsed / 60.0`), consumed at `Views/ScanCaptureView.swift:265` ("…percent of the point cloud captured") and `:329` (`ProgressView(value:)`)
- **What:** during capture `progress` is `points / maxPoints`; `stopCapture` overwrites it with `Date().timeIntervalSince(start) / 60`. With A1 in place a scan lasts ~1 s, so the bar jumps from 100 % to ~1.7 %, and the VoiceOver summary — which explicitly says "percent of the point cloud captured" — becomes false.
- **Action:** split into two properties (`captureProgress` and `elapsed`), or drop the time-based overwrite entirely. The `60.0` denominator is also an undocumented magic constant.

### A6. [Medium] Scan geometry is persisted and synced but never displayed
- **Location:** written at `Views/ScanCaptureView.swift:188-189`; `Models/VarietyModel.swift:365-372` (decoders); read at `Models/PlanBlockModel.swift:259`
- **Verified:** `grep` for `heightmap` / `.boundary` across `Views/` and `Utilities/` returns only the write site. `GardenMapExporter` contains no `Scan`, `boundary`, or `heightmap` references at all.
- **What:** a 64×64 float grid (16 KB) plus the hull polygon is encoded into a PropertyList blob, stored on `Scan`, and synced to CloudKit — and no view ever renders it. `PlanBlockModel` reads `garden.scans` for a date, not geometry.
- **Why it matters:** real battery, storage, sync, and privacy cost for output nobody can see; and it means the heightmap bug (A2) has been invisible in the field.
- **Action:** either render it (the map editor or `GardenMapExporter` is the natural home) or stop persisting it until the renderer exists. If it stays, add a round-trip test for `CloudKitGeometry`.

### A7. [Medium] Geometry encoding swallows failures into empty data
- **Location:** `Models/VarietyModel.swift:388-391`
```swift
return (try? PropertyListEncoder().encode(payload)) ?? Data()
```
- **What:** an encode failure stores a non-nil but empty `Data`. `Scan.processed` is still `true`, the save still succeeds, and `heightmap`/`boundary` decode to `nil` later — indistinguishable from "this scan had no geometry".
- **Why it matters:** same silent-degradation class as the garden-save and scan-save bugs fixed on 2026-12-17, which were only caught because a TestFlight tester reported them.
- **Action:** make `encode` throwing (or return `nil`) and let `Scan.init`/`saveScan` surface the failure, consistent with the `saveMessageIsError` pattern already in `ScanCaptureView`.

---

## B. Testing

### B1. [High] Depth tests crash the host; the suite reports green anyway
- **Location:** `GardenPlannerTests/ScanPipelineTests.swift:99-119`
- **Verified:** `CVPixelBufferCreate` with `kCVPixelFormatType_DepthFloat32` **plus** `kCVPixelBufferIOSurfacePropertiesKey` returns **-6662** on the iOS 27.2 simulator. Per `CVReturn.h:67`, `-6662 = kCVReturnAllocationFailed` ("The allocation for a buffer or buffer pool failed"). Line 108 then force-unwraps `buffer!` → the test host dies → 4 × `Restarting after unexpected exit` → `DepthUnprojectionTests` is summarised as **`passed`** with `Executed 0 tests`.
- **What:** 4 of 4 `DepthUnprojectionTests` fail at buffer creation, the host crashes, and **21 of 168 defined tests never execute** (168 defined vs 147 reported). The aggregate says "1 failure" while the log holds 5 errors.
- **Action:** build the buffer simulator-friendly and never force-unwrap:
```swift
private func makeDepthBuffer(_ w: Int, _ h: Int,
                             fill: (UnsafeMutablePointer<Float>, Int) -> Void) -> CVPixelBuffer? {
    var buf: CVPixelBuffer?
    let st = CVPixelBufferCreate(kCFAllocatorDefault, w, h,
        kCVPixelFormatType_OneComponent32Float, nil, &buf)
    guard st == kCVReturnSuccess, let buffer = buf else {
        XCTFail("CVPixelBufferCreate failed: \(st)"); return nil
    }
    CVPixelBufferLockBaseAddress(buffer, [])
    if let base = CVPixelBufferGetBaseAddress(buffer) {
        fill(base.assumingMemoryBound(to: Float.self), CVPixelBufferGetBytesPerRow(buffer))
    }
    CVPixelBufferUnlockBaseAddress(buffer, [])
    return buffer
}
```
  `DepthUnprojection.worldPoints` only reads the base address and `bytesPerRow / 4`, so `OneComponent32Float` (4 bytes/pixel) keeps the stride math valid. Call sites become `guard let buffer = … else { return }`.
- **Also:** add a CI guard that fails when *defined* test methods exceed *executed* ones, so a crashing suite can never again be summarised as green.

### B2. [Medium] `GardenMapExporter` has no tests
- **Location:** `Utilities/GardenMapExporter.swift` (307 LOC) — `grep -rl GardenMapExporter GardenPlannerTests/` returns **0 files**; every other service is referenced by at least one.
- **What:** PDF/PNG rendering, page geometry, temp-file naming, and the `Format` extension mapping are untested. It is also the natural home for the missing scan-geometry renderer (A6).
- **Action:** add tests for `tempFileURL(format:)` uniqueness/extension, `Format.fileExtension`, and a smoke test that `data(for:format:)` returns non-empty bytes for a seeded garden (the `PreviewData` helpers in `DesignSystem.swift` already exist for this).

### B3. [Low] Coverage shape
- 168 methods across 17 suites is strong for services and pure math. Gaps: no UI/integration tests, no `CloudKitGeometry` round-trip, no `DesignSystem`/`GardenSelection`, and the entire ARKit integration is uncovered (acknowledged in `ScanPipelineTests.swift:8-10` as device-blocked — reasonable, but it is where A1/A3/A4 live, which is exactly why those survived to a clean audit).

---

## C. Concurrency & performance

### C1. [Medium] Heavy post-processing runs on the main actor
- **Location:** `Scanning/LiDARScanner.swift:224-278` (`processToMap`, reached from `stopCapture` at `:211`)
- **What:** `processToMap` is `@MainActor`-isolated and contains **no `await`**, so it runs synchronously on the main actor. Inside it: RANSAC with 60 iterations × up to 30,000 points (`GardenMapMath.swift:83-109`) ≈ 1.8 M distance computations; a convex-hull sort whose comparator calls `atan2` twice per comparison (`GardenMapMath.swift:161-165`) ≈ 900 k trig calls at 30 k points; plus `projectTo2D` allocating 30,000 separate `[[Double]]` arrays.
- **Why it matters:** the `.processing` state exists precisely to hide this work, but because it never suspends, the UI cannot redraw — "🔍 Processing…" appears frozen for as long the math takes. The §3.2 refactor moved the *per-frame* cost off the main actor and left the *one-shot* cost (the larger half) on it.
- **Action:** make the pure pipeline `nonisolated`/`Sendable` and run it in a `Task.detached` (or a dedicated serial queue), awaiting the result on the main actor. Replace `[[Double]]` with `[SIMD2<Double>]` throughout `GardenMapBuilder` — it removes 30 k heap allocations and makes the comparator a cheap cross-product instead of two `atan2` calls.

### C2. [Medium] §3.2 is half-fixed: a `Task` is still allocated per frame
- **Location:** `Scanning/LiDARScanner.swift:295` — `Task { await collector.add(points) }`
- **What:** the unprojection now correctly runs on the ARSession delegate queue (good — the non-Sendable `ARFrame` no longer crosses into a `@MainActor` closure), but the hand-off still spawns an unstructured `Task` per frame: ~60 allocations/second, no cancellation handle, no coalescing, and **no backpressure** — if the actor falls behind, tasks queue without bound.
- **Secondary race:** `stopCapture` closes the gate and calls `drain()`, but a `Task` already in flight can append *after* the drain. Those points are silently lost (the next `startCapture` resets, so no corruption — just missing data).
- **Action:** replace the per-frame `Task` with a bounded hand-off — either a dedicated serial `DispatchQueue` feeding the actor, or a coalescing slot where a new frame replaces the pending one (frames are interchangeable for a point cloud, so dropping the oldest is free). Check `captureGate.isOpen` *inside* the collector as well as before spawning.

### C3. [Low] Pixel-buffer access without locking
- **Location:** `Scanning/PointCloudCollector.swift:160-177`
- **What:** `CVPixelBufferGetBaseAddress` is called without `CVPixelBufferLockBaseAddress`, and the row stride is computed as `rowBytes / 4`, which silently assumes 4-byte pixels. ARKit scene depth is Float32 today, so both hold — but neither is asserted.
- **Action:** lock read-only around the read (ARKit's own samples do), and `guard CVPixelBufferGetPixelFormatType(depthMap) == kCVPixelFormatType_DepthFloat32` (or fall back to `GetBytesPerRow / MemoryLayout<Float>.size`) so a format change fails loudly instead of reading garbage.

### C4. [Low] Minor allocation and recompute churn
- `LiDARScanner.swift:322` constructs a fresh `CLLocationManager()` on every `processToMap` call — cache one instance.
- `GardenMapMath.swift:33-53` — `bounds` and `approximateArea` are computed properties that re-scan the hull on every access; `approximateArea` is called in the save path and in a UI string. Store them at construction.
- `GardenMapMath.swift:84-86` — RANSAC draws three points *with replacement*, so duplicates are possible; the `n > 0.001` guard handles it, but sampling without replacement would waste fewer iterations.

---

## D. Release engineering

### D1. [Medium] Documentation drift
- `README.md` and `TODO.md` both state **2.3.0 / build 10 / 153 tests**. The project file says `MARKETING_VERSION = 2.4.0`, `CURRENT_PROJECT_VERSION = 11`, and the test target defines **168** methods. `TODO.md` also still lists §8.3, §4.2/§8.1, and §3.2 as *open* engineering tasks although commits `c3e6e92` and `cce4a15` closed the first two and §3.2 is in the working tree.
- **Action:** update both files as part of the 2.4.0 commit so the release notes, the TODO, and the tree agree.

### D2. [Medium] CI is one commit away from red, and behind
- **Location:** `.github/workflows/ci.yml`
- **What:** CI runs `xcodebuild test` with `CODE_SIGNING_ALLOWED=NO` on `macos-latest`. It has not seen the scan-pipeline files (uncommitted), and `origin/main` is **6 commits behind** local. The moment the working tree is pushed, the 5 failures + host crash turn CI red — correctly, but only after the fact.
- **Gaps:** no lint/format step, no coverage, no `ensure_git_status_clean` (the fastlane lane has one; CI does not), no archive/upload job, and `macos-latest` is a moving target that has historically changed the available simulator list.
- **Action:** pin the Xcode version, add a SwiftLint/SwiftFormat step, and add the defined-vs-executed test-count guard from B1.

### D3. [Low] Build artifacts in the repo root
- `GardenPlanner.ipa` (2.3 MB) and `GardenPlanner.app.dSYM.zip` (3.2 MB) sit next to the source. Both are gitignored (`*.ipa`, `*.dSYM.zip`) so they will not be committed — but the dSYM contains unstripped symbols and the tree is actively zipped and shared (this is what forced the §6.1 key relocation on 2026-12-16). Delete them after each upload, or point `gym`'s `archive_path`/`dSYM_synth` at a directory outside the repo.

### D4. [Low] The TODO's key-history claim is not reproducible locally
- `TODO.md` §1 states two `.p8` keys "were once committed at the repo root" and "still exist in git history — revoke them." Scanning **every commit reachable from all refs plus all 5 dangling commits** finds no `.p8`, `AuthKey*`, `api_key.json`, `.p12`, or `.mobileprovision` object. Either they were never committed, or history was rewritten locally.
- **Action:** the local repo is clean, but `origin` is a real remote (`github.com/woodzieman/GardenPlanner`) whose history I cannot inspect from here. Check the GitHub-side history (or a secret-scanning alert) before concluding — and if those keys were ever pushed, revoke them regardless of what local history shows.

---

## E. Security, data, and API hygiene

### E1. [Clean] Secrets posture
No key material in the working tree's tracked files, in any commit, or in any dangling object. The API-key JSON is gitignored and `0600`. `ITSAppUsesNonExemptEncryption = NO` is set, matching the app's HTTPS-only posture. Privacy strings for camera and location are present and accurately describe usage.

### E2. [Low-Medium] `fatalError` on container failure is avoidable
- **Location:** `GardenPlanner.swift:68`
- **What:** the three-tier fallback (CloudKit → local → isolated `LocalFallback` store) ends in `fatalError`. The comment argues a genuinely unbuildable store is unrecoverable — but `ModelConfiguration(isStoredInMemoryOnly: true)` **always** succeeds, so a fourth tier exists.
- **Action:** degrade to an in-memory container, set a `storageDegraded` flag, and show a "your data can't be saved this session" banner instead of crash-looping at launch. A crash loop is a worse user outcome than a read-only session.

### E3. [Low] Remaining force unwrap and guarded unwraps
- `Services/WeatherService.swift:260` — `byVariety[name]!` inside `byVariety.keys.sorted().map { … }`. Safe by construction, but a `compactMap` over `byVariety` removes the unwrap entirely.
- `Scanning/GardenMapMath.swift:157-159` — `points2D.min { … }!`, guarded by the `count >= 3` check two lines above. Convert to `guard let` for consistency with the rest of the file.
- `GardenPlanner.swift:717` — `nonisolated(unsafe) static var cloudKitSyncDegraded` is still present; prior audit §3.3 recommended `@MainActor` isolation and it was not applied. All call sites are main-actor, so the annotation is unnecessary.

### E4. [Low] Dead field
- `Models/VarietyModel.swift:329` — `Scan.meshURL` is always written as `nil` (`ScanCaptureView.swift:187`) and never read. Either implement `.reality` export or remove the field before it accumulates CloudKit schema baggage.

### E5. [Low] Deprecated API
- `Views/ScanCaptureView.swift:368` — `UIScreen.main.bounds` in `ARViewRepresentable.makeUIView`. Prefer the view's own bounds or the active window scene; `UIScreen.main` is deprecated and returns the wrong rect in multi-scene/Stage Manager contexts.

---

## F. Architecture & maintainability

### F1. [Medium] Oversized files (prior audit §9.4, still open)
`GardenPlanner.swift` **769** (app entry + `RootView` + `AppState` + unit formatting + device diagnostics) and `Services/ReminderEngine.swift` **750** are the two worst. `RemindersView` (472), `SettingsView` (470), `WeatherService` (424), and `VarietyModel` (405) are borderline. The §9.4 split for `LiDARScanner` **was** done well (564 → 337 + `GardenMapMath` 211 + `PointCloudCollector` 228) and is the template to follow.

### F2. [Low] No localization infrastructure
`find` for `*.xcstrings` / `Localizable*` returns nothing. ~600 user-facing strings across 35 views are hardcoded (prior audit G-10, still open). Only `ScanCaptureView`'s scan-button title uses `String(localized:)`. Fine to defer until copy is frozen, but it is a larger job the later it starts.

### F3. [Low] Swift 5.9 without strict concurrency
`SWIFT_VERSION = 5.9` and no `SWIFT_STRICT_CONCURRENCY` setting means the `@unchecked Sendable` on `CaptureGate` and the `nonisolated(unsafe)` on `cloudKitSyncDegraded` are unenforced opt-outs. Both are currently correct, but nothing will catch the next one. Enabling `SWIFT_STRICT_CONCURRENCY = targeted` is a cheap regression guard.

### F4. [Low] No point deduplication
Walking back over already-scanned ground re-appends the same surfaces; there is no voxel filter or distance threshold. Compounding A1, this is why the cap fills so fast in practice.

---

## 2. Suggested order of work

1. **B1** — fix the depth-buffer test helper (30 min). Until this is done no test result is trustworthy, including the one gating the release.
2. **A2** — `p.y` → `p.z` plus the corrected assertions (15 min). Real bug, real test, cheap.
3. **A1 + F4** — raise the cap and add spatial decimation (1–2 h). Without this the scan feature does not work.
4. **A4 + A3** — `didFailWithError`, camera-permission request, and single-session ownership (2–3 h, device verification).
5. **C1 + C2** — move `processToMap` off the main actor, `SIMD2<Double>` through `GardenMapBuilder`, bounded frame hand-off (2–3 h).
6. **A7 + A6** — throwing geometry encode, then decide render-or-drop for the heightmap (1–2 h).
7. **D1 + D2** — refresh README/TODO, pin CI's Xcode, add the test-count guard (30 min).
8. Everything in E and F is genuinely low-risk and can ride along with the above.

Items 1–3 are prerequisites for the 2.4.0 TestFlight upload that is currently staged: shipping a scan feature that fills its point cap in one second, with a scrambled heightmap and a test suite that crashes its own host, is not a release worth an external tester's time.

---

## 3. What was NOT audited

- **Anything requiring a LiDAR device.** A1's exact fill rate, A3's preview behaviour, and A4's failure paths are all inferred from constants and code structure. The TODO's on-device pass remains the oracle.
- **CloudKit schema validation against the live private database.** `AppState.retryCloudKitSync()` exists but was not run; the container-fallback tiers were reviewed by reading only.
- **Real-device performance and battery** under a sustained scan.
- **`plants.json` data quality** (119 KB, 600+ varieties) — structure and decode path were checked, agronomic correctness was not.
- **The GitHub-side history** of `origin` (see D4).
- **App Store listing, privacy questionnaire, and `docs/privacy.html`** against the current data flows.

## 4. Verification

```bash
cd "/Users/josephwoods/Documents/Garden planner app"

# build (expect EXIT 0, zero warnings)
xcodebuild build -project GardenPlanner/GardenPlanner.xcodeproj \
  -scheme GardenPlanner -destination 'platform=iOS Simulator,name=iPhone 17' -quiet

# tests (expect EXIT 65 today: 5 failures + 4 host restarts)
xcodebuild test -project GardenPlanner/GardenPlanner.xcodeproj \
  -scheme GardenPlanner \
  -destination 'platform=iOS Simulator,id=075DF42B-300A-41FD-BEBB-FCC0017E18DE'

# secret scan across all objects, including dangling
for c in $(git log --all --pretty=format:%H) $(git fsck --lost-found 2>/dev/null | awk '/dangling commit/{print $3}'); do
  git ls-tree -r --name-only "$c" 2>/dev/null
done | sort -u | grep -iE 'p8$|AuthKey|api_key\.json|p12$|mobileprovision'

# test-count guard: 168 defined vs 147 executed
grep -rhc 'func test' GardenPlanner/GardenPlannerTests/*.swift | paste -sd+ - | bc
```

*No code was changed while producing this audit. Every line citation was verified by reading the file; every build/test claim was reproduced by running the command shown.*
