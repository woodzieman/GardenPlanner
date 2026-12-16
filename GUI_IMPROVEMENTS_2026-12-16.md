# GUI Improvements — 20 Ways (2026-12-16)

Evidence-based review of the 24 views (5,186 LOC) + root app file. Each item cites
where the gap is. Effort: **S** = <1h, **M** = half-day, **L** = a session+.

Coverage scan that motivated this list: haptics **0/24** views · `.searchable`
**0/24** · `contextMenu` **0/24** · `swipeActions` **0/24** · `confirmationDialog`
**1/24** · `.refreshable` **1/24** · animations **3/24** · `ContentUnavailableView`
**6/24** · zero-a11y-annotations **10/24** · `#Preview` **7/24** · DesignSystem tokens
exist but TrackView/GardenListView use raw `.blue/.pink/.green` instead.

---

## Status — implemented 2026-12-16 (session 2)

**Done (17):** 1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12, 13, 15, 17, 18, 19, 20

**Partial (2):**
- **10 (motion polish)** — SwiftUI's default list animations already respect Reduce Motion; the full matched-geometry/transition pass is deferred.
- **14 (stance)** — Reduce Motion is now honored where animations were added (TasksView); iPad/landscape support remains deferred.

**Deferred (1):**
- **16 (map editor rebuild)** — map preview in LayoutEditor, pinch/pan + on-screen zoom, stroke undo. Its own session.

Implementation notes:
- No new Swift files: the pbxproj has no synchronized groups, so `HubRow`, `GardenSelection`, and `CloudKitDegradedBanner` live in `DesignSystem.swift`.
- Task deletion stays swipe-only without confirmation (tasks are trivially re-creatable); garden/zone/plant/journal/harvest deletes all confirm now.
- Bonus fix: Settings → About shows the real bundle version instead of a hardcoded "2.0.0-beta".

---

## A. Navigation & information architecture

**1. Global garden picker — the Layout tab silently edits garden #1.**
`LayoutEditorView.swift:21` does `selectedGarden ?? gardens.first` and there is no
picker UI; `selectedGarden` is only set `.onAppear`. With 2+ gardens the user can't
tell *which* garden they're editing. Add a toolbar `Menu`/`Picker` bound to a shared
`@AppStorage("selectedGardenId")` and scope Layout/Plant/Track views to it. **(M)**

**2. Group the Track hub into sections with live badges.**
`TrackView.swift` is 11 flat, identical `NavigationLink` rows (232 lines of copy-paste).
Group into *Plan* (calendar, rotation, watering) / *Monitor* (health, forecast, weather,
blooms) / *Log* (tasks, harvest, journal, history) and badge rows with live counts
("3 tasks due", "2 beds need water", "4 ready to harvest"). **(M)** — pairs with #15.

**3. Tab-bar badges for urgency.**
`MainTabView` (GardenPlanner.swift) has plain tab items. `.badge()` the Track tab with
overdue tasks and the Plants tab with the library count so the app surfaces work without
being opened. **(S)**

**4. Make GardenDetailView actionable.**
It's a plain info list (zones/plants/scans as bare text rows). Add a summary header card
(zones, plants, health-score ring link) and quick actions: *Scan yard*, *Add zone*,
*Open in Layout*, *Log harvest*. Turns the app's weakest screen into a hub. **(M)**

**5. Remove the dead location field in AddGardenSheet.**
`TextField("Address or ZIP code", text: .constant("Auto-detected")).disabled(true)` is a
disabled control showing placeholder text — reads as broken. Wire it to real location
search or drop it and keep the caption. **(S)**

---

## B. Interaction & feedback

**6. Haptics everywhere — currently zero.**
No `UIImpactFeedbackGenerator`/`.sensoryFeedback` in any view. iOS 17's
`.sensoryFeedback(.success, trigger:)` is one line per event: task complete, harvest
logged, zone saved, scan succeeded, destructive delete (`.warning`), onboarding finish.
**(S–M)**

**7. Swipe actions & context menus on rows.**
0 `swipeActions`, 0 `contextMenu` app-wide. Plants, zones, tasks, journal entries, and
harvest records should offer swipe-to-delete/edit and long-press menus (duplicate, share,
mark done). Today most rows have *no* edit path at all. **(M)**

**8. Confirmation + undo for destructive actions.**
Only SettingsView uses `confirmationDialog`. Zone delete (`LayoutEditorView` `.onDelete`)
and plant/task deletes happen with no confirm and no undo. Add confirm dialogs *or* a
snackbar-style undo (retain the deleted object, re-insert on tap) — undo is friendlier
than confirm for a gardening app. **(M)**

**9. Pull-to-refresh on weather-driven screens.**
Only 1 view has `.refreshable`. WeatherView, WateringPlanView, HarvestForecastView, and
TasksView (calendar-derived) should refresh, plus `.task`-based refresh when data is
stale (>1h) on appear. **(S)**

