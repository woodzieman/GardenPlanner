import SwiftUI

// MARK: - Scanned ground card (3D mesh / 2D map toggle)

/// "Scanned ground" card for a processed scan: the 3D surface mesh at the
/// user-selected detail (rotatable, pinch-zoomable) or the 2D elevation heat
/// grid with the convex-hull boundary, plus a resolution readout — the grid
/// size, the EFFECTIVE cell size (a too-fine selection is auto-coarsened to
/// fit the sync budget), and the triangle count.
struct ScannedGroundCard: View {
    let map: GardenMap
    @State private var mode: Mode = .mesh3D

    // G-2: mesh height grows with Dynamic Type instead of clipping.
    @ScaledMetric(relativeTo: .body) private var meshHeight: CGFloat = 220

    enum Mode: String, CaseIterable, Identifiable {
        case mesh3D = "3D mesh"
        case map2D = "2D map"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Scanned ground", systemImage: "square.dashed")
                .font(.subheadline.weight(.semibold))

            Picker("View", selection: $mode) {
                ForEach(Mode.allCases) { m in
                    Text(m.rawValue).tag(m)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            switch mode {
            case .mesh3D:
                if let mesh = map.mesh {
                    ScanMeshPreview(mesh: mesh)
                        .frame(height: meshHeight)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    Text("No 3D mesh for this scan — no scanned cell rose above the ground plane.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 90, alignment: .center)
                }
            case .map2D:
                ScanGeometryPreview(
                    boundary: map.boundary,
                    heightmap: map.heightmap,
                    gridCols: map.gridCols,
                    gridRows: map.gridRows
                )
            }

            Text(resolutionSummary)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .background(Color.gray.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Scanned ground"))
        .accessibilityValue(Text(resolutionSummary))
    }

    /// "Grid 240×212 · ~2.6 cm cells · 51k triangles" — the detail actually
    /// achieved for this scan.
    private var resolutionSummary: String {
        var parts: [String] = []
        if map.gridCols > 0, map.gridRows > 0 {
            parts.append("Grid \(map.gridCols)×\(map.gridRows)")
        }
        if map.cellSize > 0 {
            parts.append(String(format: "~%.1f cm cells", map.cellSize * 100))
        }
        if let mesh = map.mesh {
            let tris = mesh.triangleCount
            let formatted = tris >= 1000
                ? String(format: "%.0fk", Double(tris) / 1000)
                : "\(tris)"
            parts.append("\(formatted) triangles")
        }
        return parts.isEmpty ? "Scan geometry." : parts.joined(separator: " · ")
    }
}

