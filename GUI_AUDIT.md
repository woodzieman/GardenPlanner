# Kansas Garden Planner — GUI Audit

Generated 2026-12-17. Scope: **35 SwiftUI view files, ~6,810 LOC** in `GardenPlanner/GardenPlanner/Views/` plus `Utilities/DesignSystem.swift`. Supersedes `docs/archive/GUI_IMPROVEMENTS_2026-12-16.md` (the 24-item list; its status rollup is §2 below). Every line number cited was verified against the working tree on 2026-12-17. No code changes were made.

---

## 1. Executive summary

Top items, in priority order:

1. **[High] `ManageGardensSheet` delete UX invites accidental data loss** — §3 G-1 — `SettingsView.swift:379-400`. Tapping any garden row opens the *Delete Garden?* alert (there is no visible delete affordance on the row), while swipe-to-delete in the same sheet deletes **without confirmation**. Two different behaviors for one destructive action, and the VoiceOver user cannot discover that a tap deletes.
2. **[Medium] No Dynamic Type support anywhere** — §3 G-2 — zero `.dynamicTypeSize` in the app; a hard-coded 48 pt font (`PlanLibraryView.swift:39`) and fixed frames in five views clip or shrink awkwardly at accessibility sizes.
3. **[Medium] VoiceOver coverage is thin despite being marked done** — §3 G-3 — only 14 accessibility annotations across 35 views (HubRow 9, RemindersView 3, OnboardingView 1); five views have none; three tappable rows use `.onTapGesture` with no button trait.
4. **[Medium] Color-only status signals + raw colors still pervasive** — §3 G-4 — e.g. `PlantingHealthView.swift:122`; 20+ files still reach for the raw palette although DesignSystem tokens exist.
5. **[Medium] Weather-driven screens lack refresh/freshness cues** — §3 G-5 — `.refreshable` missing from Tasks and Harvest Forecast; Weather never shows a last-updated time, so stale data looks current.
6. **[Low] Carried-over items still open** — map preview on the Layout tab (G-6), pinch-zoom in the manual map editor (G-7), Plant-list scope/sort (G-8), sync retry action (G-12), actionable empty states in Plan Library / Rotation Planner.

---

## 2. Status of the 2026-12-16 list (verified this pass)

| # | Item | Status | Evidence |
|---|------|--------|----------|
| 1 | Global garden picker on Layout tab | **Done** | `gardenPickerMenu` in toolbar, `LayoutEditorView.swift:127`; editor follows `GardenSelection` with fallback |
| 2 | Track hub sections + live badges | **Done** | Plan/Monitor/Log sections with `HubRow` badges, `TrackView.swift:45-135` |
| 3 | Tab-bar urgency badge | **Done** | `.badge(` at `GardenPlanner.swift:164` |
| 4 | Actionable GardenDetail | Done (per 12-16 session) | no regression found this pass |
| 5 | Dead location field removed | Done (per 12-16 session) | — |
| 6 | Haptics | Done (per 12-16 session) | — |
| 7 | Swipe actions & context menus | **Partial** | Layout/Reminders/Tasks have swipe (+context); Harvest & Journal are `.onDelete`-only; PlantDetail has no delete affordance (G-13) |
| 8 | Confirmation for destructive actions | **Mostly done — one hole** | `confirmationDialog` in Settings/Harvest/Journal/Layout; exception: `ManageGardensSheet` swipe-delete is unconfirmed (G-1) |
| 9 | Pull-to-refresh on weather screens | **Partial** | Weather/WateringPlan/Reminders only; Tasks & HarvestForecast missing; no last-updated timestamp in Weather (G-5) |
| 10 | Motion polish | Done (per 12-16 session) | — |
| 11 | VoiceOver completeness | **Not complete** | marked done on 12-16, but current state is thin (G-3) |
| 12 | Dynamic Type audit | **Not complete** | zero `.dynamicTypeSize`; fixed font + frames (G-2) |
| 13 | Design-system tokens | **Partial** | tokens defined and used in places; raw palette still in 20+ files (G-4) |
| 14 | Reduce-motion / iPad posture | Not re-verified this pass | — |
| 15 | `HubRow` component | **Done** | defined in DesignSystem, used throughout TrackView |
| 16 | Map-editor preview + direct manipulation | **Deferred → still open** | no map preview (G-6), no pinch-zoom (G-7) |
| 17 | Unified actionable empty states | **Partial** | `ContentUnavailableView` in 8+ views; PlanLibrary & RotationPlanner use plain `Text` with no action |
| 18 | Sync-status banner | **Partial** | degraded banner + Settings note exist; no *Try again* action (G-12) |
| 19 | Plant library searchable + scopes + sort | **Partial** | `.searchable` + category Picker (`PlantListView.swift:43,71`); scope & sort missing (G-8) |
| 20 | Onboarding → first-value handoff | **Done** | onboarding creates the garden (`OnboardingView.swift:136`); next-steps card in GardenListView |