**10. Motion polish.**
Only 3 views animate anything. Add `withAnimation` on list insert/delete (zones, tasks),
spring on sheet presentation, and a `matchedGeometryEffect` or at least consistent
default transitions hub→detail. Respect `accessibilityReduceMotion` (see #14). **(M)**

---

## C. Accessibility & adaptive layout

**11. VoiceOver completeness.**
10/24 views have zero accessibility annotations, and status is often **color-only**:
health-score ring, watering verdicts (skip/normal/urgent), bloom badges. Add
`accessibilityLabel`/`accessibilityValue` ("Urgent — water today"), combine rows into
single elements (`.accessibilityElement(children: .combine)`), and label canvas-drawn
map elements. **(M)**

**12. Dynamic Type / small-screen audit.**
14 fixed `.frame(width:/height:)` usages and no `.dynamicTypeSize` handling anywhere.
At SE width + XXL text, TrackView rows, the health ring, and ManualMapEditor controls
will clip or overflow. Convert fixed frames to `minWidth`/`maxWidth`, test at
`--UITestingUITests`-style large-text settings. **(M)**

**13. Adopt the design-system tokens (also fixes dark-mode odds).**
`Utilities/DesignSystem.swift` defines `gardenPrimary/Secondary/Accent/Warning/Error/Success`
+ rounded fonts, but TrackView uses `.blue/.pink/.red/.teal`, GardenListView `.green`,
and 9 hardcoded `.white/.black/.gray` remain. Swap raw colors for tokens → consistent
brand + guaranteed dark-mode variants (the colorsets already ship light/dark). **(S–M)**

**14. Reduce-motion, landscape & iPad posture.**
Decide and encode: honor `@Environment(\.accessibilityReduceMotion)`; currently the app
is portrait-locked iPhone-only (no orientation keys in the generated Info.plist, no
idiom handling). At minimum document the stance; ideally support landscape for the map
editor (the one surface that benefits) and `NavigationSplitView` on iPad. **(L for iPad,
S for reduce-motion)**

---

## D. Surface-specific

**15. Extract a `HubRow` component.**
TrackView's 11×~20-line HStack blocks are pure boilerplate. One
`HubRow(icon:title:subtitle:badge:tint:)` in DesignSystem.swift halves the file and
makes #2's badges/sections trivial. **(S)**

**16. Map-editor UX: preview + direct manipulation.**
LayoutEditor is a *list* of zones — the signature "paint your yard" experience lives in
the separate ManualMapEditor. Add a read-only map preview at the top of LayoutEditor
(tap a zone row → highlight it on the preview), and in ManualMapEditor add pinch/pan with
visible zoom controls, snap-to-grid toggle, and stroke undo. **(L)**

**17. Unified, actionable empty states.**
18/24 views hand-roll minimal empty text; only 6 use `ContentUnavailableView`. Standardize
on it **with action buttons** ("Scan your yard", "Add your first plant", "Import a plan")
so empty states teach instead of just informing. **(S–M)**

**18. Sync-status banner (ties into the CloudKit top-priority issue).**
The container silently degrades to local-only when CloudKit validation fails (today!).
Surface it: `AppState` records the fallback, and RootView/Settings show a persistent
banner — "iCloud sync is off; data stays on this device" — with a *Try again* action.
Users currently have no way to know sync isn't happening. **(S–M)**

**19. Plant library: `.searchable` with scopes + sort.**
PlantListView hand-rolls a search field + category `Picker` + pollinator toggle. Move to
`.searchable(text:)` with category **scopes** (All/Vegetables/Herbs/…), add a sort menu
(name, harvest window, water need), keep the count badge. Sets the pattern for the rest
of the app (gardens, journal, tasks have no search at all). **(M)**

**20. Onboarding → first-value handoff.**
Onboarding (4 steps, progress bar — decent) dumps users into an empty app. After
`hasCompletedOnboarding`, auto-open an "Create your first garden" sheet *or* offer a
sample-garden tour; add a dismissible "Next steps" checklist card on the Gardens tab
(scan yard → place plants → check calendar) until 3 milestones are hit. **(M)**

---

## Suggested order

| Phase | Items | Why |
|---|---|---|
| Quick wins (one sitting) | 3, 5, 6, 9, 13, 15, 17 | All **S**, mostly mechanical, big polish-per-line |
| Core UX | 1, 2, 4, 7, 8 | Fixes real navigation/data-safety gaps |
| Accessibility pass | 11, 12, 14, 18 | One focused a11y/QA session; 18 doubles as CloudKit-issue visibility |
| Bigger builds | 10, 16, 19, 20 | Each is its own mini-project |

**Bonus (dev velocity, not user-facing):** `#Preview` coverage is 7/24 — adding previews
to the new feature views (WateringPlan, RotationPlanner, HarvestForecast, BloomSequence,
JournalTimeline) makes simulator-less iteration possible and catches layout bugs early.
