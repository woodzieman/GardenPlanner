import SwiftUI
import SwiftData
import ARKit
import RealityKit
import UIKit
import CoreLocation

/// Scan capture UI for LiDAR mapping.
/// Camera preview is a placeholder (see HANDOFF); the capture pipeline
/// (`LiDARScanner`) is real, and completed scans are saved to the garden
/// together with the ground's orientation (tilt + compass aspect when the
/// session was north-aligned) and an estimated sun-exposure index for
/// shade planning.

struct ScanCaptureView: View {
    /// @Observable scanner held as @State (audit §4.2/§8.1 migration).
    @State private var scanner = LiDARScanner()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var hasSavedScan = false
    @State private var saveMessage: String?
    /// True when `saveMessage` describes a failed persist (rendered red).
    /// TestFlight report 2026-12-17: a scan save that silently failed used to
    /// report success — same class of bug as the garden-save one.
    @State private var saveMessageIsError = false
    @State private var shadeProfile: ShadeProfile? = nil
    @State private var scanTarget: Garden? = nil
    @State private var batterySaver = false
    @Environment(\.scenePhase) private var scenePhase

    /// Live AR camera preview used as the LiDAR viewfinder.
    @State private var arView = ARView(frame: CGRect(x: 0, y: 0, width: 0, height: 0))

    /// The garden this scan should be saved to (passed by LayoutEditorView).
    /// Falls back to the oldest garden when nil (audit §4.9).
    var garden: Garden? = nil

    init(garden: Garden? = nil) {
        self.garden = garden
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                // Live AR camera preview — the viewfinder for the LiDAR walk.
                ARViewRepresentable(arView: arView)
                    .frame(height: 280)
                    .cornerRadius(12)
                    .overlay(alignment: .bottomLeading) {
                        if batterySaver {
                            Label("Battery saver", systemImage: "battery.25percent")
                                .font(.caption2)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.ultraThinMaterial, in: Capsule())
                        }
                    }
                    // §8.3 (code side): the ARView preview is a live camera
                    // surface — opaque to VoiceOver. Expose the capture state
                    // as one accessibility element (the battery-saver badge is
                    // folded into the summary since children are ignored).
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Garden scan camera preview"))
                    .accessibilityValue(previewAccessibilityValue)
                    .accessibilityHint(Text("Use the buttons below to start, stop, or resume scanning."))

                // Status
                statusLabel

                // Audit §A4 recovery path: camera access denied/restricted —
                // send the user where they can fix it instead of a dead end.
                if scanner.cameraPermissionDenied {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Label("Open Settings", systemImage: "gearshape")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel("Open Settings to allow camera access")
                }

                if let orientation = scanner.groundOrientation {
                    orientationCard(orientation)
                }

                // Scan geometry renderer (audit §A6): the boundary + heightmap
                // used to be computed, persisted, and CloudKit-synced without
                // any view ever displaying them; this is where they surface.
                // 2026-12-17 (mesh detail): the processed scan now also
                // carries a 3D surface mesh at the selected detail — the card
                // toggles between the mesh and the 2D heat grid.
                if let map = scanner.processedMap {
                    ScannedGroundCard(map: map)
                }

