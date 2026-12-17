# Garden Planner — TODO

> **Updated 2026-12-17 (session 3):** GUI-audit remediation complete — every
> `GUI_AUDIT.md` item is closed except **G-10** (localization) and **G-14**
> (RemindersView split), both deferred on purpose with rationale recorded.
> Map editor gained pinch-zoom/pan (G-7), the plant list a Library/My-Plants
> scope + sort (G-8), export a preview-before-share (G-11), and all 35 views
> now carry seeded `#Preview`s (G-9). The §6 test gap is closed too: new
> `RemainingServicesTests` (35 tests). Build green · tests **153/153**
> (iPhone 17 simulator).
>
> *Session 2:* housekeeping/audit-fix pass. Reminders feature committed
> (`761c6c2` + follow-ups); release staged at **2.3.0 (build 10)**; duplicate
> root docs archived to `docs/archive/`.
> Source: `CODE_AUDIT.md` (2026-12-16, canonical) + `GUI_AUDIT.md`
> (2026-12-17) + this session's fixes.

## Status snapshot

| Area | State |
|---|---|
| Build & tests | ✅ Green — 153/153 across 10 test files |
| Garden Reminders feature | ✅ Committed (`761c6c2` + audit-fix follow-ups) |
| Release | 2.3.0 (build 10) staged in `project.pbxproj` |
| TestFlight upload | 🔴 Still blocked — every local `.p8` returns `401 NOT_AUTHORIZED`; keys moved to `~/.private/keys` but a **fresh key from the App Store Connect portal** is needed |

---

## 1. Ship the Reminders feature

- [x] **Commit + push** — feature committed (`761c6c2`), audit-fix follow-ups
      committed on top; pushed to `origin/main`.
- [x] **Bump to 2.3.0 (build 10)** — `MARKETING_VERSION` /
      `CURRENT_PROJECT_VERSION` updated in both build configurations.
- [ ] **Get a fresh App Store Connect API key** — *your action.* Both existing
      keys 401. They now live in `~/.private/keys/` (dir 700, files 600) and
      `fastlane/app_store_connect_api_key.json` points at the new absolute
      path; drop the new `.p8` there and update `key_id`/`path` if it differs.
      Rotate the old keys in the portal since the repo folder was zipped/shared.
- [x] **`ITSAppUsesNonExemptEncryption`** — added as
      `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO` (injected into the
      generated Info.plist), so the export-compliance prompt stops appearing.
- [x] **Background refresh — decided: deferred for 2.3.0.** True background
      polling needs Background Modes + `BGTaskSchedulerPermittedIdentifiers`;
      the app instead polls on launch/foreground and pre-schedules
      notifications `horizonDays` (10) ahead, so they arrive with the app
      closed. Rationale documented in the `ForecastStore` header. Revisit if
      users report stale frost alerts on long-open installations.
- [x] **Expose the hidden tuning knobs** — RemindersView gained a
      "Notification timing" section: steppers for `reminderHour` (6–21),
      `leadDays` (0–14), `horizonDays` (1–16), each persisted through
      `ReminderSettings` and triggering a resync/refresh on change.

## 2. Security & privacy

- [x] **Move the `AuthKey_*.p8` keys out of the repo** (audit §6.1) — both
      moved to `/Users/josephwoods/.private/keys/` (700/600), fastlane config
      updated to the absolute path, `.gitignore` extended. Repo root clean.
      *Still rotate via the App Store Connect portal if the folder was ever
      shared or zipped.*
- [x] **Forecast cache out of plaintext UserDefaults** (audit §6.3) —
      `ForecastStore` now uses `Caches/forecast.dailyCache.v1.json`; a
      one-shot migration reads the legacy prefs entry, deletes it, and rewrites
      to the file. Cache writes encode off the main actor (§7.3); the
      once-per-launch restore is documented as accepted (few KB).

## 3. Audit fixes — behavior & performance

- [x] **§5.4** — `ReminderScheduler.sync` now **adds the new set first**
      (same identifiers replace) and then prunes only the stale pending
      requests. A mid-resync kill can leave a stale notification, never wipe
      the set.
- [x] **§5.2** — `PlantDatabaseDegradedBanner` added to the Gardens tab,
      mirroring `CloudKitDegradedBanner` (not just the Settings row). Verified
      `SeedRecordSaveResult` errors **are** surfaced in `SeedScannerView`
      (`saveError` label + error haptic), not only logged.
- [x] **§3.1** — RemindersView's six fire-and-forget `Task { }` sites now go
      through cancellable `scheduleRefresh()` / `scheduleResync()` handles
      (new trigger cancels the pending one) with `.onDisappear` cancellation.
      The remaining `Task { }` sites (foreground poll, scanner start/stop,
      shade compute) are one-shot user-action tasks — left as-is deliberately.
- [ ] **§3.2** — *Deferred:* LiDAR accumulation should move to a serial
      background collector. Needs a LiDAR device to verify AR-pipeline changes;
      not safe to blind-refactor. Schedule with hardware in hand.
