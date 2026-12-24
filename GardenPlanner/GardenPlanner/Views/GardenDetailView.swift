import SwiftUI
import SwiftData

// MARK: - Garden Detail View

struct GardenDetailView: View {
    let garden: Garden
    @Environment(\.modelContext) private var modelContext
    @AppStorage("selectedTab") private var selectedTab = "garden"
    @State private var showingScanner = false
    @State private var showingZoneEditor = false
    @State private var editingZone: SurfaceZone?
    @State private var plantToDelete: PlantInstance?
    @State private var showPlantDeleteConfirm = false
    
    var body: some View {
        List {
            summarySection
            
            Section("Info") {
                Text(garden.name)
                    .font(.headline)
                
                if !garden.details.isEmpty {
                    Text(garden.details)
                }
                
                if let profile = garden.profile {
                    HStack {
                        Text("USDA Zone")
                        Spacer()
                        Text(profile.usdaZone)
                            .foregroundStyle(.secondary)
                    }
                    
                    HStack {
                        Text("Location")
                        Spacer()
                        Text(profile.location ?? "—")
                            .foregroundStyle(.secondary)
                    }
                    
                    HStack {
                        Text("Frost date (last)")
                        Spacer()
                        Text(profile.lastFrostDate ?? "—")
                            .foregroundStyle(.secondary)
                    }
                    
                    HStack {
                        Text("Frost date (first)")
                        Spacer()
                        Text(profile.firstFrostDate ?? "—")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            
            Section("Zones") {
                if (garden.surfaceZones ?? []).isEmpty {
                    Text("No zones yet. Create a scan or add manually.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(garden.surfaceZones ?? []) { zone in
                        HStack {
                            zoneTypeIcon(zone.surfaceType)
                            Text(zone.name ?? "Unnamed")
                            Spacer()
                            Text(zone.surfaceType.rawValue)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        // GUI #4: tap a zone to edit it (same pattern as the Layout tab).
                        .onTapGesture {
                            editingZone = zone
                            showingZoneEditor = true
                        }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint("Opens the zone editor")
                    }
                }
            }
            
            Section("Plants") {
                if (garden.plantInstances ?? []).isEmpty {
                    Text("No plants placed yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(garden.plantInstances ?? []) { plant in
                        Text(plant.variety?.name ?? "Unknown plant")
                            // GUI #7/#8: plants previously had no delete path at all.
                            .contextMenu {
                                Button("Delete Plant", role: .destructive) {
                                    plantToDelete = plant
                                    showPlantDeleteConfirm = true
                                }
                            }
                    }
                }
            }
            
            Section("Scans") {
                if (garden.scans ?? []).isEmpty {
                    Text("No scans yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach((garden.scans ?? []).sorted { $0.capturedDate > $1.capturedDate }) { scan in
                        NavigationLink {
                            ScanDetailView(scan: scan, garden: garden)
                        } label: {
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
                                Text(ScanZoneFactory.zoneExists(for: scan, in: garden) ? "Zone" : "View")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            if let diff = seasonDiff {
                Section("Season diff") {
                    HStack {
                        Image(systemName: diff.grew ? "arrow.up.right" : "arrow.down.right")
                            .foregroundStyle(diff.grew ? .green : .orange)
                        Text("Yard boundary \(diff.grew ? "grew" : "shrank") by \(diff.text) since last scan")
                    }
                    Text("\(garden.plantInstances?.count ?? 0) plants in this garden")
                        .font(Font.gardenCaption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(garden.name)
        .sheet(isPresented: $showingScanner) {
            ScanCaptureView(garden: garden)
        }
        .sheet(isPresented: $showingZoneEditor) {
            SurfaceZoneEditorView(zone: editingZone, garden: garden)
        }
        .confirmationDialog(
            "Delete this plant?",
            isPresented: $showPlantDeleteConfirm,
            presenting: plantToDelete
        ) { plant in
            Button("Delete", role: .destructive) {
                modelContext.delete(plant)
                UINotificationFeedbackGenerator().notificationOccurred(.warning)
            }
        } message: { _ in
            Text("This cannot be undone.")
        }
    }
    
    // MARK: - Summary header (GUI improvement #4)
    
    @ViewBuilder
    private var summarySection: some View {
        let report = GardenHealthService.report(for: garden)
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 18) {
                    statBlock(value: "\(garden.surfaceZones?.count ?? 0)", label: "zones")
                    statBlock(value: "\(garden.plantInstances?.count ?? 0)", label: "plants")
                    statBlock(value: (garden.profile?.units ?? .metric).areaString(garden.totalArea), label: "total area")
                }
                
                HStack(spacing: 8) {
                    Image(systemName: "heart.shape")
                        .foregroundStyle(scoreColor(report.score))
                        .accessibilityHidden(true)
                    Text("Health score \(report.score)/100 — \(report.grade)")
                        .font(.subheadline)
                    Spacer()
                }
                Text(report.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                
                HStack(spacing: 10) {
                    Button {
                        showingScanner = true
                    } label: {
                        Label("Scan Yard", systemImage: "scan")
                    }
                    Button {
                        editingZone = nil
                        showingZoneEditor = true
                    } label: {
                        Label("Add Zone", systemImage: "plus.circle")
                    }
                    Button {
                        GardenSelection.save(garden)
                        selectedTab = "layout"
                    } label: {
                        Label("Layout", systemImage: "square.grid.2x2")
                    }
                }
                .buttonStyle(.bordered)
                .font(.caption)
            }
            .padding(.vertical, 4)
        }
    }
    
    private func statBlock(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.title3.bold())
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
    
    private func scoreColor(_ score: Int) -> Color {
        switch score {
        case 85...: return .gardenSuccess
        case 60..<85: return .yellow
        default: return .gardenWarning
        }
    }
    
    /// Compare the two most recent scans' boundary areas to surface how the
    // yard changed since the last scan (nil unless two boundary-carrying scans
    // differ by at least 1 m²).
    private var seasonDiff: (text: String, grew: Bool)? {
        let scans = garden.scans ?? []
        guard scans.count >= 2 else { return nil }
        let sorted = scans.sorted { $0.capturedDate < $1.capturedDate }
        // Explicit indexing — the guard above guarantees ≥2 scans, but a force
        // unwrap here would turn a future edit that moves the guard into a crash
        // (audit §5.6).
        let newer = sorted[sorted.count - 1]
        let older = sorted[sorted.count - 2]
        guard let a = newer.boundaryArea, let b = older.boundaryArea, abs(a - b) >= 1.0 else { return nil }
        return (String(format: "%.0f m²", abs(a - b)), a > b)
    }

    private func zoneTypeIcon(_ type: SurfaceZoneType) -> Image {
        switch type {
        case .gardenBed: return Image(systemName: "leaf.fill")
        case .raisedBed: return Image(systemName: "rectangle.on.rectangle")
        case .concrete: return Image(systemName: "square.fill")
        case .path: return Image(systemName: "square.split.2x2")
        case .lawn: return Image(systemName: "mountain.fill")
        case .water: return Image(systemName: "water.waves")
        case .other: return Image(systemName: "questionmark.circle.fill")
        }
    }
}