                if let message = saveMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(saveMessageIsError ? .red : .green)
                        .multilineTextAlignment(.center)
                    // A failed save leaves the processed map on screen —
                    // retry it instead of forcing a whole new walk.
                    if scanner.status == .ready, saveMessageIsError {
                        Button("Save again") { saveScan() }
                            .font(.caption.weight(.semibold))
                    }
                }

                Spacer()

                // Mesh detail selection (2026-12-17): the grid cell size the
                // scan is bucketed at — 10 cm (fast) … 1 cm (maximum relief).
                // Locked once a scan is running (it's read at startCapture and
                // processToMap); selections that would exceed the sync budget
                // are auto-coarsened and the effective value shows on the
                // scanned-ground card.
                VStack(alignment: .leading, spacing: 4) {
                    Text("Mesh detail")
                        .font(.caption.weight(.medium))
                    Picker("Mesh detail", selection: $scanner.selectedDetail) {
                        ForEach(ScanDetail.allCases) { detail in
                            Text(detail.label).tag(detail)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .disabled(scanIsBusy)
                    Text(scanner.selectedDetail.hint)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                // Battery saver: a lower capture rate is the biggest single
                // drain reduction (sensor work scales with frame rate).
                Toggle(isOn: $batterySaver) {
                    Label("Battery saver (slower capture, less drain)", systemImage: "battery.25percent")
                }
                .font(.caption)
                .onChange(of: batterySaver) { _, on in
                    Task { scanner.setBatterySaver(on) }
                }

                if scanner.status == .capturing {
                    Text("Tip: lower screen brightness to save more battery.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                // Action buttons
                HStack(spacing: 20) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Cancel")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.gray)
                            .foregroundColor(.white)
                            .cornerRadius(10)
                    }
                    .accessibilityLabel("Cancel scan and close")

                    Button {
                        switch scanner.status {
                        case .capturing:
                            Task { await scanner.stopCapture() }
                        case .paused:
                            Task { scanner.resumeFromBackground() }
                        case .idle, .error:
                            Task { await scanner.startCapture(with: arView.session) }
                        case .ready:
                            // Scan again without dismissing: clear the
                            // previous result first (saveScan is guarded by
                            // hasSavedScan, so it must reset before the next
                            // .ready fires).
                            hasSavedScan = false
                            saveMessage = nil
                            saveMessageIsError = false
                            shadeProfile = nil
                            scanner.processedMap = nil
                            scanner.groundOrientation = nil
                            scanner.progress = 0
                            Task { await scanner.startCapture(with: arView.session) }
                        case .processing, .pointCloudFull:
                            // Nothing to do yet
                            return
                        }
                    } label: {
                        Text(scanButtonTitle)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(scanner.status == .capturing ? Color.red : Color.blue)
                            .foregroundColor(.white)
                            .cornerRadius(10)
                    }
                    .accessibilityLabel(scanButtonTitle)
                    .disabled(scanner.status == .processing || scanner.status == .pointCloudFull)
                }
            }
            .padding()
            .navigationTitle("LiDAR Scan")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: scanner.status) { _, newValue in
                if case .ready = newValue, !hasSavedScan {
                    saveScan()
                    Task { await computeShadeProfile() }
                }
            }
            .onChange(of: scenePhase) { _, phase in
                // ARKit is foreground-only: pause when the app backgrounds,
                // resume (without resetting tracking) when it returns —
                // otherwise a mid-scan app switch silently loses the rest
                // of the scan.
                switch phase {
                case .background:
                    Task { scanner.pauseForBackground() }
                case .active:
                    Task { scanner.resumeFromBackground() }
                default:
                    break
                }
            }
            .onDisappear {
                // Leaving the sheet stops the sensor session.
                Task { scanner.cancelCapture() }
            }
        }
    }

    /// Persist the processed scan (boundary + heightmap + orientation) to the
    /// target garden.
    private func saveScan() {
        guard let map = scanner.processedMap else { return }

        // Save into the garden the scan was started from; never insert an
        // orphan Scan that would be invisible in the UI (audit §4.9).
        let fallback = try? modelContext.fetch(FetchDescriptor<Garden>(
            sortBy: [SortDescriptor(\Garden.createdDate)]
        )).first
        let target = garden ?? fallback

        guard let target else {
            saveMessage = "No garden to save to — create a garden first, then scan again."
            return
        }

        let scan: Scan
        do {
            // Encoding is throwing now (audit §A7): a geometry blob that
            // failed to encode must not masquerade as a saved scan.
            scan = try Scan(
                capturedDate: Date(),
                heightmapData: map.heightmap,
                boundary: map.boundary,
                gridCols: map.gridCols,
                gridRows: map.gridRows,
                cellSize: map.cellSize,
                orientation: map.orientation,
                processed: true
            )
        } catch {
            saveMessageIsError = true
            saveMessage = "Scan geometry could not be encoded: \(error.localizedDescription)"
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            return
        }
        // Remember the pre-scan state so a failed save can be rolled back exactly.
        let previousScans = target.scans
        let previousScanDate = target.lastScanDate
        target.scans = (target.scans ?? []) + [scan]
        target.lastScanDate = scan.capturedDate
        scanTarget = target

        do {
            try modelContext.save()
            // GUI #6: tactile success confirmation when the scan lands.
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            hasSavedScan = true
            saveMessageIsError = false
            saveMessage = "Scan saved to \(target.name) (\((target.profile?.units ?? .metric).areaString(map.approximateArea))). Edit it in the Layout tab."
        } catch {
            // A scan that never reached the store must not claim success.
            target.scans = previousScans
            target.lastScanDate = previousScanDate
            modelContext.delete(scan)
            hasSavedScan = false
            saveMessageIsError = true
            saveMessage = "Scan could not be saved: \(error.localizedDescription)"
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }

    /// Shade characteristics for the scanned ground: resolve the garden's
    /// latitude from the profile location via the shared geocode helper (same
    /// single-source-of-truth CLGeocoder + 19-city table as WeatherView; falls
    /// back to the Kansas default), then run the sun-exposure model over the
    /// scan's orientation. Only meaningful when the scan was north-aligned;
    /// otherwise the compass aspect is unknown and the card shows tilt only.
    @MainActor
    private func computeShadeProfile() async {
        guard let orientation = scanner.groundOrientation, orientation.hasNorthReference else { return }
        var latitude = SunGeometry.defaultLatitude
        if let location = scanTarget?.profile?.location, !location.isEmpty,
           let coordinate = await WeatherService.geocode(location) {
            latitude = coordinate.0
        }
        shadeProfile = ShadeProfile.profile(orientation: orientation, latitude: latitude)
    }

    /// Ground orientation & shade characteristics card, shown once a scan has
    /// been processed.
    @ViewBuilder
    private func orientationCard(_ orientation: GroundOrientation) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Ground orientation", systemImage: "compass.drawing")
                .font(.subheadline.weight(.semibold))

            if orientation.isFlat {
                Text("Flat ground — no slope aspect")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text(String(format: "Slope: %.0f° tilt", orientation.tiltDegrees))
                    .font(.caption)
                if let cardinal = orientation.aspectCardinal, let aspect = orientation.aspectDegrees {
                    Text(String(format: "Slope faces %@ (%.0f° from true north)", cardinal, aspect))
                        .font(.caption)
                } else if orientation.hasNorthReference {
                    Text("Downhill direction indeterminate — tilt only")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Direction unknown — this scan wasn't compass-aligned (LiDAR devices align to true north; location access must be allowed)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            if let shade = shadeProfile {
                Divider()
                Text("Estimated sunlight: \(Int(shade.sunIndex.rounded()))/100 — \(shade.label)")
                    .font(.caption)
                Text(shade.summary)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Text("Estimate covers slope & aspect only — trees, fences, and buildings aren't detected.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.gray.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }

    /// True while a capture/processing session owns the scan — the detail
    /// selection is locked then (it's read at start and at processToMap).
    private var scanIsBusy: Bool {
        switch scanner.status {
        case .capturing, .paused, .processing, .pointCloudFull: return true
        default: return false
        }
    }

    private var scanButtonTitle: String {
        switch scanner.status {
        case .capturing: return String(localized: "Stop Scan")
        case .paused: return String(localized: "Resume Scan")
        case .ready: return String(localized: "Scan Again")
        default: return String(localized: "Start Scan")
        }
    }

    /// VoiceOver summary of the live capture state (audit §8.3). Mirrors the
    /// visible status label so a screen-reader user gets the same information
    /// from the preview itself.
    private var previewAccessibilityValue: Text {
        var summary: Text
        switch scanner.status {
        case .idle:
            summary = Text("Ready. No scan in progress.")
        case .capturing:
            summary = Text("Scanning. \(Int((scanner.progress * 100).rounded())) percent of the point cloud captured.")
        case .paused:
            summary = Text("Scan paused. Return to the app to continue.")
        case .pointCloudFull:
            summary = Text("Point cloud full. Finishing the scan.")
        case .processing:
            summary = Text("Processing the scan into a map.")
        case .ready:
            summary = Text("Scan complete. \(scanner.pointCloud.count) points captured.")
        case .error(let message):
            summary = Text("Scan error. \(message)")
        }
        if batterySaver {
            summary = summary + Text(" Battery saver on.")
        }
        return summary
    }

    @ViewBuilder
    private var statusLabel: some View {
        switch scanner.status {
        case .idle:
            Text("Tap Start to begin scanning your garden space")
                .font(.caption)
                .foregroundColor(.secondary)
        case .capturing:
            VStack(spacing: 4) {
                Text("📸 Scanning...")
                    .font(.headline)
                    .foregroundColor(.white)
                ProgressView(value: scanner.progress)
            }
        case .paused:
            VStack(spacing: 4) {
                Image(systemName: "pause.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.yellow)
                Text("Scan paused — return to the app to continue")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        case .pointCloudFull:
            Text("⚠️ Point cloud full — finishing scan")
                .font(.caption)
                .foregroundColor(.orange)
                .multilineTextAlignment(.center)
        case .processing:
            Text("🔍 Processing...")
                .font(.headline)
                .foregroundColor(.white)
        case .ready:
            Text("✅ Scan complete! \(scanner.pointCloud.count) points captured.")
                .font(.headline)
                .foregroundColor(.green)
        case .error(let message):
            Text("Error: \(message)")
                .font(.caption)
                .foregroundColor(.red)
                .multilineTextAlignment(.center)
        }
    }
}

/// SwiftUI bridge that hosts a live AR camera preview.
struct ARViewRepresentable: UIViewRepresentable {
    let arView: ARView

    func makeUIView(context: Context) -> ARView {
        // SwiftUI sizes this view to the representable's frame; the old
        // UIScreen.main-based initial rect was deprecated and wrong in
        // multi-scene contexts (audit §E5). Autoresizing keeps the ARView
        // matched to whatever layout gives it.
        arView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {}
}

// MARK: - Scanned ground card (3D mesh / 2D map toggle)

/// "Scanned ground" card for a processed scan: the 3D surface mesh at the
/// user-selected detail (rotatable, pinch-zoomable) or the 2D elevation heat
/// grid with the convex-hull boundary, plus a resolution readout — the grid
/// size, the EFFECTIVE cell size (a too-fine selection is auto-coarsened to
/// fit the sync budget), and the triangle count.
private struct ScannedGroundCard: View {
    let map: GardenMap
    @State private var mode: Mode = .mesh3D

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
                        .frame(height: 220)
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
               let ui = Self.elevationImage(heightmap, cols: gridCols, rows: gridRows) {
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
        .frame(height: 170)
        .background(Color.black.opacity(0.85))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Scanned ground map"))
        .accessibilityValue(Text("\(points.count) boundary vertices, \(heightmap.count) elevation samples"))
    }

    /// Height grid → heat-ramp UIImage (green → amber → red with elevation;
    /// cells at or below the ground plane stay dark). Pure and testable.
    static func elevationImage(_ grid: [Float], cols: Int, rows: Int) -> UIImage? {
        guard cols > 0, rows > 0, grid.count == cols * rows else { return nil }
        let maxH = grid.max() ?? 0
        guard maxH > 0 else { return nil }

        let pixels = UnsafeMutablePointer<UInt8>.allocate(capacity: cols * rows * 4)
        defer { pixels.deallocate() }
        for gz in 0..<rows {
            for gx in 0..<cols {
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

// G-9 (GUI audit 2026-12-17): seeded preview — see PreviewData in DesignSystem.swift.
#Preview {
    ScanCaptureView()
        .previewEnvironment()
}
