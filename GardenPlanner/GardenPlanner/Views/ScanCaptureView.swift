import SwiftUI
import SwiftData
import ARKit
import RealityKit
import UIKit

/// Scan capture UI for LiDAR mapping.
/// Camera preview is a placeholder (see HANDOFF); the capture pipeline
/// (`LiDARScanner`) is real, and completed scans are saved to the garden.

struct ScanCaptureView: View {
    @StateObject private var scanner = LiDARScanner()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    
    @State private var hasSavedScan = false
    @State private var saveMessage: String?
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
                
                // Status
                statusLabel
                
                if let message = saveMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.green)
                        .multilineTextAlignment(.center)
                }
                
                Spacer()
                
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
                        case .processing, .ready, .pointCloudFull:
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
                    .disabled(scanner.status == .processing || scanner.status == .ready || scanner.status == .pointCloudFull)
                }
            }
            .padding()
            .navigationTitle("LiDAR Scan")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: scanner.status) { _, newValue in
                if case .ready = newValue, !hasSavedScan {
                    saveScan()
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
    
    /// Persist the processed scan (boundary + heightmap) to the first garden.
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
        
        let scan = Scan(
            capturedDate: Date(),
            meshURL: nil,
            heightmapData: map.heightmap,
            boundary: map.boundary,
            processed: true
        )
        target.scans = (target.scans ?? []) + [scan]
        target.lastScanDate = scan.capturedDate
        
        try? modelContext.save()
        // GUI #6: tactile success confirmation when the scan lands.
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        hasSavedScan = true
        saveMessage = "Scan saved to \(target.name) (\((target.profile?.units ?? .metric).areaString(map.approximateArea))). Edit it in the Layout tab."
    }
    
    private var scanButtonTitle: String {
        switch scanner.status {
        case .capturing: return "Stop Scan"
        case .paused: return "Resume Scan"
        default: return "Start Scan"
        }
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
        arView.frame = CGRect(x: 0, y: 0, width: UIScreen.main.bounds.width, height: 280)
        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {}
}
