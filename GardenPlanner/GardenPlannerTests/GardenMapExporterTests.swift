@testable import GardenPlanner
import SwiftData
import SwiftUI
import XCTest

/// Coverage for the two rendering paths that had none (audit B2 / N4 /
/// improvement 2): `GardenMapExporter` — the only service with zero tests —
/// and `ScanGeometryPreview.elevationImage`, whose own comment called it
/// "pure and testable" while nothing tested it.
///
/// Both draw through SwiftUI/UIImage, so these are smoke + invariant tests:
/// they assert the outputs exist, are well-formed, and behave at the edges,
/// rather than pixel-comparing a raster.
final class GardenMapExporterTests: XCTestCase {
    // MARK: Format

    func testFileExtensionsMatchTheFormat() {
        XCTAssertEqual(GardenMapExporter.Format.pdf.fileExtension, "pdf")
        XCTAssertEqual(GardenMapExporter.Format.png.fileExtension, "png")
    }

    func testFormatRawValuesRoundTrip() {
        for format in [GardenMapExporter.Format.pdf, .png] {
            XCTAssertEqual(GardenMapExporter.Format(rawValue: format.rawValue), format)
        }
    }

    // MARK: Temp files

    func testTempFileURLUsesTheFormatExtension() {
        XCTAssertTrue(GardenMapExporter.tempFileURL(format: .pdf).pathExtension == "pdf")
        XCTAssertTrue(GardenMapExporter.tempFileURL(format: .png).pathExtension == "png")
    }

    func testTempFileURLIsUniquePerCall() {
        // Two exports in one session must not collide — a shared path would
        // mean the second share sheet sends the first garden's file.
        let a = GardenMapExporter.tempFileURL(format: .pdf)
        let b = GardenMapExporter.tempFileURL(format: .pdf)
        XCTAssertNotEqual(a, b)
    }

    func testTempFileURLIsUnderTheTemporaryDirectory() {
        let url = GardenMapExporter.tempFileURL(format: .pdf)
        XCTAssertTrue(url.path.hasPrefix(URL.temporaryDirectory.path),
                      "export must not write into the app's own container: \(url.path)")
    }

    // MARK: Rendering smoke

    @MainActor
    func testRendersNonEmptyDataForASampledGarden() throws {
        let container = try XCTUnwrap(PreviewData.container())
        let context = ModelContext(container)
        let garden = try XCTUnwrap(PreviewData.firstGarden(in: container))
        _ = context // keeps the container alive for the render

        for format in [GardenMapExporter.Format.pdf, .png] {
            let data = GardenMapExporter.data(for: garden, format: format)
            XCTAssertNotNil(data, "\(format) export returned nil")
            XCTAssertGreaterThan(data?.count ?? 0, 100,
                                 "\(format) export is implausibly small")
        }
    }

    @MainActor
    func testPDFOutputHasPDFHeader() throws {
        let container = try XCTUnwrap(PreviewData.container())
        let garden = try XCTUnwrap(PreviewData.firstGarden(in: container))
        guard let data = GardenMapExporter.data(for: garden, format: .pdf) else {
            return XCTFail("pdf export returned nil")
        }
        // "%PDF" — a PNG silently returned for a .pdf request is exactly the
        // kind of bug a non-empty check would miss.
        XCTAssertEqual(data.prefix(4), Data("%PDF".utf8))
    }

    @MainActor
    func testPNGOutputHasPNGSignature() throws {
        let container = try XCTUnwrap(PreviewData.container())
        let garden = try XCTUnwrap(PreviewData.firstGarden(in: container))
        guard let data = GardenMapExporter.data(for: garden, format: .png) else {
            return XCTFail("png export returned nil")
        }
        let pngSignature: [UInt8] = [0x89, 0x50, 0x4E, 0x47]
        XCTAssertEqual(Array(data.prefix(4)), pngSignature)
    }

    @MainActor
    func testEmptyGardenStillRenders() throws {
        // A garden with no zones must not crash the share sheet — it renders
        // whatever it has.
        let container = try XCTUnwrap(PreviewData.container(seed: false))
        let context = ModelContext(container)
        let garden = Garden(name: "Empty")
        context.insert(garden)
        try context.save()

        let data = GardenMapExporter.data(for: garden, format: .pdf)
        XCTAssertNotNil(data)
    }
}

// MARK: - Elevation image

/// `ScanGeometryPreview.elevationImage` turns a heightmap into a heat-ramp
/// bitmap. It is pure (grid in, UIImage out) and therefore testable without a
/// device — which is why its absence was worth closing.
final class ElevationImageTests: XCTestCase {
    private func grid(_ cols: Int, _ rows: Int, _ fill: (Int, Int) -> Float) -> [Float] {
        (0 ..< rows).flatMap { y in (0 ..< cols).map { x in fill(x, y) } }
    }

    func testNilForDegenerateGrids() {
        XCTAssertNil(ScanGeometryPreview.elevationImage([], cols: 0, rows: 0),
                     "empty grid must not produce an image")
        XCTAssertNil(ScanGeometryPreview.elevationImage([], cols: 4, rows: 4),
                     "count != cols*rows must be rejected")
        XCTAssertNil(ScanGeometryPreview.elevationImage([1, 2, 3], cols: 2, rows: 2),
                     "ragged grid must be rejected")
        XCTAssertNil(ScanGeometryPreview.elevationImage([0, 0, 0, 0], cols: 2, rows: 2),
                     "all-zero heights give maxH == 0 and no ramp to draw")
    }

