import SwiftUI
import SwiftData
import ARKit

@main
struct GardenPlannerApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .task {
                    AppState.checkLiDARCapability()
                }
        }
        .modelContainer(Self.modelContainer)
    }
}

// MARK: - SwiftData + CloudKit

extension GardenPlannerApp {
    /// A single CloudKit-enabled container that syncs *all* models to each user's
    /// private CloudKit database — full-content sync. This replaces the old
    /// garden-names-only SyncRepository (see CODE_AUDIT §5.1/§5.6).
    static let modelContainer: ModelContainer = {
        // `cloudKitDatabase: .private(...)` opts every registered model into automatic
        // CloudKit sync against the app's own private database (no public account).
        let config = ModelConfiguration(cloudKitDatabase: .private("iCloud.com.josephwoods.GardenPlanner"))
        do {
            return try ModelContainer(
                for: Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
                SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
                HarvestRecord.self, PlanBlock.self,
                configurations: config
            )
        } catch {
            // Never crash-loop at launch (audit 2026-12-16 §3.2). Degrade to a
            // local-only store: iCloud sync stops working, but the app keeps
            // running and local data is intact for when sync is fixed.
            NSLog("GardenPlanner: CloudKit container failed (\(error.localizedDescription)) — falling back to local-only storage")
            do {
                return try ModelContainer(
                    for: Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
                    SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
                    HarvestRecord.self, PlanBlock.self
                )
            } catch {
                // A genuinely corrupt/unbuildable local store is unrecoverable.
                fatalError("Failed to build local ModelContainer: \(error.localizedDescription)")
            }
        }
    }()
}

// MARK: - Root Navigation

struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    
    var body: some View {
        if hasCompletedOnboarding {
            MainTabView()
        } else {
            OnboardingView()
        }
    }
}

// MARK: - Main Tab Bar

struct MainTabView: View {
    @AppStorage("selectedTab") private var selectedTab = "garden"
    @Environment(\.modelContext) private var modelContext
    
    var body: some View {
        TabView(selection: $selectedTab) {
            GardenListView()
                .tabItem {
                    Label("Gardens", systemImage: "leaf.fill")
                }
                .tag("garden")
            
            PlantListView()
                .tabItem {
                    Label("Plants", systemImage: "seedling.fill")
                }
                .tag("plants")
            
            LayoutEditorView()
                .tabItem {
                    Label("Layout", systemImage: "square.grid.2x2.fill")
                }
                .tag("layout")

            PlanLibraryView()
                .tabItem {
                    Label("Plans", systemImage: "stack.3d.fill")
                }
                .tag("plans")
            
            TrackView()
                .tabItem {
                    Label("Track", systemImage: "calendar.badge.clock")
                }
                .tag("track")
            
            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gear")
                }
                .tag("settings")
        }
        .onAppear {
            // Populate the plan-block library once per store. Seeding is
            // idempotent and CloudKit-aware (audit 2026-12-16 §3.3): it checks
            // the store contents, not a per-device flag, so a second device
            // that receives the synced library does not seed duplicates.
            PlanBlock.seedIfNeeded(modelContext)
        }
    }
}

// MARK: - Garden List View

