import SwiftUI
import SwiftData

/// Manual map editor — for non-LiDAR devices (or when user prefers).
/// Tools: rectangle, polygon, freehand drawing.
/// A width slider maps the drawn map to real-world meters, so areas are honest.

struct ManualMapEditorView: View {
    let garden: Garden
    
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    
    @State private var points: [[Double]] = []
    @State private var drawingMode: DrawingMode = .freehand
    @State private var isDrawing = false
    @State private var canvasSize: CGSize = .zero
    /// Real-world width of the map (the canvas width maps to this many meters).
    @State private var mapWidthMeters: Double = 10
    // G-7 (GUI audit): canvas zoom/pan. Stored points stay in untransformed
    // canvas coordinates — zoom is purely a draw/gesture transform, so the
    // save math (pixels → meters) is untouched.
    @State private var zoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var panMode = false
    
    enum DrawingMode: CaseIterable {
        case rectangle
        case polygon
        case freehand
    }
    
    var body: some View {
        NavigationStack {
            VStack {
                // Drawing canvas
                DrawingCanvas(
                    points: $points,
                    mode: $drawingMode,
                    isDrawing: $isDrawing,
                    size: $canvasSize,
                    zoom: $zoom,
                    pan: $pan,
                    panMode: $panMode
                )
                .frame(minHeight: 300)
                .background(Color(.systemGray6))
                .cornerRadius(12)
                .padding(.horizontal)
                
                // G-7: zoom toolbar. The hand toggles pan mode (one finger pans
                // instead of drawing); pinch zooms in any mode.
                HStack(spacing: 14) {
                    Button { panMode.toggle() } label: {
                        Image(systemName: panMode ? "hand.draw.fill" : "hand.raised")
                            .frame(minWidth: 32)
                    }
                    .accessibilityLabel(panMode ? "Switch to drawing" : "Switch to panning")
                    .accessibilityValue(panMode ? "Panning" : "Drawing")
                    
                    Button { zoomBy(1.0 / 1.4) } label: {
                        Image(systemName: "minus.magnifyingglass")
                    }
                    .disabled(zoom <= 1.001)
                    .accessibilityLabel("Zoom out")
                    
                    Text("\(Int((zoom * 100).rounded()))%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Zoom level \(Int((zoom * 100).rounded())) percent")
                    
                    Button { zoomBy(1.4) } label: {
                        Image(systemName: "plus.magnifyingglass")
                    }
                    .disabled(zoom >= 4.999)
                    .accessibilityLabel("Zoom in")
                    
                    Button { zoom = 1; pan = .zero } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .disabled(zoom <= 1.001 && pan == .zero)
                    .accessibilityLabel("Reset zoom and pan")
                }
                .font(.title3)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Zoom and pan controls")
                
                // Scale control
                VStack(alignment: .leading, spacing: 4) {
                    Text("Map width: \((garden.profile?.units ?? .metric).lengthString(mapWidthMeters))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if drawnAreaMeters > 0 {
                        Text("Area so far: \((garden.profile?.units ?? .metric).areaString(drawnAreaMeters))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Area so far \((garden.profile?.units ?? .metric).areaString(drawnAreaMeters))")
                    }
                    Slider(value: $mapWidthMeters, in: 3...30, step: 1)
                }
                .padding(.horizontal)
                
                // Drawing tools
                toolBar
            }
            .navigationTitle("Draw Map")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveZone() }
                        .disabled(!canSave)
                }
            }
        }
    }
    
    /// Shoelace area of the current drawing in meters (0 while drawing).
    private var drawnAreaMeters: Double {
        guard canvasSize.width > 0, drawingMode != .rectangle else { return 0 }
        let scale = mapWidthMeters / Double(canvasSize.width)
        let pts = points.map { [$0[0] * scale, $0[1] * scale] }
        guard pts.count >= 3 else { return 0 }
        var sum = 0.0
        for i in 0..<pts.count {
            let j = (i + 1) % pts.count
            sum += pts[i][0] * pts[j][1] - pts[j][0] * pts[i][1]
        }
        return abs(sum) / 2
    }

    private var canSave: Bool {
        // Rectangle needs one corner tap; polygon/freehand need a closed
        // shape with real area — a degenerate line saved as a zone would
        // report 0 m² forever and break area maths downstream.
        if drawingMode == .rectangle { return points.count >= 1 }
        return points.count >= 3 && drawnAreaMeters > 0.25
    }
    
    /// G-7: scale about the canvas center, keeping the world point under the
    /// center fixed. Clamped to 1×…5×; snapping back to 1× resets the pan.
    private func zoomBy(_ factor: CGFloat) {
        let newZoom = min(max(zoom * factor, 1), 5)
        guard newZoom != zoom else { return }
        let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
        let world = CGPoint(x: (center.x - pan.width) / zoom,
                            y: (center.y - pan.height) / zoom)
        pan = CGSize(width: center.x - newZoom * world.x,
                     height: center.y - newZoom * world.y)
        zoom = newZoom
        if zoom <= 1.001 { zoom = 1; pan = .zero }
    }
    
    private var toolBar: some View {
        HStack(spacing: 16) {
            ForEach(DrawingMode.allCases, id: \.self) { mode in
                Button {
                    drawingMode = mode
                    points = []  // Clear for new drawing
                } label: {
                    Image(systemName: toolIcon(mode))
                        .font(.title3)
                        .frame(maxWidth: .infinity)
                        .padding(8)
                        .background(drawingMode == mode ? Color.gardenPrimary : Color.gray.opacity(0.3))
                        .foregroundStyle(drawingMode == mode ? .white : .secondary)
                        .cornerRadius(8)
                }
                .accessibilityLabel(toolAccessibilityLabel(mode))
                // G-3: the active tool was conveyed by background color alone —
                // VoiceOver now hears "selected", and the tint is the brand token.
                .accessibilityAddTraits(drawingMode == mode ? .isSelected : [])
            }
        }
        .padding(.horizontal)
    }
    
    private func toolAccessibilityLabel(_ mode: DrawingMode) -> String {
        switch mode {
        case .rectangle:
            return "Rectangle drawing tool"
        case .polygon:
            return "Polygon drawing tool"
        case .freehand:
            return "Freehand drawing tool"
        }
    }
    
    private func toolIcon(_ mode: DrawingMode) -> String {
        switch mode {
        case .rectangle: return "rectangle.dashed"
        case .polygon: return "star.fill"
        case .freehand: return "pencil"
        }
    }
    
    private func saveZone() {
        guard !points.isEmpty else { return }
        
        // Convert canvas pixels to meters using the chosen map width.
        let width = canvasSize.width > 0 ? canvasSize.width : 300
        let scale = mapWidthMeters / Double(width)
        let scaled = points.map { [$0[0] * scale, $0[1] * scale] }
        
        let polygon: [[Double]]
        if drawingMode == .rectangle, let corner = scaled.first {
            // One tap = top-left corner; complete the rectangle to the canvas edges.
            let h = canvasSize.height > 0 ? canvasSize.height * scale : mapWidthMeters
            polygon = [
                [corner[0], corner[1]],
                [mapWidthMeters, corner[1]],
                [mapWidthMeters, h],
                [corner[0], h]
            ]
        } else {
            polygon = scaled
        }
        
        let newZone = SurfaceZone(
            name: nil,
            surfaceType: .gardenBed,
            polygonPoints: polygon,
            elevation: 0,
            lightLevel: 50,
            wetness: .moderate
        )
        
        garden.surfaceZones = (garden.surfaceZones ?? []) + [newZone]
        modelContext.insert(newZone)
        // Persist explicitly (as ScanCaptureView does): a silently
        // un-saved zone was the manual path's version of the scan-save bug.
        do {
            try modelContext.save()
        } catch {
            garden.surfaceZones = (garden.surfaceZones ?? []).filter { $0.id != newZone.id }
            modelContext.delete(newZone)
            return
        }
        dismiss()
    }
}