    func testProducesAnImageOfTheRequestedPointSize() {
        let cols = 8, rows = 6
        let heights = grid(cols, rows) { _, _ in 1.0 }
        let image = ScanGeometryPreview.elevationImage(heights, cols: cols, rows: rows)
        XCTAssertNotNil(image)
        // Rasterised at 3× for crispness (see the renderer), so the pixel size
        // is the point size scaled; what matters is that it is non-zero and
        // proportional rather than an exact multiple.
        let size = image?.size ?? .zero
        XCTAssertGreaterThan(size.width, 0)
        XCTAssertGreaterThan(size.height, 0)
        XCTAssertGreaterThan(size.width, size.height, "8×6 grid must be landscape")
    }

    /// The rendered ramp must progress green → amber → red with height.
    ///
    /// `elevationRamp` (ScanMesh.swift:314) is **piecewise**: t < 0.5 runs
    /// (46,125,50) green → (249,168,37) amber, t ≥ 0.5 runs amber → (198,40,40)
    /// red. Red therefore *rises* to the midpoint and then falls, so no single
    /// channel is monotonic across the whole range — an earlier version of this
    /// test asserted monotonicity on red-minus-blue and failed on the ramp's
    /// own amber peak, which is the intended design, not a defect.
    ///
    /// Two earlier failures were also unrelated to the ramp: a 10×1 grid given
    /// 2 samples (nil-guard), then a 2×1 grid sampled at `w - w/8`, which reads
    /// past the buffer and reports (0,0,0) as though the ramp had gone black.
    func testHeatRampRunsGreenToAmberToRed() throws {
        let cols = 64, rows = 8
        // Gradient along x, identical on every row. Values stay strictly > 0 so
        // every cell goes through the ramp — h == 0 is painted as "no data"
        // (24,28,24) and would never be a ramp sample.
        let heights: [Float] = (0 ..< rows).flatMap { _ in
            (0 ..< cols).map { Float($0 + 1) / Float(cols) }
        }
        XCTAssertEqual(heights.count, cols * rows)

        guard let image = ScanGeometryPreview.elevationImage(heights, cols: cols, rows: rows) else {
            return XCTFail("no image for a valid grid")
        }

        // The bitmap is exactly cols × rows pixels at scale 1, so sample inside it.
        let w = cols, h = rows
        guard let cg = image.cgImage,
              let ctx = CGContext(data: nil, width: w, height: h,
                                  bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return XCTFail("could not rasterise") }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let buf = ctx.data else { return XCTFail("no bitmap") }
        let px = buf.bindMemory(to: UInt8.self, capacity: w * h * 4)

        func warmth(_ x: Int, _ y: Int) -> Int {
            let i = (y * w + x) * 4
            return Int(px[i]) - Int(px[i + 2]) // red minus blue
        }

        let y = h / 2
        func rgb(_ x: Int) -> (Int, Int, Int) {
            let i = (y * w + x) * 4
            return (Int(px[i]), Int(px[i + 1]), Int(px[i + 2]))
        }

        // heights[i] = (i+1)/64 and maxH = 1.0, so column i is t = (i+1)/64:
        // col 0 ≈ 0.016 (low), col 31 = 0.5 (midpoint), col 63 = 1.0 (high).
        let low = rgb(0), mid = rgb(cols / 2), high = rgb(cols - 1)

        // Low end is green-dominant.
        XCTAssertGreaterThan(low.1, low.0, "low elevations should read green, got \(low)")
        // Midpoint is the amber peak — red dominant and the brightest red.
        XCTAssertGreaterThan(mid.0, mid.1, "midpoint should read amber, got \(mid)")
        // High end is red-dominant.
        XCTAssertGreaterThan(high.0, high.1, "high elevations should read red, got \(high)")

        // Red rises to the midpoint, then falls away from it — the piecewise
        // shape, asserted as the shape it is.
        XCTAssertGreaterThan(mid.0, low.0, "red must rise from low to mid")
        XCTAssertGreaterThan(mid.0, high.0, "red must peak at the amber midpoint")

        // Red channel climbs monotonically up to the peak.
        //
        // Exclusive of `cols/2`: column i carries t = (i+1)/64, so column 31 is
        // exactly t = 0.5 (the amber peak, red = 249) and column 32 is already
        // past it (red ≈ 247). Including 32 asserted a rise through the peak and
        // failed on the ramp's own turning point.
        let firstHalf = (0 ..< (cols / 2)).map { rgb($0).0 }
        XCTAssertTrue(zip(firstHalf, firstHalf.dropFirst()).allSatisfy { $0 <= $1 },
                      "red should rise monotonically up to the midpoint")

        // …and the ramp genuinely varies, so a flat fill can't pass.
        // (Tuples aren't `Equatable`, so compare as strings — the same trap
        // that caught `testDocumentedFrostTableMatchesTheFormula`.)
        func describe(_ c: (Int, Int, Int)) -> String { "\(c.0),\(c.1),\(c.2)" }
        XCTAssertNotEqual(describe(low), describe(high),
                          "ramp produced no variation across the height range")
        _ = warmth // retained for the pixel-index helper above
    }

    func testUniformGridStillProducesAnImage() {
        // maxH > 0 with every cell equal is a valid (if flat) scan.
        let heights = grid(4, 4) { _, _ in 2.5 }
        XCTAssertNotNil(ScanGeometryPreview.elevationImage(heights, cols: 4, rows: 4))
    }
}