struct GardenListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Garden.name) private var gardens: [Garden]
    @State private var showingAddGarden = false
    
    var body: some View {
        NavigationStack {
            List {
                if gardens.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "leaf.fill")
                            .font(.system(size: 48))
                            .foregroundStyle(.secondary)
                        
                        Text("No gardens yet")
                            .font(.title2)
                            .fontWeight(.semibold)
                        
                        Text("Tap + to create your first garden")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 60)
                }
                
                ForEach(gardens) { garden in
                    NavigationLink {
                        GardenDetailView(garden: garden)
                    } label: {
                        gardenRow(garden)
                    }
                }
            }
            .navigationTitle("My Gardens")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        showingAddGarden = true
                    } label: {
                        Image(systemName: "plus")
                            .accessibilityLabel("Create a new garden")
                    }
                }
            }
            .sheet(isPresented: $showingAddGarden) {
                AddGardenSheet()
            }
        }
    }
    
    private func gardenRow(_ garden: Garden) -> some View {
        HStack(spacing: 12) {
            Image(systemName: garden.surfaceZones.isEmpty ? "square.dashed" : "leaf.fill")
                .accessibilityLabel(garden.surfaceZones.isEmpty ? "Garden with no zones" : "Garden with \(garden.surfaceZones.count) zones")
                .font(.title3)
                .foregroundStyle(.green)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(garden.name)
                    .font(.body)
                    .fontWeight(.medium)
                
                if !garden.details.isEmpty {
                    Text(garden.details)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                
                HStack(spacing: 8) {
                    Text("\(garden.surfaceZones.count) zones")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    
                    Text("·")
                        .foregroundStyle(.secondary)
                    
                    Text(garden.profile?.usdaZone ?? "—")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            
            Spacer()
            
            if let lastScan = garden.lastScanDate {
                Text(lastScan, style: .date)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Add Garden Sheet

struct AddGardenSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var name = ""
    @State private var descriptionText = ""
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Garden Details") {
                    TextField("Name", text: $name)
                    TextField("Description (optional)", text: $descriptionText)
                }
                
                Section("Location") {
                    TextField("Address or ZIP code", text: .constant("Auto-detected"))
                        .disabled(true)
                    
                    Text("Location is set during onboarding")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("New Garden")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        let garden = Garden(name: name, details: descriptionText)
                        modelContext.insert(garden)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

// MARK: - Garden Detail View

struct GardenDetailView: View {
    let garden: Garden
    
    var body: some View {
        List {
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
                if garden.surfaceZones.isEmpty {
                    Text("No zones yet. Create a scan or add manually.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(garden.surfaceZones) { zone in
                        HStack {
                            zoneTypeIcon(zone.surfaceType)
                            Text(zone.name ?? "Unnamed")
                            Spacer()
                            Text(zone.surfaceType.rawValue)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            
            Section("Plants") {
                if garden.plantInstances.isEmpty {
                    Text("No plants placed yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(garden.plantInstances) { plant in
                        Text(plant.variety?.name ?? "Unknown plant")
                    }
                }
            }
            
            Section("Scans") {
                if garden.scans.isEmpty {
                    Text("No scans yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(garden.scans) { scan in
                        Text(scan.capturedDate, style: .date)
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
                    Text("\(garden.plantInstances.count) plants in this garden")
                        .font(Font.gardenCaption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(garden.name)
    }
    
    /// Compare the two most recent scans' boundary areas to surface how the
    // yard changed since the last scan (nil unless two boundary-carrying scans
    // differ by at least 1 m²).
    private var seasonDiff: (text: String, grew: Bool)? {
        let scans = garden.scans
        guard scans.count >= 2 else { return nil }
        let sorted = scans.sorted { $0.capturedDate < $1.capturedDate }
        let newer = sorted.last!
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

// MARK: - Supporting Types

enum UnitSystem: String, CaseIterable, Codable {
    case metric = "Metric (m, cm)"
    case imperial = "Imperial (ft, in)"
}

extension UnitSystem {
    /// Format an area for display in the user's unit system.
    /// (Audit 2026-12-16 §4.2: imperial was promised in onboarding but only
    /// SeasonHistory honored it; garden measurements now follow the profile.)
    func areaString(_ squareMeters: Double) -> String {
        switch self {
        case .imperial: return String(format: "%.0f ft²", squareMeters * 10.7639)
        case .metric:   return String(format: "%.1f m²", squareMeters)
        }
    }

    /// Format a length for display in the user's unit system.
    func lengthString(_ meters: Double) -> String {
        switch self {
        case .imperial: return String(format: "%.0f ft", meters * 3.28084)
        case .metric:   return String(format: "%.0f m", meters)
        }
    }
}

struct AppState {
    static func checkLiDARCapability() {
        #if os(iOS)
        let arSupported = ARWorldTrackingConfiguration.isSupported
        let depthAvailable = arSupported && ARWorldTrackingConfiguration.supportsFrameSemantics([.sceneDepth])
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