// MARK: - Drawing Canvas

struct DrawingCanvas: View {
    @Binding var points: [[Double]]
    @Binding var mode: ManualMapEditorView.DrawingMode
    @Binding var isDrawing: Bool
    @Binding var size: CGSize
    // G-7: zoom/pan state lives in the parent so the toolbar can drive it too.
    @Binding var zoom: CGFloat
    @Binding var pan: CGSize
    @Binding var panMode: Bool
    
    // Gesture baselines — captured when a gesture begins, applied per change.
    @State private var pinchActive = false
    @State private var pinchBaseZoom: CGFloat = 1
    @State private var pinchBasePan: CGSize = .zero
    @State private var panDragging = false
    @State private var panBase: CGSize = .zero
    
    var body: some View {
        GeometryReader { geometry in
            // G-7: pan mode swaps the one-finger gesture from tap/draw to pan.
            // Branching on the whole view (instead of a gesture ternary) keeps
            // the two opaque gesture types out of the same expression.
            if panMode {
                canvas
                    .gesture(panGesture(geometry))
                    .simultaneousGesture(pinchGesture(geometry))
            } else {
                canvas
                    .gesture(tapGesture(geometry))
                    // Freehand: drag to draw (much more natural than tap-tap-tap).
                    .gesture(mode == .freehand ? dragGesture(geometry) : nil)
                    // Pinch zooms in every mode (two fingers); one finger keeps drawing.
                    .simultaneousGesture(pinchGesture(geometry))
            }
        }
    }
    