- [x] **§3.3** — Verified: `ForecastStore`, `ReminderStatus`,
      `PlantDatabaseService`, `BarcodeScannerService` (and `LiDARScanner`) are
      all `@MainActor`-isolated. Residual: `AppState.cloudKitSyncDegraded` is
      `nonisolated(unsafe)`, written once at container init before any UI read
      — accepted, revisit during any Swift 6 migration.
- [x] **§7.3** — Cache encode/write moved to a background task; the
      synchronous launch-time restore documented as accepted (payload ~few KB,
      runs once per process). See `ForecastStore` comments.
- [x] **§7.4** — Accepted with documented rationale at all three badge-count
      sites (`overdueTaskCount`, `dueTaskCount`, `readyHarvestCount`): they
      scan in-memory `@Query` arrays (dozens of rows) at render time only;
      pre-computing in a store adds staleness for no measurable gain.
- [ ] **§8.3** — *Partially verified:* swept all views for icon-only buttons —
      every `Button` label carries an `accessibilityLabel` (the
      `ManualMapEditorView` tool picker was a false positive; its label is
      applied outside the closure). Remaining: custom-drawn surfaces (map
      editor canvas, scan preview) need semantics + a VoiceOver pass at
      largest text sizes — needs interactive simulator/device testing.

## 4. Modernization & refactor

- [ ] **§4.2 / §8.1** — Migrate the four `ObservableObject` singletons to
      `@Observable` + `@Bindable`. Not started: large mechanical refactor
      across many call sites; give it its own session with a green-build
      checkpoint per class.
- [x] **§9.2** — Verified already done (this item was stale): `WeatherService`
      shares one `fetchOpenMeteo` pipeline + `OpenMeteoDay` parser;
      `forecast()` and `dailyForecast()` are thin mappers.
- [ ] **§9.4** — Split oversized files (>350 LOC). Not started; audit §9.4
      has per-file split proposals. Pairs naturally with the §4.2 session.
- [ ] **§9.3** — Delete `GardenPlannerSpike/` once the main scanner is
      confirmed stable on a LiDAR device — *your call, needs hardware.*
- [x] **§9.7** — No new magic constants introduced this session: the new code
      uses the existing named knobs (`maxCacheAge`, `maxScheduled`,
      `retention`, named cache keys); stepper ranges in RemindersView mirror
      the documented `ReminderSettings` clamps.

## 5. Housekeeping

- [x] **§9.6** — Deleted `scratch/`, `output/`, the Nov export tarball, root
      `.ipa`/`.dSYM.zip`, `sdprobe.swift`, `MyMultiLabelImageClassifier.mlproj`
      (all untracked and regenerable; `build_for_testflight.sh` creates
      `fastlane/output` itself). `.gitignore` gained explicit `output/` and
      `.private/` entries.
- [x] **Consolidate the duplicate docs** — decision made: archived
      `CODE_AUDIT_2026-12-16.md`, `..._RERUN.md`, `AUDIT_RERUN_COMPLETE.txt`,
      `HANDOFF_NEXT_SESSION.md`, `SESSION_COMPLETE_2026-12-16.md`,
      `TEST_TARGET_PLAN.md`, `GUI_IMPROVEMENTS_2026-12-16.md`,
      `IDEAS_2026-12-16.md`, `BETA_BUILD_STATUS.md` to `docs/archive/`
      (with a README). Root keeps the canonical `CODE_AUDIT.md`, this living
      `TODO.md`, `README.md`, `PLAN.md`, `QUICK_START_TESTFLIGHT.md`. Nothing
      was deleted — un-archive anything you miss.

## 6. Test coverage gaps (audit §9.5)

- [x] **`ReminderScheduler` + `ForecastStore`** — new `ForecastStoreTests.swift`
      (16 tests): cache round-trip / legacy migration / corrupt-file / staleness,
      `refreshIfNeeded` guards, `ReminderSettings` clamping + defaults,
      dismiss/snooze/unhide/reset semantics, and the pure
      `ReminderScheduler.scheduledTriggers` planning rules (reminder hour,
      past/horizon filtering, hidden skip, `maxScheduled` cap, nil-`notifiesOn`).
      The planning step was extracted from `sync` so it is testable without a
      notification center.
- [x] **Remaining services** — new `RemainingServicesTests.swift` (**35 tests**, suite now 153/153):
      `PlantDatabaseService` (11 — case-insensitive/family/empty/nonsense search,
      category filter, companion self+antagonist exclusion, barcode round-trip &
      unknown-miss), `BarcodeMatcherService` (5 — match hit/miss, seed save
      success + variety/garden links, `succeeded ⇔ error == nil` contract),
      `CompanionPlantService` (10 — compatibility mirroring, conflict pairs,
      compatible/conflicting filters, suggestion invariants incl. `excluding`),
      `SeasonService` (7 — year grouping newest-first, `lastScanDate` override,
      snapshot aggregation, delta nil/computation, restore count incl. same-garden
      skip, restore provenance + zone re-link + idempotency),
      `BarcodeScannerService` (2 — initial state, no-setup `stopSession` safety;
      the session lifecycle itself needs camera hardware — its decision logic is
      the matcher, covered above). All dataset-agnostic: they pass against both
      the bundled `plants.json` and the demo fallback.

