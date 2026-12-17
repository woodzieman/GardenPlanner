import Foundation
import SwiftUI
import UIKit
import PDFKit
import UniformTypeIdentifiers

/// Exports a `Garden` as a labeled, color-coded top-down map (PDF + PNG) that can be
/// shared through the system share sheet.
///
/// Additive only — renders through SwiftUI `ImageRenderer` and writes a bitmap PDF /
/// PNG to a temp file. No `project.pbxproj` changes required.
enum GardenMapExporter {

    /// Output format for the exported map.
    enum Format: String {
        case pdf
        case png

        /// File extension used when writing to disk.
        var fileExtension: String { self == .pdf ? "pdf" : "png" }
    }

    /// Default export page: US Letter at 72 DPI (612 × 792 points).
    static let letterPage = CGSize(width: 612, height: 792)

    // MARK: - Data

    /// The raw file bytes (PDF or PNG) for the garden, or `nil` if rendering fails.
    @MainActor static func data(for garden: Garden, format: Format, page: CGSize = letterPage) -> Data? {
        guard let image = renderImage(for: garden, pageSize: page) else { return nil }
        return format == .pdf ? (pdfData(for: image) ?? Data()) : (image.pngData() ?? Data())
    }

    // MARK: - Temp files

    /// A fresh, unique path under the temp directory for the given format.
    static func tempFileURL(format: Format) -> URL {
        let name = String(format: "Garden-Map-%@.%@", UUID().uuidString, format.fileExtension)
        return URL.temporaryDirectory.appendingPathComponent(name)
    }

    // MARK: - Rendering

    /// Render the garden-map page to a `UIImage` (point size == `pageSize`,
    /// pixels at 3× for crisp text when exported).
    @MainActor static func renderImage(for garden: Garden, pageSize: CGSize) -> UIImage? {
        let renderer = ImageRenderer(content: GardenMapContent(garden: garden, pageSize: pageSize))
        renderer.scale = 3.0
        return renderer.uiImage
    }

    /// Wrap a raster image in a Letter-sized PDF page. The image's point size (already
    /// `pageSize`) becomes the page size, while its pixels stay at 3×.
    static func pdfData(for image: UIImage) -> Data? {
        let bounds = CGRect(origin: .zero, size: image.size)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds)
        return renderer.pdfData { context in
            image.draw(in: bounds)
        }
    }
}

// MARK: - Exported page view

/// A full Letter-sized page rendering a garden's zones (color-coded by surface type)
/// and planted crops, with a legend and summary. Consumed by `GardenMapExporter`.
struct GardenMapContent: View {
    let garden: Garden
    let pageSize: CGSize

    // Layout budget (points) on the page.
    private let headerHeight: CGFloat = 92
    private let legendHeight: CGFloat = 150
    private let footerHeight: CGFloat = 40
    private let sectionSpacing: CGFloat = 10
    private let pagePadding: CGFloat = 28

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    var body: some View {
        GeometryReader { geo in
            let contentW = geo.size.width - 2 * pagePadding
            let mapH = max(220, geo.size.height
                - headerHeight - legendHeight - footerHeight
                - 2 * pagePadding - sectionSpacing * 3)

            VStack(alignment: .leading, spacing: sectionSpacing) {
                header.frame(height: headerHeight)
                mapCanvas(width: contentW, height: mapH)
                legend.frame(height: legendHeight)
                footer.frame(height: footerHeight)
            }
            .padding(pagePadding)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            .background(Color.white)
        }
        .frame(width: pageSize.width, height: pageSize.height)
    }

