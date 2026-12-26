import SwiftData
import SwiftUI

/// Re-view a saved scan: its 3D mesh / 2D elevation map, measured area,
/// grid resolution, and ground orientation — plus the "Make Zone" action
/// that turns the scan into a usable garden area.
///
/// Saved scans used to be write-only: the heightmap and hull were persisted
/// and CloudKit-synced, but the only renderer (`ScanGeometryPreview` /
/// `ScanMeshPreview`) lived inside the live capture flow, so a saved scan
/// could never be seen again. The mesh is derived data and is rebuilt here
/// on demand via `Scan.buildMesh()`.
struct ScanDetailView: View {
    let scan: Scan
    let garden: Garden
    /// Built once at init: decoding the geometry blob and triangulating
    /// up to 150k cells on every body re-render would jank the view.
    private let mesh: ScanMesh?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var mode: Mode = .mesh3D
    @State private var showDeleteConfirm = false
    @State private var zoneMessage: String?
    @State private var showingBoundaryEditor = false

    // G-2: mesh height grows with Dynamic Type instead of clipping.
    @ScaledMetric(relativeTo: .body) private var meshHeight: CGFloat = 240

    enum Mode: String, CaseIterable, Identifiable {
        case mesh3D = "3D mesh"
        case map2D = "2D map"
        var id: String { rawValue }
    }

    init(scan: Scan, garden: Garden) {
        self.scan = scan
        self.garden = garden
        self.mesh = scan.buildMesh()
    }

    private var heightmap: [Float]? { scan.heightmap }
    private var boundary: [[Double]]? { scan.boundary }
    private var gridCols: Int {
        scan.gridCols ?? CloudKitGeometry.legacySquareEdge(heightmap?.count ?? 0)
    }

    private var gridRows: Int {
        scan.gridRows ?? CloudKitGeometry.legacySquareEdge(heightmap?.count ?? 0)
    }

    private var hasGeometry: Bool {
        (heightmap?.isEmpty == false) && (boundary?.count ?? 0) >= 2
            && gridCols >= 2 && gridRows >= 2
    }

    /// Stricter than `hasGeometry`: a 2-vertex “boundary” renders but can
    /// never become a zone. Make Zone / Edit Boundary gate on this so the
    /// buttons aren't enabled only to fail with a generic message.
    private var canMakeZone: Bool {
        guard let boundary else { return false }
        return ScanZoneFactory.isValidBoundary(boundary)
    }

    var body: some View {
        List {
            Section("Scan") {
                LabeledContent("Captured", value: scan.capturedDate.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("Processed", value: scan.processed ? "Yes" : "No")
                if let area = scan.boundaryArea {
                    LabeledContent("Boundary area", value: (garden.profile?.units ?? .metric).areaString(area))
                }
                if gridCols >= 2, gridRows >= 2, let cell = scan.gridCellSize {
                    LabeledContent(
                        "Grid",
                        value: "\(gridCols)×\(gridRows) · ~\(String(format: "%.1f", cell * 100)) cm cells"
                    )
                } else if gridCols >= 2 {
                    LabeledContent("Grid", value: "\(gridCols)×\(gridRows) (legacy square grid)")
                }
                if let orientation = scan.groundOrientation {
                    LabeledContent("Ground tilt", value: String(format: "%.1f°", orientation.tiltDegrees))
                    if let cardinal = orientation.aspectCardinal, let aspect = orientation.aspectDegrees {
                        LabeledContent(
                            "Slope faces",
                            value: "\(cardinal) (\(String(format: "%.0f°", aspect)) from north)"
                        )
                    } else if !orientation.hasNorthReference {
                        Text("No compass alignment — this scan was not north-aligned.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if hasGeometry, let heightmap, let boundary {
                Section("Scanned ground") {
                    Picker("View", selection: $mode) {
                        ForEach(Mode.allCases) { m in
                            Text(m.rawValue).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    switch mode {
                    case .mesh3D:
                        if let mesh {
                            ScanMeshPreview(mesh: mesh)
                                .frame(height: meshHeight)
                                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                        } else {
                            Text("No 3D mesh for this scan — no scanned cell rose above the ground plane.")
                                .foregroundStyle(.secondary)
                        }
                    case .map2D:
                        ScanGeometryPreview(
                            boundary: boundary,
                            heightmap: heightmap,
                            gridCols: gridCols,
                            gridRows: gridRows
                        )
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    }
                }
            } else {
                Section {
                    Text("This scan has no saved geometry to display.")
                        .foregroundStyle(.secondary)
                }
            }

            Section("Garden area") {
                if ScanZoneFactory.zoneExists(for: scan, in: garden) {
                    Label("Already a zone in this garden", systemImage: "checkmark.circle")
                        .foregroundStyle(.secondary)
                } else {
                    Button {
                        if ScanZoneFactory.createZone(from: scan, in: garden, context: modelContext) {
                            zoneMessage = "Zone created — find it in the Layout tab."
                        } else {
                            zoneMessage = "Could not create a zone from this scan."
                        }
                    } label: {
                        Label("Make Zone from This Scan", systemImage: "square.grid.2x2")
                    }
                    .disabled(!canMakeZone)
                    Button {
                        showingBoundaryEditor = true
                    } label: {
                        Label("Edit Boundary & Make Zone", systemImage: "pencil.ruler")
                    }
                    .disabled(!canMakeZone)
                    Text(
                        "Creates an editable zone from the scan boundary, sized in real meters. Edit first to trim stray corners before converting."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                if let zoneMessage {
                    Text(zoneMessage).font(.caption).foregroundStyle(.secondary)
                }
            }

            if hasGeometry {
                Section("Quality") {
                    if let boundary {
                        LabeledContent("Boundary vertices", value: "\(boundary.count)")
                    }
                    if let heightmap {
                        LabeledContent("Height samples", value: "\(heightmap.count)")
                    }
                    if let mesh {
                        LabeledContent("Mesh", value: "\(mesh.triangleCount) triangles")
                    } else {
                        Text("No 3D mesh — the scanned surface was flat or too sparse.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                Button("Delete Scan", role: .destructive) { showDeleteConfirm = true }
            }
        }
        .navigationTitle("Saved Scan")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingBoundaryEditor, onDismiss: {
            if ScanZoneFactory.zoneExists(for: scan, in: garden) {
                zoneMessage = "Zone created — find it in the Layout tab."
            }
        }) {
            ScanBoundaryEditorView(scan: scan, garden: garden)
        }
        .confirmationDialog("Delete this scan?", isPresented: $showDeleteConfirm) {
            Button("Delete", role: .destructive) {
                modelContext.delete(scan)
                try? modelContext.save()
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Zones created from this scan are kept.")
        }
    }
}