    /// G-7: the drawing surface with the zoom/pan draw transform applied.
    ///
    /// §8.3 (code side): a SwiftUI `Canvas` is custom-drawn — VoiceOver sees
    /// one opaque surface with no children. Expose it as a single accessibility
    /// element with a state summary (active tool, points placed, zoom, pan
    /// mode) so screen-reader users know what the canvas holds and how it is
    /// transformed. The toolbar buttons around it remain individually
    /// accessible; this covers the drawing surface itself.
    @ViewBuilder
    private var canvas: some View {
        Canvas { context, size in
            self.size = size
            
            // G-7: zoom/pan applied as a draw transform. Points are stored
            // and interpreted in untransformed canvas space, so all save
            // math is untouched.
            context.translateBy(x: pan.width, y: pan.height)
            context.scaleBy(x: zoom, y: zoom)
            
            let rect = CGRect(origin: .zero, size: size)
            switch mode {
            case .rectangle:
                drawRectangle(context, rect)
            case .polygon:
                drawPolygon(context, rect)
            case .freehand:
                drawFreehand(context, rect)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Map drawing canvas"))
        .accessibilityValue(canvasAccessibilitySummary)
        .accessibilityHint(Text("Tap to place points. In freehand mode, drag to draw. Pinch to zoom."))
    }
    
    /// VoiceOver summary of the current drawing state (audit §8.3).
    private var canvasAccessibilitySummary: Text {
        let modeName: String
        switch mode {
        case .rectangle: modeName = String(localized: "Rectangle")
        case .polygon: modeName = String(localized: "Polygon")
        case .freehand: modeName = String(localized: "Freehand")
        }
        let placed = points.count
        let zoomPercent = Int((zoom * 100).rounded())
        if panMode {
            return Text("\(modeName) tool. \(placed) points placed. Zoom \(zoomPercent) percent. Panning: one finger moves the map.")
        }
        return Text("\(modeName) tool. \(placed) points placed. Zoom \(zoomPercent) percent.")
    }
    
    /// G-7: screen location → untransformed canvas location (inverse of the draw transform).
    private func toCanvas(_ location: CGPoint) -> CGPoint {
        CGPoint(x: (location.x - pan.width) / zoom,
                y: (location.y - pan.height) / zoom)
    }
    
    private func canvasPoint(_ x: CGFloat, _ y: CGFloat, height: CGFloat) -> [Double] {
        [Double(x), Double(height - y)]
    }
    
    /// G-7: one-finger pan, only attached in pan mode.
    private func panGesture(_ geometry: GeometryProxy) -> some Gesture {
        DragGesture(minimumDistance: 0).onChanged { value in
            if !panDragging {
                panDragging = true
                panBase = pan
            }
            pan = CGSize(width: panBase.width + value.translation.width,
                         height: panBase.height + value.translation.height)
        }
        .onEnded { _ in panDragging = false }
    }
    
    /// G-7: two-finger pinch, anchored at the canvas center (MagnifyGesture
    /// exposes no focal point). Clamped to 1×…5×.
    private func pinchGesture(_ geometry: GeometryProxy) -> some Gesture {
        MagnifyGesture().onChanged { value in
            if !pinchActive {
                pinchActive = true
                pinchBaseZoom = zoom
                pinchBasePan = pan
            }
            let newZoom = min(max(pinchBaseZoom * value.magnification, 1), 5)
            let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
            let world = CGPoint(x: (center.x - pinchBasePan.width) / pinchBaseZoom,
                                y: (center.y - pinchBasePan.height) / pinchBaseZoom)
            pan = CGSize(width: center.x - newZoom * world.x,
                         height: center.y - newZoom * world.y)
            zoom = newZoom
            if zoom <= 1.001 { zoom = 1; pan = .zero }
        }
        .onEnded { _ in pinchActive = false }
    }
    
    private func tapGesture(_ geometry: GeometryProxy) -> some Gesture {
        SpatialTapGesture().onEnded { value in
            let location = toCanvas(value.location)
            let point = canvasPoint(location.x, location.y, height: geometry.size.height)
            
            switch mode {
            case .rectangle:
                points = [point]  // Store one corner; completed on save
                isDrawing = true
            case .polygon:
                points.append(point)
            case .freehand:
                points.append(point)
            }
        }
    }
    
    private func dragGesture(_ geometry: GeometryProxy) -> some Gesture {
        DragGesture(minimumDistance: 0).onChanged { value in
            let location = toCanvas(value.location)
            let point = canvasPoint(location.x, location.y, height: geometry.size.height)
            if let last = points.last {
                let dx = point[0] - last[0]
                let dy = point[1] - last[1]
                if sqrt(dx*dx + dy*dy) > 5 {
                    points.append(point)
                }
            } else {
                points.append(point)
            }
            isDrawing = true
        }
    }
    
    private func drawRectangle(_ context: GraphicsContext, _ rect: CGRect) {
        guard !points.isEmpty else { return }
        
        var path = Path()
        path.move(to: CGPoint(x: CGFloat(points[0][0]), y: CGFloat(size.height - points[0][1])))
        path.addLine(to: CGPoint(x: CGFloat(rect.width), y: CGFloat(size.height - points[0][1])))
        path.addLine(to: CGPoint(x: CGFloat(rect.width), y: CGFloat(size.height - rect.height)))
        path.addLine(to: CGPoint(x: CGFloat(points[0][0]), y: CGFloat(size.height - rect.height)))
        path.closeSubpath()
        
        context.stroke(path, with: .color(Color.gardenPrimary), style: StrokeStyle(lineWidth: 2, dash: [5]))
    }
    
    private func drawPolygon(_ context: GraphicsContext, _ rect: CGRect) {
        guard points.count >= 2 else { return }
        
        var path = Path()
        for (i, point) in points.enumerated() {
            let p = CGPoint(x: CGFloat(point[0]), y: CGFloat(size.height - point[1]))
            if i == 0 {
                path.move(to: p)
            } else {
                path.addLine(to: p)
            }
        }
        path.closeSubpath()
        
        context.stroke(path, with: .color(Color.gardenPrimary), style: StrokeStyle(lineWidth: 2))
        context.fill(path, with: .color(Color.gardenPrimary.opacity(0.1)))
        
        // Draw points
        for point in points {
            let p = CGPoint(x: CGFloat(point[0]), y: CGFloat(size.height - point[1]))
            context.fill(Path(circle: p), with: .color(Color.gardenPrimary))
        }
    }
    
    private func drawFreehand(_ context: GraphicsContext, _ rect: CGRect) {
        guard points.count >= 2 else { return }
        
        var path = Path()
        for (i, point) in points.enumerated() {
            let p = CGPoint(x: CGFloat(point[0]), y: CGFloat(size.height - point[1]))
            if i == 0 {
                path.move(to: p)
            } else {
                path.addLine(to: p)
            }
        }
        
        context.stroke(path, with: .color(Color.gardenPrimary), style: StrokeStyle(lineWidth: 2))
    }
}

// MARK: - Helper extension

extension Path {
    init(circle center: CGPoint) {
        self.init { p in
            p.addEllipse(in: CGRect(x: center.x - 4, y: center.y - 4, width: 8, height: 8))
        }
    }
}

// G-9 (GUI audit 2026-12-17): seeded preview — see PreviewData in DesignSystem.swift.
#Preview {
    let container = PreviewData.container()
    let garden = container.flatMap(PreviewData.firstGarden(in:)) ?? Garden(name: "Preview Garden")
    ManualMapEditorView(garden: garden)
        .previewEnvironment(container)
}