    // MARK: - Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(garden.name.isEmpty ? "Untitled Garden" : garden.name)
                .font(.system(size: 26, weight: .bold))
            if !garden.details.isEmpty {
                Text(garden.details).font(.system(size: 15))
                    .foregroundStyle(.secondary)
            }
            Text("Generated \(Date(), formatter: Self.dateFormatter))")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
    }

    private var footer: some View {
        HStack {
            Text("Zones: \(garden.surfaceZones?.count ?? 0)")
            Text("· Plants: \(garden.plantCount)")
            Text("· Area: \((garden.profile?.units ?? .metric).areaString(garden.totalArea))")
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Legend").font(.system(size: 16, weight: .semibold))
            ForEach(SurfaceZoneType.allCases, id: \.self) { type in
                HStack(spacing: 6) {
                    Rectangle()
                        .fill(Color(hexString: type.colorHex))
                        .frame(width: 14, height: 10)
                    Text(type.rawValue).font(.system(size: 11))
                }
            }
        }
    }

    // MARK: - Map

    private func mapCanvas(width: CGFloat, height: CGFloat) -> some View {
        // World-space bounding box of all zones + plants.
        let inf = Double.greatestFiniteMagnitude
        var minX = CGFloat(inf)
        var maxX = CGFloat(-inf)
        var minY = CGFloat(inf)
        var maxY = CGFloat(-inf)

        for zone in (garden.surfaceZones ?? []) {
            for p in zone.polygonPoints where p.count >= 2 {
                minX = min(minX, CGFloat(p[0])); maxX = max(maxX, CGFloat(p[0]))
                minY = min(minY, CGFloat(p[1])); maxY = max(maxY, CGFloat(p[1]))
            }
        }
        for plant in (garden.plantInstances ?? []) {
            if let x = plant.x, let y = plant.y {
                minX = min(minX, CGFloat(x)); maxX = max(maxX, CGFloat(x))
                minY = min(minY, CGFloat(y)); maxY = max(maxY, CGFloat(y))
            }
        }

        let contentW = max(maxX - minX, 1.0)
        let contentH = max(maxY - minY, 1.0)
        let pad: CGFloat = 8
        let scale = min((width - 2 * pad) / contentW, (height - 2 * pad) / contentH)

        // Map a world (x, y) to canvas coordinates (Y flipped, scaled to fit).
        func world(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: pad + CGFloat(x - Double(minX)) * scale,
                    y: height - pad - CGFloat(y - Double(minY)) * scale)
        }

        return Canvas { context, _ in
            // Zones: filled + stroked polygons, named at their centroid.
            for zone in (garden.surfaceZones ?? []) where zone.polygonPoints.count >= 3 {
                var path = Path()
                for (i, p) in zone.polygonPoints.enumerated() where p.count >= 2 {
                    let pt = world(p[0], p[1])
                    if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                }
                path.closeSubpath()

                let color = Color(hexString: zone.surfaceType.colorHex)
                context.fill(path, with: .color(color.opacity(0.35)))
                context.stroke(path, with: .color(color), lineWidth: 1.5)

                if let name = zone.name, let c = centroid(zone.polygonPoints) {
                    context.draw(Text(name).font(.system(size: 7, weight: .medium)),
                                 at: world(c.0, c.1))
                }
            }

            // Plants: colored dot (orange when the placement has a light/wetness warning)
            // with the variety name beside it.
            for plant in (garden.plantInstances ?? []) {
                guard let x = plant.x, let y = plant.y else { continue }
                let p = world(x, y)
                context.fill(Path(ellipseIn: CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)),
                             with: .color(plant.isWarning ? .orange : .primary))
                if let name = plant.variety?.name {
                    context.draw(Text(name).font(.system(size: 6)),
                                 at: CGPoint(x: p.x + 4, y: p.y - 2))
                }
            }
        }
        .frame(width: width, height: height)
        .background(Color(hexString: "#EDE7D6").opacity(0.45))
        .overlay(Rectangle().stroke(Color.gray.opacity(0.4), lineWidth: 1))
    }

    /// Centroid of a set of points (for placing a zone's name).
    private func centroid(_ pts: [[Double]]) -> (Double, Double)? {
        let valid = pts.filter { $0.count >= 2 }
        guard !valid.isEmpty else { return nil }
        let sx = valid.reduce(0.0) { $0 + $1[0] }
        let sy = valid.reduce(0.0) { $0 + $1[1] }
        return (sx / Double(valid.count), sy / Double(valid.count))
    }
}