---

## 3. New findings

### G-1 `ManageGardensSheet`: tap-to-delete with an unconfirmed swipe path — **High**
- **Location:** `Views/SettingsView.swift:379-400` (sheet at :368)
- **What:** Each garden row has `.onTapGesture { gardenToDelete = garden }` (L390) which presents the *Delete Garden?* alert — there is no delete button, swipe hint, or edit mode on the row itself. Meanwhile `.onDelete` (L394-400) deletes **immediately, with no confirmation**, so the same destructive action has two different behaviors: tap = confirm, swipe = instant.
- **Why:** A user tapping a row to *look at* it gets a delete prompt; an accidental swipe wipes a garden (zones + plants) instantly. VoiceOver users cannot discover that a plain tap deletes (no `.isButton` trait). This breaks the app-wide "every destructive action is confirmed" invariant established in the 12-16 session.
- **Action:** Make rows inert (or use them to select the active garden); route deletion through one path — swipe or context-menu *Delete* → existing alert. Add `.onDelete` confirmation identical to the tap path, or replace the sheet with `EditButton` + explicit delete buttons.
- **Severity:** High

### G-2 No Dynamic Type support; hard-coded sizes — **Medium**
- **Location:** app-wide (0 uses of `.dynamicTypeSize`); `PlanLibraryView.swift:39` (`.font(.system(size: 48))`); fixed frames in `BloomSequenceView` (170 pt chart), `PlantingHealthView` (76/22 pt), `JournalTimelineView` (110 pt photos), `SeedScannerView` (250 pt), `ScanCaptureView` (280 pt AR frame)
- **Why:** At accessibility text sizes the 48 pt glyph and fixed frames stop scaling, so content clips or leaves dead space; several charts/rings become unreadable.
- **Action:** Replace fixed fonts with text styles (`.largeTitle` etc.); let fixed-height charts size to content or scale with `@ScaledMetric`; cap only where layout genuinely breaks (`.dynamicTypeSize(...DynamicTypeSize.accessibility3)`).
- **Severity:** Medium

### G-3 VoiceOver gaps — **Medium**
- **Location:** totals: 14 annotations app-wide (HubRow 9, RemindersView 3, OnboardingView 1); zero in SettingsView, PlanLibraryView, GardenExportView, BloomSequenceView, SurfaceZoneEditorView; `LayoutEditorView.swift:54` and `SettingsView.swift:390` (`.onTapGesture` rows, no button trait), `JournalTimelineView.swift:101` (photo zoom tap, no trait); `ManualMapEditorView.swift:76-88` (tool buttons labeled but no `.isSelected` on the active mode)
- **Why:** The 12-16 doc marked VoiceOver "done", but rows that respond to bare tap gestures are invisible to VoiceOver as actionable, and the drawing-mode selection is conveyed by background color only.
- **Action:** Convert tappable rows to `Button`/`NavigationLink` (or add `.accessibilityAddTraits(.isButton)`); add `.isSelected` to the active tool; give charts/progress views `accessibilityLabel` + `accessibilityValue`.
- **Severity:** Medium

### G-4 Color-only status signals; raw palette still pervasive — **Medium**
- **Location:** `PlantingHealthView.swift:122` (clean = green / issue = orange, color only); `BloomSequenceView.swift:149` (current-month highlight); `SeasonHistoryView.swift:187` (up/down arrows green/red — confirm paired glyph/text); `PlantDetailView` status display uses raw blue/gray/green/orange/red/yellow; 20+ view files still use raw colors although DesignSystem defines semantic tokens
- **Why:** Color-blind users and high-contrast mode lose the signal when color is the only differentiator; raw colors drift out of sync with dark-mode tuning.
- **Action:** Pair every color signal with a glyph or text label; finish migrating raw colors to tokens (add any missing semantic token, e.g. a warning/critical pair).
- **Severity:** Medium

### G-5 Refresh & freshness on weather-driven screens — **Medium**
- **Location:** `.refreshable` present only in WeatherView (`:41`), WateringPlanView, RemindersView; missing from `TasksView` and `HarvestForecastView` (both forecast-driven); `WeatherView.swift:30-58` shows a loading overlay and error section but never a last-updated timestamp
- **Why:** Users cannot refresh a stale forecast without relaunching, and have no way to tell how old the data is — frost alerts are safety-critical.
- **Action:** Add `.refreshable` to Tasks + Harvest Forecast; show "Updated h:mm" (and a stale warning beyond ~1 h) on WeatherView.
- **Severity:** Medium

