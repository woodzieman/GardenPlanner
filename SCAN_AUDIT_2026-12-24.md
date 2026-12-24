# Scanning code audit — 2026-12-24

## Scope

Reviewed the LiDAR capture path, depth unprojection, point-cloud collector,
ground-plane/map math, heightmap and mesh construction, scan persistence, and
scan-to-zone conversion. Existing audit remediations were preserved; this pass
focused on remaining correctness and defensive-coding gaps.

## Findings and resolutions

1. **Degenerate scans could be marked processed and saved.**
   `GardenMapPipeline.process` did not enforce the existing `ScanError.noBoundary`
   case. It now throws when the computed hull has fewer than three vertices,
   preventing an invalid scan from reaching the save path.

2. **Malformed boundaries could crash map bounds/area calculations.**
   `GardenMap` now filters vertices to two finite coordinates before storing the
   boundary and computing bounds/area. This matches the existing `SurfaceZone`
   defensive behavior.

3. **Non-finite projected points and grid bounds could poison hull/grid/mesh
   construction.** Boundary, heightmap, and mesh paths now reject or ignore
   non-finite inputs. Grid sizing also avoids `Int` multiplication overflow and
   checks floating-point node counts before conversion.

4. **Geometry encoding silently substituted malformed vertices with `[0, 0]`.**
   `CloudKitGeometry.encode` now throws `GeometryError.malformedBoundary` instead
   of corrupting the saved polygon. Its grid-count check uses division rather
   than an overflowing `cols * rows` product.

5. **The depth buffer could remain locked if its base address was missing.**
   The unlock defer is now installed immediately after a successful lock. The
   inverse projection and reconstructed camera points are also checked for
   finite values before use.

## Regression coverage

Added six tests covering malformed map boundaries, saved geometry rejection,
safe mesh clipping, non-finite hull/grid/mesh inputs, and degenerate pipeline
boundaries.

## Verification

- Full simulator suite: **291 tests, 0 failures**, `** TEST SUCCEEDED **`.
- Pinned SwiftFormat 0.58.7 trailing-whitespace lint: **0/111 files require
  formatting**.
- `git diff --check`: clean.

## Remaining device validation

ARKit session ownership, camera permission, background pause/resume, and real
LiDAR depth behavior still require the physical-device pass documented in
`TODO.md`; simulator tests do not replace that validation.
