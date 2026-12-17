# Kansas Garden Planner (3D Garden Planner)

iOS app for planning garden beds: LiDAR/manual yard scanning, surface-zone painting,
plant placement against a 121-variety plant database, planting calendar, tasks,
harvest tracking, journal, and season planning (rotation, watering, pollinators,
harvest forecast, garden health score).

- **Stack:** SwiftUI + SwiftData + CloudKit (private DB), ARKit scene depth
- **Bundle:** `com.josephwoods.GardenPlanner` · **Team:** `2LFBN27WK8` · **iOS 17+**
- **Current release:** 2.2.0 (build 9) — built, signed, TestFlight-ready; upload pending a fresh App Store Connect API key (see BETA_BUILD_STATUS.md)
- **Tests:** 78 in `GardenPlannerTests` (`xcodebuild test` on iPhone simulator, all green)

## Build

```bash
cd GardenPlanner
xcodebuild -project GardenPlanner.xcodeproj -scheme GardenPlanner \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' test   # or `build`
```

## TestFlight upload (fastlane)

The `beta` lane (in `fastlane/Fastfile`) does everything headlessly:
`ensure_git_status_clean` → `increment_build_number` → `gym` (archive + export)
→ `pilot` (upload, internal testing).

```bash
HOME=/Users/josephwoods fastlane beta   # from the repo root
```

> **⚠️ Note for agent/CI terminals (learned 2026-12-16):** terminals spawned by
> Unsloth Studio override `HOME` to the project folder. That hides the login
> keychain from `security`/`codesign`, so archiving fails with
> "no identity found" even though the Apple Distribution certificate is fine.
> Prefix the command with `HOME=/Users/josephwoods` (as above). In a normal
> Terminal.app session this is not needed.

**API key config** — `fastlane/app_store_connect_api_key.json` (gitignored, never commit):

```json
{ "key_id": "QN34L3674Y", "issuer_id": "<ASC issuer UUID>", "key": "/abs/path/AuthKey_QN34L3674Y.p8" }
```

- The **Issuer ID** is a UUID from App Store Connect → *Users and Access* →
  *Integrations* → *App Store Connect API*. (It is **not** the team ID — putting
  the team ID there causes a silent 401 at upload time.)
- Signing is automatic (`CODE_SIGN_STYLE = Automatic`); the App Store distribution
  profile is Xcode-managed and currently valid to Sep 2027.
- Upload artifacts (`GardenPlanner.ipa`, `GardenPlanner.app.dSYM.zip`) are
  gitignored — keep the dSYM around for crash symbolication.
- After each upload, check App Store Connect for a **Missing Compliance** banner
  (`ITSAppUsesNonExemptEncryption` is not yet in the generated Info.plist; the
  app uses only exempt encryption, so it's a one-click answer — but adding the
  key to the project would end the prompt for good).
