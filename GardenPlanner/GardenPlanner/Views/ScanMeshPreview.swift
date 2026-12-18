import SwiftUI
import SceneKit

// MARK: - 3D mesh preview (mesh-detail feature, 2026-12-17)

/// Rotatable 3D preview of a processed scan's `ScanMesh`.
///
/// The mesh lives in the scan's ground-local frame (meters; y = height above
/// the fitted ground plane), so the camera is framed to the mesh's bounds and
/// `allowsCameraControl` lets the user orbit/pinch to inspect the relief the
/// selected detail level resolved. Geometry is built once per mesh — the
/// vertices/normals/colors/indices are immutable derived data.
struct ScanMeshPreview: View {
    let mesh: ScanMesh

    var body: some View {
        MeshSceneView(mesh: mesh)
            // The SCNView is an opaque camera surface to VoiceOver — expose
            // the mesh summary as one element (same pattern as the AR
            // viewfinder's capture-state summary).
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("3D mesh of scanned ground"))
            .accessibilityValue(Text(
                "\(mesh.triangleCount) triangles over \(mesh.vertexCount) vertices. Drag to rotate, pinch to zoom."
            ))
            .accessibilityHint(Text("Rotatable 3D view of the scanned terrain."))
    }
}

/// SCNView wrapper: builds the scene once (mesh geometry + framing camera)
/// and rebuilds only when a DIFFERENT mesh arrives (identity comparison —
/// comparing 150k-vertex arrays would be wasteful and pointless).
private struct MeshSceneView: UIViewRepresentable {
    let mesh: ScanMesh

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        // Match the 2D geometry card's dark background so the segmented
        // toggle doesn't flash between wildly different surfaces.
        view.backgroundColor = UIColor(red: 0.09, green: 0.10, blue: 0.09, alpha: 1.0)
        view.allowsCameraControl = true
        view.autoenablesDefaultLighting = true
        view.antialiasingMode = .multisampling2X
        view.rendersContinuously = false
        context.coordinator.lastIdentity = mesh.identity
        view.scene = Self.makeScene(for: mesh)
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        // Rebuild only for a genuinely different mesh (e.g. a re-scan).
        guard context.coordinator.lastIdentity != mesh.identity else { return }
        context.coordinator.lastIdentity = mesh.identity
        uiView.scene = Self.makeScene(for: mesh)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var lastIdentity: UUID?
    }

    /// Mesh geometry + a camera framed to the mesh's axis-aligned bounds.
    static func makeScene(for mesh: ScanMesh) -> SCNScene {
        let scene = SCNScene()
        guard let geometry = mesh.sceneKitGeometry(), let (mn, mx) = mesh.aabb else {
            return scene
        }
        let meshNode = SCNNode(geometry: geometry)
        scene.rootNode.addChildNode(meshNode)

        let center = (mn + mx) * 0.5
        // Extent with a floor so a dead-flat sliver still frames sanely.
        let extent = simd_max(mx - mn, simd_float3(0.5, 0.5, 0.5))
        let distance = simd_length(extent) * 0.95 + 0.4

        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.zNear = 0.05
        camera.camera?.zFar = Double(distance) * 20 + 50
        camera.position = SCNVector3(
            center.x + Float(distance) * 0.62,
            center.y + Float(distance) * 0.55,
            center.z + Float(distance) * 0.62
        )
        camera.look(at: SCNVector3(center), up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
        scene.rootNode.addChildNode(camera)

        return scene
    }
}

#Preview {
    // Flat 1 m patch with a gentle mound — enough to verify framing/lighting.
    let heights: [Float] = (0..<100).map { i in
        let x = Double(i % 10), z = Double(i / 10)
        let dx = x - 4.5, dz = z - 4.5
        return Float(0.4 * exp(-(dx * dx + dz * dz) / 4.0))
    }
    let mesh = ScanMesh.build(
        heights: heights,
        cols: 10,
        rows: 10,
        bounds: (0, 9, 0, 9),
        boundary: [[0, 0], [9, 0], [9, 9], [0, 9]]
    )
    return Group {
        if let mesh {
            ScanMeshPreview(mesh: mesh)
                .frame(height: 260)
                .padding()
        } else {
            Text("Preview mesh failed to build")
        }
    }
}
