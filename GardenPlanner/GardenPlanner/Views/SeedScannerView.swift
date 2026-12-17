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
    
    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: UIScreen.main.bounds)
        let previewLayer = AVCaptureVideoPreviewLayer(session: session)
        previewLayer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(previewLayer)
        return view
    }
    
    func updateUIView(_ uiView: UIView, context: Context) {
        if let previewLayer = uiView.layer.sublayers?.first as? AVCaptureVideoPreviewLayer {
            previewLayer.frame = uiView.bounds
        }
    }
}

struct ScannerOverlay: View {
    var body: some View {
        ZStack {
            Rectangle()
                .stroke(Color.white.opacity(0.5), lineWidth: 2)
                .frame(width: 250, height: 150)
                .cornerRadius(12)
                .accessibilityHidden(true)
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
