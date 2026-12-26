import SwiftUI
import SwiftData
import ARKit
import RealityKit
import UIKit
import CoreLocation

/// Scan capture UI for LiDAR mapping.
/// The live AR camera viewfinder (`ARViewRepresentable`) and capture
/// pipeline (`LiDARScanner`) are real, and completed scans are saved to the garden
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
                    .overlay(alignment: .top) {
                        if scanner.status == .capturing || scanner.status == .paused
                            || scanner.status == .pointCloudFull {
                            ProximityFilm(
                                detail: scanner.selectedDetail,
                                currentDistance: scanner.currentCameraDistance
                            )
                            .padding(8)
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

                // Provisional mesh updates from the accumulating point cloud.
                // The processed card below replaces it when processing finishes.
                if scanner.status == .capturing || scanner.status == .paused
                    || scanner.status == .pointCloudFull {
                    LiveScanCard(
                        mesh: scanner.liveMesh,
                        pointCount: scanner.livePointCount,
                        detail: scanner.selectedDetail
                    )
                }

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
                // Stamp the scan with when the walk started, not when the
                // (possibly slow) processing finished saving it.
                capturedDate: scanner.scanStartDate ?? Date(),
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
            summary = Text("\(summary) Battery saver on.")
        }
        if let distance = scanner.currentCameraDistance {
            summary = Text("\(summary) Estimated surface distance: \(String(format: "%.2f", Double(distance))) meters.")
        }
        if let mesh = scanner.liveMesh {
            summary = Text("\(summary) Live mesh preview: \(mesh.triangleCount) triangles.")
        }
        return summary
    }

    @ViewBuilder
    private var statusLabel: some View {
        switch scanner.status {
        case .idle:
            if !DeviceDiagnostics.sceneDepthAvailable {
                Text("No scene depth on this device — LiDAR/stereo scanning isn't available. Use the manual map editor instead.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            } else {
                Text("Tap Start to begin scanning your garden space")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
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
            // Indeterminate: the progress bar's fill fraction means
            // “point budget full”, not “processing done” — showing it
            // again here would imply completion before the pipeline ran.
            VStack(spacing: 4) {
                Text("🔍 Processing...")
                    .font(.headline)
                    .foregroundColor(.white)
                ProgressView()
            }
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

// G-9 (GUI audit 2026-12-17): seeded preview — see PreviewData in DesignSystem.swift.
#Preview {
    ScanCaptureView()
        .previewEnvironment()
}