// MARK: - Lightweight map thumbnail (G-6, GUI audit 2026-12-17)

/// Compact zones + plant-dot preview for the top of the Layout tab. Shares the
/// world-space bounding-box mapping with the exporter's `mapCanvas`, but drops
/// labels/names so it stays legible at thumbnail height.
struct GardenMapThumbnail: View {
    let garden: Garden

    var body: some View {
        Canvas { context, size in
            let zones = garden.surfaceZones ?? []
            let plants = garden.plantInstances ?? []

            // World-space bounding box of all zones + plants.
            let inf = Double.greatestFiniteMagnitude
            var minX = CGFloat(inf), maxX = CGFloat(-inf)
            var minY = CGFloat(inf), maxY = CGFloat(-inf)
            for zone in zones {
                for p in zone.polygonPoints where p.count >= 2 {
                    minX = min(minX, CGFloat(p[0])); maxX = max(maxX, CGFloat(p[0]))
                    minY = min(minY, CGFloat(p[1])); maxY = max(maxY, CGFloat(p[1]))
                }
            }
            for plant in plants {
                if let x = plant.x, let y = plant.y {
                    minX = min(minX, CGFloat(x)); maxX = max(maxX, CGFloat(x))
                    minY = min(minY, CGFloat(y)); maxY = max(maxY, CGFloat(y))
                }
            }
            guard minX < maxX, minY < maxY else {
                context.draw(Text("No mapped geometry yet — draw a zone to see it here.")
                    .font(.caption).foregroundStyle(.secondary),
                    at: CGPoint(x: size.width / 2, y: size.height / 2))
                return
            }

            let pad: CGFloat = 6
            let scale = min((size.width - 2 * pad) / max(maxX - minX, 1),
                            (size.height - 2 * pad) / max(maxY - minY, 1))
            func world(_ x: Double, _ y: Double) -> CGPoint {
                CGPoint(x: pad + CGFloat(x - Double(minX)) * scale,
                        y: size.height - pad - CGFloat(y - Double(minY)) * scale)
            }

            // Zones: filled + stroked polygons.
            for zone in zones where zone.polygonPoints.count >= 3 {
                var path = Path()
                for (i, p) in zone.polygonPoints.enumerated() where p.count >= 2 {
                    let pt = world(p[0], p[1])
                    if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                }
                path.closeSubpath()
                let color = Color(hexString: zone.surfaceType.colorHex)
                context.fill(path, with: .color(color.opacity(0.35)))
                context.stroke(path, with: .color(color), lineWidth: 1.5)
            }

            // Plants: dots — warnings get a bigger dot AND a ring, so the
            // signal is shape + color, not color alone (G-4).
            for plant in plants {
                guard let x = plant.x, let y = plant.y else { continue }
                let p = world(x, y)
                let r: CGFloat = plant.isWarning ? 4.5 : 3
                context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)),
                             with: .color(plant.isWarning ? Color.gardenWarning : .primary))
                if plant.isWarning {
                    context.stroke(Path(ellipseIn: CGRect(x: p.x - r - 2, y: p.y - r - 2,
                                                          width: 2 * r + 4, height: 2 * r + 4)),
                                   with: .color(Color.gardenWarning), lineWidth: 1)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .background(Color(hexString: "#EDE7D6").opacity(0.45))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.gray.opacity(0.4), lineWidth: 1))
        .accessibilityElement()
        .accessibilityLabel("Garden map preview")
        .accessibilityValue("\(garden.surfaceZones?.count ?? 0) zones, \(garden.plantCount) plants placed")
    }
}
