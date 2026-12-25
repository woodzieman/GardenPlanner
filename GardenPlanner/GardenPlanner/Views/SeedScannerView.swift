import SwiftUI
import AVFoundation
import SwiftData
import UIKit

struct SeedScannerView: View {
    @Environment(\.modelContext) private var modelContext
    /// @Observable service held as @State (audit §4.2/§8.1 migration).
    @State private var scannerService = BarcodeScannerService()
    @State private var matcherService: BarcodeMatcherService?

    @State private var showResult = false
    @State private var lastScannedBarcode: String = ""
    @State private var matchedVariety: Variety?

    var onScanComplete: (SeedRecord) -> Void

    var body: some View {
        ZStack {
            // Camera Preview
            CameraPreview(session: scannerService.session)
                .ignoresSafeArea()

            // Scanner Overlay
            ScannerOverlay()

            // Scanning Status / Result Overlay
            VStack {
                if scannerService.isScanning {
                    Text("Align barcode in center")
                        .font(.headline)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Color.black.opacity(0.7))
                        .cornerRadius(10)
                        .padding(.top, 50)
                }

                Spacer()

                if showResult {
                    ResultCard(barcode: lastScannedBarcode, variety: matchedVariety, onSave: onScanComplete)
                        .padding()
                        .transition(.move(edge: .bottom))
                }
            }
        }
        .onAppear {
            matcherService = BarcodeMatcherService(modelContext: modelContext)
            scannerService.setupSession()
        }
        .onDisappear {
            scannerService.stopSession()
        }
        .onChange(of: scannerService.scannedBarcode) { oldValue, newValue in
            if let barcode = newValue {
                handleBarcodeDetected(barcode)
            }
        }
    }

    private func handleBarcodeDetected(_ barcode: String) {
        lastScannedBarcode = barcode
        scannerService.isScanning = false

        Task {
            if let variety = await matcherService?.match(barcode: barcode) {
                matchedVariety = variety
            } else {
                matchedVariety = nil
            }

            await MainActor.run {
                withAnimation {
                    showResult = true
                }
            }
        }
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewContainerView {
        let view = PreviewContainerView(session: session)
        return view
    }

    func updateUIView(_ uiView: PreviewContainerView, context: Context) {
        uiView.session = session
    }
}

/// Camera preview that tracks its own bounds.
///
/// Was `UIView(frame: UIScreen.main.bounds)` — `UIScreen.main` is deprecated
/// (iOS 16) and, more importantly, wrong: it sizes the preview to the whole
/// screen rather than the view SwiftUI actually gives it, which breaks in
/// Split View, on iPad, and under a sheet. Sizing from `layoutSubviews` (the
/// same fix `ScanCaptureView` already uses) keeps the layer matched to the
/// container at every size.
final class PreviewContainerView: UIView {
    private let previewLayer: AVCaptureVideoPreviewLayer

    init(session: AVCaptureSession) {
        previewLayer = AVCaptureVideoPreviewLayer(session: session)
        super.init(frame: .zero)
        previewLayer.videoGravity = .resizeAspectFill
        layer.addSublayer(previewLayer)
        // The layer is not part of the responder chain; let Auto Layout and
        // bounds changes drive it instead.
        previewLayer.frame = bounds
        isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Re-assigned by `updateUIView` when SwiftUI swaps the session.
    ///
    /// Optional because `AVCaptureVideoPreviewLayer.session` is — the layer
    /// tolerates a nil session, and forcing an unwrap here would turn a
    /// transient nil into a crash in a camera view.
    var session: AVCaptureSession? {
        get { previewLayer.session }
        set { previewLayer.session = newValue }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        previewLayer.frame = bounds
    }
}

struct ScannerOverlay: View {
    var body: some View {
        // G-2: the aim frame was a fixed 250×150 pt box that overflowed
        // narrow/small screens. Size it from the available area instead.
        GeometryReader { geometry in
            let width = min(geometry.size.width * 0.8, 320)
            ZStack {
                Rectangle()
                    .stroke(Color.white.opacity(0.5), lineWidth: 2)
                    .frame(width: width, height: width * 0.6)
                    .cornerRadius(12)
                    .accessibilityHidden(true)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .accessibilityLabel("Barcode scanner overlay. Align the barcode in this area.")
    }
}

struct ResultCard: View {
    let barcode: String
    let variety: Variety?
    /// Called after a seed record is saved (fulfils SeedScannerView's contract).
    let onSave: (SeedRecord) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var isRecording = false
    @State private var saved = false
    @State private var saveError: String?

    var body: some View {
        VStack(spacing: 16) {
            if let variety = variety {
                Text(variety.name)
                    .font(.title2)
                    .bold()
                Text("Matched variety!")
                    .font(.subheadline)
                    .foregroundColor(.green)
            } else {
                Text("Unknown Product")
                    .font(.title2)
                    .bold()
                Text("No matching plant found in database.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            Text("Barcode: \(barcode)")
                .font(.caption)
                .monospaced()

            Button {
                saveSeed()
            } label: {
                if saved {
                    Label("Seed saved", systemImage: "checkmark.circle.fill")
                } else if isRecording {
                    ProgressView()
                        .tint(.white)
                        .accessibilityLabel("Saving seed record")
                } else {
                    Text("Save Seed")
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(isRecording || saved || saveError != nil)
            .accessibilityLabel("Save this seed to your records")

            // A failed save is surfaced, not swallowed (audit §5.2).
            if let saveError {
                Label("Couldn't save this seed: \(saveError)", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundColor(.orange)
            }

            if saved {
                Button("Done") { dismiss() }
                    .buttonStyle(.bordered)
            }
        }
        .padding()
        .background(.regularMaterial)
        .cornerRadius(20)
    }

    private func saveSeed() {
        isRecording = true
        let matcher = BarcodeMatcherService(modelContext: modelContext)
        let result = matcher.recordSeed(barcode: barcode, variety: variety)
        isRecording = false
        if result.succeeded {
            saved = true
            // Notify the parent (the old code faked a 1s delay and never called back).
            onSave(result.record)
        } else {
            // Surface the failure instead of faking a "Seed saved" confirmation.
            saveError = result.error?.localizedDescription ?? "Unknown error"
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}

// G-9 (GUI audit 2026-12-17): seeded preview — see PreviewData in DesignSystem.swift.
#Preview {
    SeedScannerView { _ in }
        .previewEnvironment()
}
