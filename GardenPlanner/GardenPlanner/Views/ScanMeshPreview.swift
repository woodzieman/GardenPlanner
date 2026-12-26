import SceneKit
import SwiftUI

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

/// Provisional mesh shown while the point cloud is still accumulating.
/// It uses the same SceneKit renderer as the processed-scan card, but is
/// explicitly labeled so it is not confused with the final saved geometry.
struct LiveScanCard: View {
    let mesh: ScanMesh?
    let pointCount: Int
    let detail: ScanDetail

    // G-2: live mesh height grows with Dynamic Type instead of clipping.
    @ScaledMetric(relativeTo: .body) private var liveMeshHeight: CGFloat = 180

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Live mesh preview", systemImage: "square.dashed")
                .font(.subheadline.weight(.semibold))

            if let mesh {
                ScanMeshPreview(mesh: mesh)
                    .frame(height: liveMeshHeight)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                Text("Waiting for enough points to build a preview…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 90, alignment: .center)
            }

            Text("\(pointCount) points · \(detail.label) detail · provisional until processing finishes")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .background(Color.gray.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }
}

/// A semi-transparent film over the AR viewfinder. It is a distance guide,
/// not a claim that the selected detail is guaranteed on every device.
struct ProximityFilm: View {
    let detail: ScanDetail
    let currentDistance: Float?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Distance film · \(detail.label)")
                .font(.caption.weight(.semibold))
            Text(detail.distanceGuide)
                .font(.caption2)
            if let currentDistance {
                Text("Estimated surface distance: \(String(format: "%.2f", Double(currentDistance))) m")
                    .font(.caption2)
            } else {
                Text("Move close for finer detail")
                    .font(.caption2)
            }
        }
        .foregroundStyle(.white)
        .padding(8)
        .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.white.opacity(0.35), lineWidth: 1)
        )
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
    let heights: [Float] = (0 ..< 100).map { i in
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
