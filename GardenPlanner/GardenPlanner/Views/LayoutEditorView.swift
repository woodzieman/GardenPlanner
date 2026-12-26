import SwiftData
import SwiftUI
import UIKit

/// Surface zone editor — paint zones on a map (LiDAR scan or manual).
/// Supports surface type assignment, light/wetness sliders, SFG grid,
//  row spacing, and manual drawing tools.

struct LayoutEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Garden.name) private var gardens: [Garden]

    @AppStorage(GardenSelection.storageKey) private var selectedGardenId = ""
    @State private var editingZone: SurfaceZone?
    @State private var pendingZoneDeletes: [SurfaceZone] = []
    @State private var showZoneDeleteConfirm = false
    @State private var pendingPlantDeletes: [PlantInstance] = []
    @State private var showPlantDeleteConfirm = false
    @State private var showingZoneEditor = false
    @State private var showingManualEditor = false
    @State private var showingScanner = false
    @State private var shareURL: URL?

    // G-2: map thumbnail grows with Dynamic Type instead of clipping.
    @ScaledMetric(relativeTo: .body) private var thumbnailHeight: CGFloat = 150

    /// Garden currently being edited — follows the shared selection (GUI #1)
    /// and falls back to the first garden.
    private var currentGarden: Garden? {
        gardens.first { $0.id.uuidString == selectedGardenId } ?? gardens.first
    }

    var body: some View {
        NavigationStack {
            if let garden = currentGarden {
                gardenEditor(garden)
            } else {
                ContentUnavailableView(
                    "No garden selected",
                    systemImage: "leaf.fill",
                    description: Text("Create a garden or select one from the Gardens tab.")
                )
            }
        }
        // Audit §A2/§A5: cap content width on iPad / landscape.
        .maxContentWidth()
    }

    private func gardenEditor(_ garden: Garden) -> some View {
        List {
            // G-6 (GUI audit): the Layout tab listed zones/plants with no visual
            // of the garden itself. Lightweight Canvas thumbnail up top, sharing
            // the exporter's world-space mapping.
            Section("Map Preview") {
                GardenMapThumbnail(garden: garden)
                    .frame(height: thumbnailHeight)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 4, trailing: 16))
                Text(
                    "Zones are drawn to scale. Warnings on plant dots mean a light/wetness mismatch — tap the zone row to adjust."
                )
                .font(.caption2)
                .foregroundStyle(.secondary)
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 8, trailing: 16))
            }

            // Surface zones section
            Section("Surface Zones") {
                if (garden.surfaceZones ?? []).isEmpty {
                    Text("No zones yet. Start with a scan or add manually.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(garden.surfaceZones ?? []) { zone in
                        // G-3: a bare .onTapGesture row is invisible to VoiceOver
                        // as actionable — a Button gets the trait and double-tap
                        // activation for free.
                        Button {
                            editingZone = zone
                            showingZoneEditor = true
                        } label: {
                            zoneRow(zone, in: garden)
                        }
                        .buttonStyle(.plain)
                        // G-13: match Tasks/Reminders — long-press Delete routes
                        // through the same confirmation dialog as swipe.
                        .contextMenu {
                            Button("Delete Zone", role: .destructive) {
                                pendingZoneDeletes = [zone]
                                showZoneDeleteConfirm = true
                            }
                        }
                    }
                    .onDelete { indexSet in
                        // GUI #8: zone deletion used to be instant and silent.
                        pendingZoneDeletes = indexSet.compactMap { (garden.surfaceZones ?? [])[safe: $0] }
                        if !pendingZoneDeletes.isEmpty { showZoneDeleteConfirm = true }
                    }
                }

                // Add zone buttons
                Button {
                    showingManualEditor = true
                } label: {
                    Label("Add Zone Manually", systemImage: "plus.circle")
                }
                .accessibilityLabel("Add a new surface zone manually")

                #if os(iOS)
                    Button {
                        showingScanner = true
                    } label: {
                        Label("Scan with LiDAR", systemImage: "scan")
                            .foregroundStyle(.blue)
                    }
                    .accessibilityLabel("Scan garden surface using LiDAR camera")
                #endif
            }

            // Saved scans: a scan alone is not a garden area — offer to
            // turn its boundary into an editable zone (ScanZoneFactory).
            if !(garden.scans ?? []).isEmpty {
                Section("Scans") {
                    ForEach((garden.scans ?? []).sorted { $0.capturedDate > $1.capturedDate }) { scan in
                        HStack {
                            Image(systemName: "scan")
                                .foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(scan.capturedDate, style: .date)
                                if let area = scan.boundaryArea {
                                    Text((garden.profile?.units ?? .metric).areaString(area))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if ScanZoneFactory.zoneExists(for: scan, in: garden) {
                                Label("Zone", systemImage: "checkmark")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                Button("Make Zone") {
                                    _ = ScanZoneFactory.createZone(from: scan, in: garden, context: modelContext)
                                }
                                .disabled(scan.boundaryArea == nil)
                            }
                        }
                    }
                }
            }

            // Plant instances section
            Section("Planted") {
                if (garden.plantInstances ?? []).isEmpty {
                    Text("No plants placed yet. Tap a zone to plant.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(garden.plantInstances ?? []) { plant in
                        HStack {
                            Text(plant.variety?.name ?? plant.varietyName)
                            Spacer()

                            if plant.isWarning {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .accessibilityLabel("Needs attention")
                                    .foregroundStyle(Color.gardenWarning)
                                    .font(.caption)
                            }

                            Text(plant.status.rawValue.capitalized)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        // GUI #7: planted rows previously had no actions at all.
                        .contextMenu {
                            Button("Delete Plant", role: .destructive) {
                                pendingPlantDeletes = [plant]
                                showPlantDeleteConfirm = true
                            }
                        }
                    }
                }
            }

            // Garden info
            Section("Garden Info") {
                Text("Total area: \((garden.profile?.units ?? .metric).areaString(garden.totalArea))")
                Text("Plantable area: \((garden.profile?.units ?? .metric).areaString(garden.plantableArea))")
                Text("Plantable zones: \(garden.plantableZoneCount)")
                Text("Plants placed: \(garden.plantCount)")
            }
        }
        .toolbar {
            // GUI #1: the Layout tab used to silently edit `gardens.first`.
            if !gardens.isEmpty {
                ToolbarItem(placement: .navigationBarLeading) {
                    gardenPickerMenu
                }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                exportToolbar(garden)
            }
        }
        .sheet(isPresented: $showingZoneEditor) {
            SurfaceZoneEditorView(zone: editingZone, garden: garden)
        }
        .sheet(isPresented: $showingManualEditor) {
            ManualMapEditorView(garden: garden)
        }
        .sheet(isPresented: $showingScanner) {
            ScanCaptureView(garden: garden)
        }
        // GUI #8: confirm destructive deletes.
        .confirmationDialog(
            "Delete \(pendingZoneDeletes.count) zone\(pendingZoneDeletes.count == 1 ? "" : "s")?",
            isPresented: $showZoneDeleteConfirm
        ) {
            Button("Delete", role: .destructive) {
                for zone in pendingZoneDeletes {
                    modelContext.delete(zone)
                }
                pendingZoneDeletes = []
                UINotificationFeedbackGenerator().notificationOccurred(.warning)
            }
            Button("Cancel", role: .cancel) { pendingZoneDeletes = [] }
        } message: {
            Text("This cannot be undone.")
        }
        .confirmationDialog(
            "Delete this plant?",
            isPresented: $showPlantDeleteConfirm,
            presenting: pendingPlantDeletes.first
        ) { plant in
            Button("Delete", role: .destructive) {
                modelContext.delete(plant)
                pendingPlantDeletes = []
                UINotificationFeedbackGenerator().notificationOccurred(.warning)
            }
            Button("Cancel", role: .cancel) { pendingPlantDeletes = [] }
        } message: { _ in
            Text("This cannot be undone.")
        }
    }

    /// Garden switcher (GUI #1).
    private var gardenPickerMenu: some View {
        Menu {
            ForEach(gardens) { garden in
                Button {
                    selectedGardenId = garden.id.uuidString
                    GardenSelection.save(garden)
                } label: {
                    Label(garden.name, systemImage: garden.id == currentGarden?.id ? "checkmark" : "leaf")
                }
            }
        } label: {
            Label(currentGarden?.name ?? "Select garden", systemImage: "leaf.fill")
        }
    }

    private func zoneRow(_ zone: SurfaceZone, in garden: Garden) -> some View {
        HStack(spacing: 8) {
            Image(systemName: zoneTypeIcon(zone.surfaceType))
                .accessibilityLabel("\(zone.surfaceType.rawValue) surface")
                .font(.title3)
                .foregroundStyle(Color(hexString: zone.surfaceType.colorHex))

            Text(zone.name ?? zone.surfaceType.rawValue)
                .font(.body)

            Spacer()

            // Show a warning badge if any plant in this zone has light/wetness issues.
            let warnings = (garden.plantInstances ?? []).count(where: { $0.zone?.id == zone.id && $0.isWarning })
            if warnings > 0 {
                Image(systemName: "exclamationmark.triangle.fill")
                    .accessibilityLabel("\(warnings) plant warning(s)")
                    .foregroundStyle(Color.gardenWarning)
            }

            Text((garden.profile?.units ?? .metric).areaString(zone.area))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func exportToolbar(_ garden: Garden) -> some View {
        // Two different concrete view types (ShareLink vs Menu) → unify with AnyView.
        if let shareURL {
            AnyView(ShareLink(item: shareURL) {
                Label("Export", systemImage: "square.and.arrow.up")
            })
        } else {
            AnyView(Menu {
                Button("Export as PDF…") { saveExport(garden: garden, format: .pdf) }
                Button("Export as PNG…") { saveExport(garden: garden, format: .png) }
            } label: {
                Label("Export", systemImage: "square.and.arrow.up")
            })
        }
    }

    @MainActor
    private func saveExport(garden: Garden, format: GardenMapExporter.Format) {
        guard let data = GardenMapExporter.data(for: garden, format: format) else { return }
        let url = GardenMapExporter.tempFileURL(format: format)
        do {
            try data.write(to: url)
            shareURL = url
        } catch {
            shareURL = nil
        }
    }

    private func zoneTypeIcon(_ type: SurfaceZoneType) -> String {
        switch type {
        case .gardenBed: "leaf.fill"
        case .raisedBed: "rectangle.on.rectangle"
        case .concrete: "square.fill"
        case .path: "square.split.2x2"
        case .lawn: "mountain.fill"
        case .water: "water.waves"
        case .other: "questionmark.circle.fill"
        }
    }
}

// G-9 (GUI audit 2026-12-17): seeded preview — see PreviewData in DesignSystem.swift.
#Preview {
    LayoutEditorView()
        .previewEnvironment()
}