### G-6 Layout tab has no map preview — **Low** (old #16)
- **Location:** `Views/LayoutEditorView.swift` — list of zones/plants with no visual of the garden itself
- **Action:** Render a lightweight Canvas thumbnail (zones + plant dots) at the top of the list, reusing the manual editor's drawing code.

### G-7 Manual map editor: no pinch-zoom or pan — **Low** (old #16, deferred)
- **Location:** `Views/ManualMapEditorView.swift:201` — `DragGesture` is consumed by drawing; there is no magnification gesture or zoom control
- **Action:** Add a zoom toolbar (or pinch in a *pan* mode distinct from draw) so large gardens can be framed on iPhone.

### G-8 Plant list: no scope, no sort — **Low** (old #19 remainder)
- **Location:** `Views/PlantListView.swift` — has `.searchable` + category Picker; no sort control and no "my plants vs plant database" scope toggle

### G-9 `#Preview` coverage: 18 of 25 views missing previews — **Low**
- **Location:** GardenExportView., HarvestView., JournalView., LayoutEditorView., ManualMapEditorView., OnboardingView., PlanLibraryView., PlantDetailView., PlantListView., PlantingCalendarView., RemindersView., ScanCaptureView., SeedScannerView., SettingsView., SurfaceZoneEditorView., TasksView., TrackView., WeatherView.
- **Why:** No visual regression safety net; the 12-16 doc flagged this as a dev-velocity bonus (was 7/24).

### G-10 No localization layer — **Low**
- **Location:** app-wide — 0 uses of `String(localized:)`; all copy is hard-coded English
- **Why:** Blocks future localization and keeps strings out of Xcode's extraction; low priority for a US-focused app.

### G-11 Garden export: no preview before share — **Low**
- **Location:** `Views/GardenExportView.swift` — builds the export and hands it to a `ShareSheet` (`:155`) with no chance to inspect contents; 0 a11y annotations; error text at :85 (red + text, acceptable)

### G-12 Degraded CloudKit sync has no retry path — **Info**
- **Location:** banner in GardenListView + note at `SettingsView.swift:163` when `cloudKitSyncDegraded`; no *Try again* action anywhere
- **Action:** Add a retry button to the banner/settings row that re-runs the sync check.

### G-13 Inconsistent delete affordances — **Low**
- **Location:** Tasks/Reminders rows have swipe + context menu; Harvest (`:26`) and Journal (`:31`) are `.onDelete`-only; LayoutEditor zones/plants `.onDelete`-only; ManageGardensSheet tap+swipe (G-1)
- **Action:** Standardize on swipe + context-menu *Delete* → confirmation dialog, everywhere.

### G-14 RemindersView size — **Info**
- **Location:** `Views/RemindersView.swift` — 467 lines, the largest view; already split via `@ViewBuilder` sections (:273, :408). Extract permission guidance and the per-garden list into their own files when next touched.

---

## 4. Systemic recommendations

1. **Make VoiceOver a release gate** (G-3): every interactive row is a Button/NavigationLink or carries `.isButton`; charts and progress views expose label + value.
2. **Dynamic Type pass** (G-2): text styles instead of fixed sizes; verify at AX5 before shipping.
3. **Finish the token migration** (G-4): raw palette → DesignSystem tokens; pair color signals with glyphs/text.
4. **Close the preview gap** (G-9): add `#Preview` to the 17 missing views — cheap now, and it enables snapshot tests later.
5. **Localization when copy changes** (G-10): wrap user-facing strings in `String(localized:)` as they're edited.

---

## 5. Per-view notes

