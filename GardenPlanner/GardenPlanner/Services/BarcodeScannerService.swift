import AVFoundation
import Foundation
import Observation
import SwiftUI

/// Camera-based 1D barcode scanner for seed packets (EAN, UPC, Code 128/39).
/// `@Observable` (audit §4.2/§8.1) — held by `SeedScannerView` as `@State`.
@MainActor
@Observable
final class BarcodeScannerService: NSObject {
    var scannedBarcode: String?
    var isScanning = false

    private let metadataOutput = AVCaptureMetadataOutput()

    /// The capture session, owned by `sessionActor`. Exposed synchronously
    /// (the preview needs it at view-build time) because the actor stores it
    /// as a `nonisolated let` — an immutable reference, never reassigned.
    /// `startRunning`/`stopRunning` themselves are only ever called from
    /// inside the actor, so lifecycle stays serialized (Swift 6: handing a
    /// main-actor `session` to the actor's initializer was a data race).
    var session: AVCaptureSession { sessionActor.session }

    /// Actor that owns the capture-session lifecycle so start/stop calls are
    /// serialized and no `@unchecked Sendable` boxing is needed.
    /// `@ObservationIgnored`: plumbing, not view state.
    @ObservationIgnored
    private let sessionActor = SessionActor()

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
                    .ean8, .ean13, .code128, .code39, .upce, // .upce matches UPC-A packets too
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
    /// `session` is `nonisolated(unsafe)` so the view can read it
    /// synchronously; it is a `let` created once here and never mutated.
    /// `AVCaptureSession` is not `Sendable` in Swift 6, but Apple documents
    /// `startRunning`/`stopRunning` as thread-safe and only the actor ever
    /// calls them — the `unsafe` annotation records that contract instead
    /// of pretending the type is `Sendable`.
    private actor SessionActor {
        nonisolated(unsafe) let session = AVCaptureSession()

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
        _: AVCaptureMetadataOutput,
        didOutput objects: [AVMetadataObject],
        from _: AVCaptureConnection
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
