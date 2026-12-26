import ARKit
import Foundation

/// One-time device capability checks shared by the app shell, onboarding and
/// Settings (audit 2026-12-18 §5 file split — moved out of `AppState`, whose
/// only remaining members are container-degradation state). The scene-depth
/// expression that was inlined at four call sites now lives here once.
enum DeviceDiagnostics {
    /// True when ARKit can deliver scene-depth frames: LiDAR on Pro models,
    /// stereo depth elsewhere. Evaluated once per launch — ARKit's answer is
    /// constant for a given device.
    static let sceneDepthAvailable: Bool = {
        #if os(iOS)
            ARWorldTrackingConfiguration.isSupported
                && ARWorldTrackingConfiguration.supportsFrameSemantics([.sceneDepth])
        #else
            false
        #endif
    }()

    /// Logs LiDAR/depth capability at launch (DEBUG only) and flags the iPhone
    /// Air, whose single camera has no depth path — manual map editor is its
    /// core planning route.
    static func checkLiDARCapability() {
        #if os(iOS)
            let arSupported = ARWorldTrackingConfiguration.isSupported
            let depthAvailable = sceneDepthAvailable
            #if DEBUG
                if depthAvailable {
                    print("✅ Scene-depth scanning available (LiDAR on Pro models, stereo elsewhere)")
                } else if arSupported {
                    print("⚠ AR supported, but no scene depth")
                } else {
                    print("❌ No AR support on this device")
                }

                // iPhone Air check
                var sysinfo = utsname()
                uname(&sysinfo)
                let machine = String(bytes: Data(bytes: &sysinfo.machine, count: Int(_SYS_NAMELEN)), encoding: .utf8)?
                    .trimmingCharacters(in: .controlCharacters) ?? ""

                if machine == "iPhone18,1" || machine == "iPhone18,2" {
                    print("⚠ iPhone Air detected — single camera, no LiDAR")
                    print("   Fallback: manual map editor is the core path")
                }
            #endif
        #endif
    }
}