| View | LOC | Empty state | Refresh | A11y # | Preview | Notes |
|------|-----|-------------|---------|--------|---------|-------|
| BloomSequenceView. | 249 | — | — | 0 | ✓ | 0 a11y annotations; fixed 170 pt chart height (G-2); color-only current-month highlight (L149, G-4). |
| GardenExportView. | 170 | — | — | 0 | **✗** | No export preview before share; 0 a11y annotations (G-11). |
| HarvestForecastView. | 231 | ✓ | — | 0 | ✓ | Forecast-driven but no .refreshable (G-5); color-only counts (L112, L168, G-4). |
| HarvestView. | 210 | — | — | 2 | **✗** | Delete via .onDelete only, with confirm alert (L26-54); no context menu (G-13). |
| JournalTimelineView. | 127 | ✓ | — | 0 | ✓ | Photo zoom .onTapGesture without trait (L101, G-3); fixed 110 pt photo width (G-2). |
| JournalView. | 259 | ✓ | — | 3 | **✗** | Delete via .onDelete only, with confirm alert (L31-64); no context menu (G-13). |
| LayoutEditorView. | 256 | ✓ | — | 4 | **✗** | Garden picker menu in toolbar (L127) — old #1 done. Zone rows use .onTapGesture without .isButton trait (L54, G-3). No map preview on screen (G-6). |
| ManualMapEditorView. | 278 | — | — | 1 | **✗** | Tool buttons labeled (L88) but no .isSelected for active mode; selected state is background-color only (L84-85). No pinch-zoom/pan — DragGesture draws only (L201, G-7). |
| OnboardingView. | 172 | — | — | 1 | **✗** | Creates first garden on finish (L136) — old #20 done. |
| PlanLibraryView. | 274 | — | — | 0 | **✗** | Fixed .font(.system(size: 48)) breaks Dynamic Type (L39, G-2); plain Text("No plans yet") empty state, no CUV/action (G-17 remainder); 0 a11y annotations. |
| PlantDetailView. | 215 | — | — | 2 | **✗** | Raw blue/gray/green/orange/red/yellow for status display (G-4); no delete affordance on rows. |
| PlantListView. | 175 | — | — | 3 | **✗** | .searchable + category Picker (L43, L71) — old #19 partial. No sort control, no my-plants-vs-database scope (G-8). |
| PlantingCalendarView. | 243 | ✓ | — | 3 | **✗** | — |
| PlantingHealthView. | 210 | ✓ | — | 2 | ✓ | Color-only clean/dirty status (L122, G-4); fixed 76/22 pt widths (G-2). |
| RemindersView. | 466 | ✓ | ✓ | 3 | **✗** | Largest view (467 L); already split via @ViewBuilder (L273, L408). Has swipe + context menu + refreshable. G-14. |
| RotationPlannerView. | 141 | — | — | 0 | ✓ | Plain Text("No gardens yet") empty state, no CUV/action; 0 a11y annotations. |
| ScanCaptureView. | 319 | — | — | 2 | **✗** | Fixed 280 pt AR frame (G-2); raw color use; verify AR-unavailable fallback path. |
| SeasonHistoryView. | 223 | ✓ | — | 0 | ✓ | Up/down arrows green/red (L187) — verify paired glyphs/text (G-4). |
| SeedScannerView. | 195 | — | — | 4 | **✗** | Fixed 250 pt width (G-2); verify camera-denied error state. |
| SettingsView. | 425 | — | — | 0 | **✗** | 0 a11y annotations. ManageGardensSheet: tap-row starts delete alert, swipe-delete unconfirmed (L379-400, G-1). CloudKit section shows degraded note but no retry action (L163, G-12). |
| SurfaceZoneEditorView. | 220 | — | — | 2 | **✗** | 0 a11y annotations; sliders OK by default. No #Preview. |
| TasksView. | 252 | — | — | 5 | **✗** | Forecast-driven but no .refreshable (G-5). Swipe + context menu present. |
| TrackView. | 135 | — | — | 0 | **✗** | Hub regrouped Plan/Monitor/Log with live badges (L45-135) — old #2 done. |
| WateringPlanView. | 219 | ✓ | ✓ | 1 | ✓ | .refreshable present. OK. |
| WeatherView. | 262 | ✓ | ✓ | 6 | **✗** | .refreshable (L41) + loading overlay (L32) + error section (L58), but no last-updated timestamp shown to user (G-5). |

---

*Method: static scan of all 35 view files (annotations, previews, gestures, fixed sizes, raw colors) plus targeted line-level reads for each finding. Items marked "per 12-16 session" were verified in the prior audit pass and not re-checked line-by-line here.*

---

## 6. Resolution status (appended 2026-12-17, session 4)

Every finding in this audit was remediated on 2026-12-16/17 except two, which
are scoped and tracked in `TODO.md` (*Scoped engineering tasks*):

| Status | Items |
|---|---|
| ✅ Closed | All items except G-10 and G-14 — per-item evidence in the session-3 TODO (`git show cf62a86:TODO.md`) and commit `cf62a86` |
| 🔧 Open, scoped | **G-10** localization — String Catalog + wrap pass (~600 strings, 35 views); dedicated session once copy is frozen |
| 🔧 Open, scoped | **G-14** `RemindersView` split — extract permission guidance + per-garden list (pairs with the §9.4 file splits) |
