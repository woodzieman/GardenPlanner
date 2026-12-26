import SwiftData
import SwiftUI

/// Edit a scan's convex-hull boundary *before* it becomes a zone.
///
/// Drag a vertex to move it, tap an edge to drop a new vertex on it, and
/// use the vertex list (the VoiceOver-accessible path) to nudge or delete
/// vertices with steppers. “Make Zone” converts the *edited* boundary via
/// `ScanZoneFactory.createZone(from:boundary:in:context:)`; the stored
/// scan is never mutated. All edit rules live in `ScanZoneFactory` so
/// they are unit-tested without the canvas.
struct ScanBoundaryEditorView: View {
    let scan: Scan
    let garden: Garden

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var edited: [[Double]]
    @State private var selectedIndex: Int?
    @State private var dragIndex: Int?

    // G-2: editor canvas grows with Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var editorHeight: CGFloat = 260

    init(scan: Scan, garden: Garden) {
        self.scan = scan
        self.garden = garden
        _edited = State(initialValue: scan.boundary ?? [])
    }

    private var isValid: Bool { ScanZoneFactory.isValidBoundary(edited) }

    private var areaText: String {
        (garden.profile?.units ?? .metric).areaString(ScanZoneFactory.area(of: edited))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Boundary") {
                    boundaryCanvas
                    LabeledContent("Vertices", value: "\(edited.count)")
                    LabeledContent("Area", value: areaText)
                    if !isValid {
                        Text("This shape has no area — move a vertex so the boundary encloses ground.")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                Section("Vertices") {
                    ForEach(Array(edited.enumerated()), id: \.offset) { index, vertex in
                        vertexRow(index: index, vertex: vertex)
                    }
                }
            }
            .navigationTitle("Edit Scan Boundary")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem {
                    Button("Reset") { edited = scan.boundary ?? []; selectedIndex = nil }
                        .disabled(edited == (scan.boundary ?? []))
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Make Zone") {
                        if ScanZoneFactory.createZone(from: scan, boundary: edited, in: garden, context: modelContext) {
                            dismiss()
                        }
                    }
                    .disabled(!isValid)
                }
            }
        }
    }

    // MARK: - Canvas

    private var boundaryCanvas: some View {
        GeometryReader { geometry in
            Canvas { context, size in
                drawBoundary(context: context, size: size)
            }
            .gesture(dragGesture(in: geometry.size))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Scan boundary editor canvas")
            .accessibilityValue(
                "\(edited.count) vertices, \(areaText) enclosed. Use the vertex list below to edit by voice."
            )
            .accessibilityHint("Drag a vertex to move it, or tap an edge to add a vertex.")
        }
        .frame(height: editorHeight)
        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
    }

    /// World (meters, y up) → view points (y down), fitted to `size`.
    private func viewPoint(_ point: [Double], in size: CGSize) -> CGPoint {
        guard point.count >= 2, let rect = bounds else { return .zero }
        let pad: CGFloat = 24
        let scale = min((size.width - 2 * pad) / max(rect.width, 0.001),
                        (size.height - 2 * pad) / max(rect.height, 0.001))
        return CGPoint(
            x: pad + CGFloat(point[0] - rect.minX) * scale,
            y: size.height - pad - CGFloat(point[1] - rect.minY) * scale
        )
    }

    private var bounds: CGRect? {
        let valid = edited.filter { $0.count >= 2 && $0[0].isFinite && $0[1].isFinite }
        guard let first = valid.first else { return nil }
        var minX = first[0], maxX = first[0], minY = first[1], maxY = first[1]
        for point in valid {
            minX = min(minX, point[0]); maxX = max(maxX, point[0])
            minY = min(minY, point[1]); maxY = max(maxY, point[1])
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    private func drawBoundary(context: GraphicsContext, size: CGSize) {
        guard edited.count >= 3 else { return }
        var path = Path()
        for (index, point) in edited.enumerated() {
            let pt = viewPoint(point, in: size)
            if index == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        context.fill(path, with: .color(Color.gardenPrimary.opacity(0.15)))
        context.stroke(path, with: .color(Color.gardenPrimary), lineWidth: 2)
        for (index, point) in edited.enumerated() {
            let pt = viewPoint(point, in: size)
            let radius: CGFloat = selectedIndex == index ? 10 : 7
            context.fill(
                Path(ellipseIn: CGRect(x: pt.x - radius, y: pt.y - radius, width: 2 * radius, height: 2 * radius)),
                with: .color(selectedIndex == index ? Color.gardenWarning : Color.gardenPrimary)
            )
            context.stroke(
                Path(ellipseIn: CGRect(x: pt.x - radius, y: pt.y - radius, width: 2 * radius, height: 2 * radius)),
                with: .color(.white),
                lineWidth: 1.5
            )
        }
    }

    private func worldPoint(at location: CGPoint, in size: CGSize) -> [Double]? {
        guard let rect = bounds, rect.width > 0, rect.height > 0 else { return nil }
        let pad: CGFloat = 24
        let scale = min((size.width - 2 * pad) / rect.width, (size.height - 2 * pad) / rect.height)
        guard scale > 0 else { return nil }
        return [
            rect.minX + Double((location.x - pad) / scale),
            rect.maxY - Double((location.y - pad) / scale),
        ]
    }

    private func dragGesture(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard dragIndex == nil, let start = worldPoint(at: value.startLocation, in: size) else { return }
                // 28 view points, converted to meters at the current fit scale.
                let metersPerPoint: Double = {
                    guard let rect = bounds, rect.width > 0, rect.height > 0 else { return 0.1 }
                    let scale = min((size.width - 48) / rect.width, (size.height - 48) / rect.height)
                    return scale > 0 ? 1 / scale : 0.1
                }()
                if let index = ScanZoneFactory.nearestVertex(
                    to: start, in: edited, withinTolerance: 28 * metersPerPoint
                ) {
                    dragIndex = index
                    selectedIndex = index
                }
                if let index = dragIndex, let world = worldPoint(at: value.location, in: size),
                   let moved = ScanZoneFactory.movingVertex(edited, at: index, to: world)
                {
                    edited = moved
                }
            }
            .onEnded { value in
                let wasDrag = dragIndex != nil
                dragIndex = nil
                // A short, stationary touch on an edge inserts a vertex there.
                if !wasDrag, abs(value.translation.width) < 8, abs(value.translation.height) < 8,
                   let world = worldPoint(at: value.location, in: size),
                   let inserted = ScanZoneFactory.insertingVertex(onEdgeNearestTo: world, in: edited)
                {
                    edited = inserted
                }
            }
    }

    // MARK: - Vertex list (accessible alternative to dragging)

    @ViewBuilder
    private func vertexRow(index: Int, vertex: [Double]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Vertex \(index + 1)")
                    .font(.subheadline.weight(.medium))
                Spacer()
                Button("Delete", role: .destructive) {
                    if let next = ScanZoneFactory.removingVertex(at: index, from: edited) {
                        edited = next
                        selectedIndex = nil
                    }
                }
                .font(.caption)
                .disabled(edited.count <= 3)
            }
            HStack(spacing: 16) {
                coordinateControl(label: "X", value: vertex[safe: 0] ?? 0, index: index, coordinate: 0)
                coordinateControl(label: "Z", value: vertex[safe: 1] ?? 0, index: index, coordinate: 1)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { selectedIndex = index }
        .accessibilityElement(children: .contain)
    }

    /// −/+ buttons rather than a `Stepper`: the binding's `set` closure
    /// must be `@Sendable`, which a closure mutating this view's state
    /// cannot be (Swift 6). Buttons are explicit for VoiceOver too.
    @ViewBuilder
    private func coordinateControl(label: String, value: Double, index: Int, coordinate: Int) -> some View {
        HStack(spacing: 4) {
            Button {
                updateCoordinate(index: index, coordinate: coordinate, by: -0.1)
            } label: { Image(systemName: "minus.circle") }
                .accessibilityLabel("Decrease \(label) coordinate")
            Text("\(label) \(String(format: "%.1f", value)) m")
                .font(.caption.monospacedDigit())
                .accessibilityValue(String(format: "%.1f meters", value))
            Button {
                updateCoordinate(index: index, coordinate: coordinate, by: 0.1)
            } label: { Image(systemName: "plus.circle") }
                .accessibilityLabel("Increase \(label) coordinate")
        }
    }

    private func updateCoordinate(index: Int, coordinate: Int, by delta: Double) {
        guard edited.indices.contains(index), edited[index].count >= 2 else { return }
        var position = edited[index]
        position[coordinate] += delta
        if let moved = ScanZoneFactory.movingVertex(edited, at: index, to: position) {
            edited = moved
        }
    }
}
