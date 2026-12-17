import Foundation
import Observation
import AVFoundation
import SwiftUI

/// Camera-based 1D barcode scanner for seed packets (EAN, UPC, Code 128/39).
/// `@Observable` (audit §4.2/§8.1) — held by `SeedScannerView` as `@State`.
@MainActor
@Observable
final class BarcodeScannerService: NSObject {
    var scannedBarcode: String?
    var isScanning = false

    let session = AVCaptureSession()
    private let metadataOutput = AVCaptureMetadataOutput()
    
    /// Actor that owns the capture-session lifecycle so start/stop calls are
    /// serialized and no `@unchecked Sendable` boxing is needed.
    /// `@ObservationIgnored`: plumbing, not view state — and the `@Observable`
    /// macro can't wrap a `lazy` stored property anyway.
    @ObservationIgnored
    private lazy var sessionActor: SessionActor = SessionActor(session: session)

    func setupSession() {
        // Get the device BEFORE beginConfiguration(): an early return inside
        // an open configuration block leaves the session locked forever
        // (audit §4.8).
        guard let device = AVCaptureDevice.default(for: .video) else {
#if DEBUG
            print("Unable to access video capture device.")
#endif
            return
        }

        session.beginConfiguration()
        session.sessionPreset = .medium

        do {
            let input = try AVCaptureDeviceInput(device: device)
            if session.canAddInput(input) {
                session.addInput(input)
            }

            if session.canAddOutput(metadataOutput) {
                session.addOutput(metadataOutput)
                metadataOutput.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
                metadataOutput.metadataObjectTypes = [
                    .ean8, .ean13, .code128, .code39, .upce // .upce matches UPC-A packets too
                ]
            }

            session.commitConfiguration()

            // Start running via the actor — no @unchecked Sendable needed.
            Task { await sessionActor.startRunning() }
            isScanning = true
        } catch {
            session.commitConfiguration()
#if DEBUG
            print("Exception during setup of video capture device: \(error)")
#endif
        }
    }

    func stopSession() {
        Task { await sessionActor.stopRunning() }
        isScanning = false
    }
    
    /// Actor that holds the AVCaptureSession and serializes
    /// start/stop calls. This replaces the `@unchecked Sendable` SessionBox.
    private actor SessionActor {
        let session: AVCaptureSession
        
        init(session: AVCaptureSession) { self.session = session }
        
        func startRunning() async {
            if !session.isRunning {
                session.startRunning()
            }
        }
        
        func stopRunning() async {
            if session.isRunning {
                session.stopRunning()
            }
        }
    }
}

// MARK: - AVCaptureMetadataOutputObjectsDelegate

extension BarcodeScannerService: AVCaptureMetadataOutputObjectsDelegate {
    nonisolated func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput objects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard let object = objects.first as? AVMetadataMachineReadableCodeObject,
              let barcode = object.stringValue else { return }

        Task { @MainActor in
            self.scannedBarcode = barcode
            self.isScanning = false
            self.stopSession()
        }
    }
}
