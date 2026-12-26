import SwiftUI
import UIKit

// MARK: - Scan geometry preview (audit §A6)

/// Top-down rendering of a processed scan: an elevation heat grid with the
/// convex-hull boundary outlined on top.
///
/// The heightmap + boundary used to be computed, persisted, and
/// CloudKit-synced without any view ever displaying them (audit §A6) — this
/// is the renderer. Scan-local coordinates are correct here: the geometry
/// belongs to this scan's ground frame, not to the garden plan.
///
/// 2026-12-17 (mesh detail): the grid resolution is now explicit — grids are
/// no longer square (cols/rows come from the area and the selected cell
/// size), so the old `squareRoot()`-of-the-count guess is gone.
struct ScanGeometryPreview: View {
    let boundary: [[Double]]
    let heightmap: [Float]
    /// Explicit grid resolution from the processed scan.
    let gridCols: Int
    let gridRows: Int

    // G-2: a hard-coded 170 pt frame clipped the map at accessibility text
    // sizes. Grow with the user's text size like BloomSequence's chart.
    @ScaledMetric(relativeTo: .body) private var scanHeight: CGFloat = 170

    /// Boundary bounds in projected ground coordinates (normalized overlay space).
    private var boundaryRect: CGRect {
        var minX = Double.greatestFiniteMagnitude, maxX = -Double.greatestFiniteMagnitude
        var minY = Double.greatestFiniteMagnitude, maxY = -Double.greatestFiniteMagnitude
        for p in boundary where p.count >= 2 {
            minX = min(minX, p[0]); maxX = max(maxX, p[0])
            minY = min(minY, p[1]); maxY = max(maxY, p[1])
        }
        guard minX < maxX, minY < maxY else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    var body: some View {
        let rect = boundaryRect
        let points = boundary.filter { $0.count >= 2 }
        Canvas { ctx, size in
            // Elevation heat grid.
            if gridCols > 0, gridRows > 0,
               let ui = Self.elevationImage(heightmap, cols: gridCols, rows: gridRows)
            {
                let resolved = ctx.resolve(Image(uiImage: ui))
                ctx.draw(resolved, in: CGRect(origin: .zero, size: size))
            }
            // Convex-hull boundary (dark halo + white line so it reads
            // against any heat color). Both overlays share the same
            // normalized mapping, so they stay aligned.
            guard points.count >= 2 else { return }
            var path = Path()
            for (i, p) in points.enumerated() {
                let pt = CGPoint(
                    x: CGFloat((p[0] - rect.minX) / rect.width) * size.width,
                    // Flip: +z' runs up the screen, matching the image.
                    y: (1 - CGFloat((p[1] - rect.minY) / rect.height)) * size.height
                )
                if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
            path.closeSubpath()
            ctx.stroke(path, with: .color(.black.opacity(0.5)), lineWidth: 4)
            ctx.stroke(path, with: .color(.white), lineWidth: 1.5)
        }
        .frame(maxWidth: .infinity)
        .frame(height: scanHeight)
        .background(Color.black.opacity(0.85))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Scanned ground map"))
        .accessibilityValue(Text("\(points.count) boundary vertices, \(heightmap.count) elevation samples"))
    }

    /// Height grid → heat-ramp UIImage (green → amber → red with elevation;
    /// cells at or below the ground plane stay dark). Pure and testable.
    /// Pure image generation (no view state) — `nonisolated` so unit tests
    /// and off-main-actor callers can use it without hopping to the main
    /// actor (Swift 6 inferred main-actor isolation from the enclosing View).
    nonisolated static func elevationImage(_ grid: [Float], cols: Int, rows: Int) -> UIImage? {
        guard cols > 0, rows > 0, grid.count == cols * rows else { return nil }
        let maxH = grid.max() ?? 0
        guard maxH > 0 else { return nil }

        let pixels = UnsafeMutablePointer<UInt8>.allocate(capacity: cols * rows * 4)
        defer { pixels.deallocate() }
        for gz in 0 ..< rows {
            for gx in 0 ..< cols {
                let h = grid[gz * cols + gx]
                // Row (rows-1-gz): +z' points up the screen, matching the
                // boundary overlay's flip.
                let o = ((rows - 1 - gz) * cols + gx) * 4
                guard h > 0 else {
                    pixels[o] = 24; pixels[o + 1] = 28; pixels[o + 2] = 24; pixels[o + 3] = 255
                    continue
                }
                let t = min(1.0, Double(h) / Double(maxH))
                let (r, g, b) = elevationRamp(t)
                pixels[o] = r; pixels[o + 1] = g; pixels[o + 2] = b; pixels[o + 3] = 255
            }
        }

        guard let provider = CGDataProvider(data: Data(bytes: pixels, count: cols * rows * 4) as CFData),
              let cg = CGImage(width: cols, height: rows, bitsPerComponent: 8, bitsPerPixel: 32,
                               bytesPerRow: cols * 4, space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: true,
                               intent: .defaultIntent)
        else { return nil }
        return UIImage(cgImage: cg)
    }
}