---

## Already fixed (verified 2026-12-17)

| Audit item | Where the fix lives |
|---|---|
| §4.1 / §5.1 compile errors (3) | `shortDate(_:)` now uses the iOS 17-legal `.formatted(date:time:)` API; the scheduler loops per-request through the async `add(_:withCompletionHandler:)` form and logs each failure |
| §5.3 silent authorization failure | `RemindersView` shows denied / not-determined recovery guidance (`NotificationStatus` state) |
| §5.5 / §8.2 `try!` in previews | No `try!` anywhere in the app (verified by grep) |
| §5.6 force-unwraps on `.first`/`.last` | Gone — guarded access and explicit indexing (verified by grep) |
| §7.1 per-call `DateFormatter` | `WeatherService` caches its `yyyy-MM-dd` day-key formatter |
| §9.1 duplicated geocode table | The 19-city table now exists only in `WeatherService` (verified by grep) |
| §9.2 duplicated Open-Meteo client | One `fetchOpenMeteo` + `OpenMeteoDay` parser; `forecast()`/`dailyForecast()` are thin mappers (verified this session) |
| §5.4 remove-then-add notification loss | `sync` adds first, prunes stale identifiers after (this session) |
| §6.3 forecast cache in prefs plist | Caches/-backed file + one-shot migration (this session) |

## GUI audit — 2026-12-17 — ✅ REMEDIATED (session 3)

Full audit in **GUI_AUDIT.md** (supersedes docs/archive/GUI_IMPROVEMENTS_2026-12-16.md);
per-item resolution evidence in that file's §6. Summary:

- [x] **G-1 [High]** ManageGardensSheet — tap-row no longer starts the delete alert; swipe-delete goes through a confirmation (SettingsView, session 2)
- [x] **G-2 [Med]** Dynamic Type — `@ScaledMetric` replaced the fixed frames (BloomSequence, JournalTimeline, PlantingHealth, JournalView ×2); the fixed 48pt font became a CUV. No fixed sizes ≥52pt remain (only safe `minWidth` constraints)
- [x] **G-3 [Med]** VoiceOver — annotation pass over the flagged surfaces (map tools, delta badges, zoom toolbar, export preview, map thumbnail, sync retry)
- [x] **G-4 [Med]** Palette — semantic tokens replace raw colors in status displays (SeasonHistory deltas, PlantDetail rows + sun badge, ManualMapEditor canvas strokes/fills)
- [x] **G-5 [Med]** Refresh & freshness — `.refreshable` on Tasks + HarvestForecast; Weather shows "Updated …" with a staleness hint (session 2)
- [x] **G-6 [Low]** Map preview — `GardenMapThumbnail` rendered in LayoutEditor's "Map Preview" section (session 2)
- [x] **G-7 [Low]** Map editor zoom/pan — **this session**: 1×–5× center-anchored pinch, hand/pan mode, zoom toolbar (−/%/+/reset). Implemented as a draw transform + inverse-transformed gestures, so stored points and the pixels→meters math are untouched. Worth a quick device pass for gesture feel
- [x] **G-8 [Low]** Plant list — Library/My-Plants segmented scope + sort picker (name / days-to-maturity / category); My-Plants lists placed instances with zone/status and navigates via resolved variety
- [x] **G-9 [Low]** Previews — all 35 view files carry `#Preview`; shared seeded `PreviewData` + `.previewEnvironment()` in DesignSystem.swift (18 added, 7 upgraded from bare)
- [ ] **G-10 [Low]** Localization — *deferred on purpose*: ~600 strings across 35 files is high-regression-risk with zero user-visible gain for an English-only release; revisit when copy settles or a localized build is planned
- [x] **G-11 [Low]** Export preview — export now opens a preview sheet (summary, file, size, truncated JSON with text selection) with `ShareLink` inside; dead `ShareSheet` wrapper removed
- [x] **G-12 [Info]** Sync retry — `AppState.retryCloudKitSync()` + Settings "Try again" (session 2)
- [x] **G-13 [Low]** Delete affordances — Harvest + Journal rows gain context-menu Delete routing through the same confirmation as swipe (Layout zones/plants, Tasks, Reminders were already consistent)
- [ ] **G-14 [Info]** RemindersView split — *deferred by design*: pairs with the §9.4 file-splitting refactor session
- [x] **Old #17** Unified empty states — RotationPlannerView + BloomSequenceView converted to `ContentUnavailableView` (PlanLibrary was session 2)
