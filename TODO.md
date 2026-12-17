# Garden Planner — TODO

> **Updated 2026-12-17 (session 4 — repo cleanup).** Spike project removed,
> stale docs archived, stray caches purged, README rewritten to current state.
> Build green · tests **153/153** (iPhone 17 simulator).
> **Nothing in this file is deferred.** Every open item is either *blocked on
> you* (exact steps below) or a *scoped engineering task* with a named next
> step. Full history: `git log` + `docs/archive/`.

## 🔒 Blocked on you — user action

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
4. Upload: `HOME=/Users/josephwoods fastlane beta` from the repo root (the lane
   bumps the build number, archives, and uploads to internal testing).

### 2. LiDAR-device pass (needs a LiDAR iPhone/iPad)

- On-device scan regression pass — the map-editor zoom/pan and scan-flow
  changes from session 3 are device-verification territory.
- The §3.2 point-cloud collector refactor ships *with* this pass: the audit
  correctly flagged it as not safe to refactor the AR pipeline blindly, and the
  device is the test oracle.
- VoiceOver + largest-text-size pass over the custom-drawn surfaces (map-editor
  canvas, scan preview) — the §8.3 remainder. (The missing semantics themselves
  are engineering task 1 below.)

### 3. App Store release (after TestFlight sign-off)

- Submit with the privacy questionnaire; `docs/AppStoreConnect_Checklist.md`
  has the listing steps and `docs/privacy.html` is the privacy-policy page.

## 🔧 Scoped engineering tasks (open — not deferred; next sessions, in order)

1. **§8.3 code side** — accessibility semantics for the two custom-drawn
   surfaces (`ManualMapEditorView` canvas, `ScanCaptureView` AR preview):
   `.accessibilityElement(children: .ignore)` + state/label summaries.
   Build-verifiable; pairs with the VoiceOver pass under *Blocked on you* §2.
2. **§4.2/§8.1 `@Observable` migration** — `LiDARScanner`, `ForecastStore`,
   `ReminderStatus`, `BarcodeScannerService` → `@Observable`; call sites
   `@ObservedObject` → plain property/`@Bindable`, `@StateObject` → `@State`.
   Mechanical; the 153-test suite is the guard rail.
3. **§3.2 LiDAR serial collector** — accumulate points in a serial background
   collector with throttled snapshot publishing; per-frame work on the session
   delegate queue instead of the main actor. Verify on the device above.
4. **§9.4 + G-14 file splits** — `ReminderEngine.swift` (750) → climate/ENSO +
   date math + reminder construction; `GardenPlanner.swift` (740) → AppState /
   device diagnostics to `Utilities/DeviceDiagnostics.swift`;
   `LiDARScanner.swift` (564) → capture vs. map math; `ReminderEngineTests`
   (439) → split by responsibility; `RemindersView` (472, **G-14**) → extract
   permission guidance + per-garden list. Borderline: `SettingsView` (470),
   `WeatherService` (424), `VarietyModel` (405).
5. **G-10 localization** — add `Localizable.xcstrings` and wrap user-facing
   strings (~600 across 35 views); a dedicated pass once copy is frozen.

## ✅ Closed this session (2026-12-17, session 4)

- **§9.3** — `GardenPlannerSpike/` **removed** from the tree. It was never
  referenced by the main project, any script, or CI; the full source stays in
  git history (`git checkout cf62a86 -- GardenPlannerSpike` restores it).
- Stale docs archived to `docs/archive/`: `QUICK_START_TESTFLIGHT.md`
  (described 2.0.0/build 3 and an outdated team ID — superseded by README +
  `docs/AppStoreConnect_Checklist.md`) and `GardenPlanner/PHASE1_STATUS.md`
  (Sep-2026 alpha scaffold notes).
- Repo hygiene: removed the stray `Library/` Python-cache tree (one `.pyc` had
  been committed — now untracked; `Library/` is gitignored) and deleted
  `.DS_Store` files.
- **README.md** rewritten to current state (2.3.0/build 10, 153 tests,
  reminders shipped, security posture, accurate blockers).
- **This TODO** restructured: no deferred items; every open item has an owner
  and a next step.
- Resolution status appended to `GUI_AUDIT.md` (§6) and `CODE_AUDIT.md` so
  neither reads as an open findings list.

## Closed in sessions 1–3 (pointers)

Everything else is done: the reminders feature (commits `761c6c2` +
follow-ups), all §2–§8 audit fixes, key relocation to `~/.private/keys/`,
`ITSAppUsesNonExemptEncryption`, and the session-3 GUI batch (map-editor
pinch-zoom/pan, plant-list scope + sort, export preview-before-share, seeded
`#Preview`s for all 35 views, `RemainingServicesTests`). Per-item evidence:
`git show cf62a86:TODO.md` and the commit messages leading to it.
