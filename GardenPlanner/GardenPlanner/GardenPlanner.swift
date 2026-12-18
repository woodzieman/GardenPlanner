import SwiftUI
import SwiftData
import ARKit
import UIKit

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
    /// What building the container actually produced: the store plus which
    /// degradation tiers tripped along the way. Computed ONCE at first
    /// access and read by `AppState` as pure computed properties (audit
    /// §E3 — no mutable global, no `nonisolated(unsafe)`).
    struct ContainerSetup {
        let container: ModelContainer
        /// CloudKit container failed → local-only storage (GUI #18).
        let cloudKitDegraded: Bool
        /// Even on-disk stores failed → in-memory, session-only (audit §E2).
        let storageDegraded: Bool
    }

    /// A single CloudKit-enabled container that syncs *all* models to each user's
    /// private CloudKit database — full-content sync. This replaces the old
    /// garden-names-only SyncRepository (see CODE_AUDIT §5.1/§5.6).
    static let containerSetup: ContainerSetup = {
        // `cloudKitDatabase: .private(...)` opts every registered model into automatic
        // CloudKit sync against the app's own private database (no public account).
        let config = ModelConfiguration(cloudKitDatabase: .private("iCloud.com.josephwoods.GardenPlanner"))
        do {
            return ContainerSetup(
                container: try ModelContainer(
                    for: Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
                    SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
                    HarvestRecord.self, PlanBlock.self,
                    configurations: config
                ),
                cloudKitDegraded: false,
                storageDegraded: false
            )
        } catch {
            // Never crash-loop at launch (audit 2026-12-16 §3.2). Degrade to a
            // local-only store: iCloud sync stops working, but the app keeps
            // running and local data is intact for when sync is fixed.
            // GUI #18: surface the fallback instead of failing silently — the
            // Gardens tab banner and Settings → Sync read this flag.
            NSLog("GardenPlanner: CloudKit container failed (\(error.localizedDescription)) — falling back to local-only storage")
            do {
                return ContainerSetup(
                    container: try ModelContainer(
                        for: Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
                        SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
                        HarvestRecord.self, PlanBlock.self
                    ),
                    cloudKitDegraded: true,
                    storageDegraded: false
                )
            } catch {
                // The failed CloudKit attempt can leave default.store carrying
                // metadata that re-triggers the same validation on every open
                // (reproduced 2026-12-16 on a fresh simulator install — the
                // plain fallback then crashed too). Isolate the fallback in its
                // own store file so the app always launches. default.store stays
                // on disk untouched and is reclaimed once the CloudKit schema
                // issue (HANDOFF top priority) is fixed.
                NSLog("GardenPlanner: default store unusable (\(error.localizedDescription)) — creating isolated fallback store")
                do {
                    return ContainerSetup(
                        container: try ModelContainer(
                            for: Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
                            SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
                            HarvestRecord.self, PlanBlock.self,
                            configurations: ModelConfiguration("LocalFallback", cloudKitDatabase: .none)
                        ),
                        cloudKitDegraded: true,
                        storageDegraded: false
                    )
                } catch {
                    // Tier 4 (audit §E2): in-memory store. Building an
                    // `isStoredInMemoryOnly` container does no disk or CloudKit
                    // I/O, so this tier cannot fail in practice — a degraded
                    // (session-only) app with a visible banner beats the old
                    // crash-loop-at-launch.
                    NSLog("GardenPlanner: local stores unusable (\(error.localizedDescription)) — falling back to in-memory storage; data will NOT persist")
                    do {
                        return ContainerSetup(
                            container: try ModelContainer(
                                for: Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
                                SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
                                HarvestRecord.self, PlanBlock.self,
                                configurations: ModelConfiguration(isStoredInMemoryOnly: true)
                            ),
                            cloudKitDegraded: true,
                            storageDegraded: true
                        )
                    } catch {
                        // Unreachable: an in-memory container has no I/O to
                        // fail on. If SwiftData itself is broken, no
                        // configuration would have worked — surface the launch
                        // failure once instead of looping.
                        fatalError("ModelContainer unavailable even in-memory: \(error.localizedDescription)")
                    }
                }
            }
        }
    }()

    static let modelContainer: ModelContainer = containerSetup.container
}

// MARK: - Root Navigation

struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Garden.name) private var gardens: [Garden]
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    var body: some View {
        Group {
            if hasCompletedOnboarding {
                MainTabView()
            } else {
                OnboardingView()
            }
        }
        .task {
            AppState.checkLiDARCapability()
            await pollWeatherReminders()
        }
        // Daily weather poll: refresh whenever the app returns to the
        // foreground. ForecastStore no-ops while its cached outlook is under
        // 12 h old, so this is cheap; notifications for the days ahead are
        // re-scheduled from whatever the latest poll produced.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await pollWeatherReminders() }
        }
    }

    private func pollWeatherReminders() async {
        guard hasCompletedOnboarding else { return }
        _ = await ReminderCoordinator.run(modelContext: modelContext, gardens: gardens)
    }
}

// MARK: - Main Tab Bar

struct MainTabView: View {
    @AppStorage("selectedTab") private var selectedTab = "garden"
    @Environment(\.modelContext) private var modelContext
    @Query private var tasks: [TaskItem]
    /// @Observable singleton (audit §4.2/§8.1) — plain reference; `body` tracks
    /// `dueTodayCount` through it automatically.
    private let reminderStatus = ReminderStatus.shared
    
    /// GUI #3: overdue-task count surfaced on the Track tab icon.
    /// Audit §7.4 accepted as-is: `tasks` is an in-memory @Query fetch, so
    /// this is an O(n) scan over dozens of rows at render time only — see
    /// the note in TrackView.dueTaskCount.
    private var overdueTaskCount: Int {
        let today = Calendar.current.startOfDay(for: Date())
        return tasks.filter { !$0.completed && $0.dueDate < today }.count
    }

    /// Overdue tasks + weather reminders due today (sowing, hardening off,
    /// transplanting, frost protection).
    private var trackBadgeCount: Int {
        overdueTaskCount + reminderStatus.dueTodayCount
    }
    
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
                .badge(trackBadgeCount)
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
        // Audit §B6: the degraded-service banners live at the tab-root level
        // so every tab shows them (previously pinned to the Gardens tab only,
        // hiding sync-off / storage-degraded from Plants/Layout/Track/Settings).
        .safeAreaInset(edge: .top, spacing: 0) {
            if AppState.storageDegraded {
                // Audit §E2: session-only storage — say so plainly.
                StorageDegradedBanner()
            } else if AppState.cloudKitSyncDegraded {
                CloudKitDegradedBanner()
            }
            if PlantDatabaseService.isDegraded {
                PlantDatabaseDegradedBanner()
            }
        }
    }
}

// MARK: - Garden List View

struct GardenListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Garden.name) private var gardens: [Garden]
    @Query private var scans: [Scan]
    @Query private var plantInstances: [PlantInstance]
    @Query private var tasks: [TaskItem]
    @State private var showingAddGarden = false
    @State private var gardenToDelete: Garden?
    @State private var showDeleteGardenConfirm = false
    @AppStorage("nextStepsCardDismissed") private var nextStepsCardDismissed = false
    @AppStorage("selectedTab") private var selectedTab = "garden"
    
    var body: some View {
        NavigationStack {
            List {
                if gardens.isEmpty {
                    // GUI #17: standard empty state that teaches the first action.
                    ContentUnavailableView {
                        Label("No gardens yet", systemImage: "leaf.fill")
                    } description: {
                        Text("Create your first garden to start planning beds, plants, and tasks.")
                    } actions: {
                        Button("Create Garden") { showingAddGarden = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    if !nextStepsCardDismissed {
                        nextStepsSection
                    }
                    
                    ForEach(gardens) { garden in
                        NavigationLink {
                            GardenDetailView(garden: garden)
                        } label: {
                            gardenRow(garden)
                        }
                        // GUI #7: rows had no long-press actions.
                        .contextMenu {
                            Button("Delete Garden…", role: .destructive) {
                                gardenToDelete = garden
                                showDeleteGardenConfirm = true
                            }
                        }
                    }
                }
            }
            // GUI #8: deleting a garden is irreversible — confirm first.
            .confirmationDialog(
                "Delete “\(gardenToDelete?.name ?? "")”?",
                isPresented: $showDeleteGardenConfirm,
                presenting: gardenToDelete
            ) { garden in
                Button("Delete", role: .destructive) {
                    modelContext.delete(garden)
                    UINotificationFeedbackGenerator().notificationOccurred(.warning)
                }
            } message: { _ in
                Text("This cannot be undone.")
            }
            // Degraded-service banners live at the tab-root level
            // (MainTabView) so they show on every tab — see audit §B6.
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
        // Audit §A2: cap content at a comfortable measure on iPad / landscape.
        .maxContentWidth()
    }
    
    // MARK: - Next steps card (GUI improvement #20)

    @ViewBuilder
    private var nextStepsSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Next steps")
                        .font(.subheadline.bold())
                    Spacer()
                    Button {
                        nextStepsCardDismissed = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Dismiss next steps")
                    }
                    .buttonStyle(.plain)
                }
                nextStepRow(done: !scans.isEmpty, text: "Scan or draw your first yard")
                nextStepRow(done: !plantInstances.isEmpty, text: "Place plants in your beds")
                Button {
                    selectedTab = "track"
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: tasks.isEmpty ? "circle" : "checkmark.circle.fill")
                            .foregroundStyle(tasks.isEmpty ? Color.secondary : Color.gardenSuccess)
                        Text("See what's due this week")
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 4)
        }
    }

    private func nextStepRow(done: Bool, text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(done ? Color.gardenSuccess : Color.secondary)
                .accessibilityLabel(done ? "Done: \(text)" : "To do: \(text)")
            Text(text)
            Spacer()
        }
    }

    private func gardenRow(_ garden: Garden) -> some View {
        HStack(spacing: 12) {
            Image(systemName: (garden.surfaceZones ?? []).isEmpty ? "square.dashed" : "leaf.fill")
                .accessibilityLabel((garden.surfaceZones ?? []).isEmpty ? "Garden with no zones" : "Garden with \(garden.surfaceZones?.count ?? 0) zones")
                .font(.title3)
                .foregroundStyle(Color.gardenPrimary)
            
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
                    Text("\(garden.surfaceZones?.count ?? 0) zones")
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
        // GUI #11: read the whole row as one VoiceOver element.
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Add Garden Sheet

struct AddGardenSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var name = ""
    @State private var descriptionText = ""
    /// TestFlight report 2026-12-17: "when I make a garden it isn't saved".
    /// The old flow inserted the garden and relied on silent autosave — a save
    /// that failed (or never flushed) lost it with no signal. Save explicitly
    /// and surface any failure instead of dismissing into a garden that doesn't
    /// exist on disk.
    @State private var showSaveError = false
    @State private var saveErrorMessage = ""
    /// Existing gardens, so a new garden can clone the user's real setup
    /// (zone / frost dates / units / household size) instead of shipping
    /// default USDA-zone-5 settings. Audit §B4.
    @Query(sort: \Garden.name) private var gardens: [Garden]
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Garden Details") {
                    TextField("Name", text: $name)
                    TextField("Description (optional)", text: $descriptionText)
                }
                
                // GUI #5: the old "Auto-detected" location field was a dead,
                // disabled control — location lives in onboarding / Settings.
                Section {
                    Text("Set your location in Settings → Edit Profile so weather and watering plans work.")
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
                        createGarden()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .alert("Couldn't save garden", isPresented: $showSaveError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(saveErrorMessage)
            }
        }
    }
    
    /// Insert → save → select, with the save made explicit and its failure made
    /// visible. On failure the unpersisted garden is removed from the context so
    /// "Create" can be retried cleanly.
    private func createGarden() {
        let garden = Garden(name: name, details: descriptionText)
        // Audit §B4: clone the shared setup (zone/frost dates/units/household
        // size) from an existing garden — a second garden that silently ran
        // on USDA-zone-5 defaults would give wrong planting dates. Location is
        // deliberately NOT cloned: it belongs to the profile of the first
        // garden and is edited in Settings → Edit Profile.
        if let existing = gardens.first?.profile {
            let clone = Profile(
                usdaZone: existing.usdaZone,
                lastFrostDate: existing.lastFrostDate,
                firstFrostDate: existing.firstFrostDate,
                householdSize: existing.householdSize,
                units: existing.units
            )
            garden.profile = clone
        }
        modelContext.insert(garden)
        do {
            try modelContext.save()
            // GUI #1: a newly created garden becomes the shared selection.
            GardenSelection.save(garden)
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            dismiss()
        } catch {
            modelContext.delete(garden)
            saveErrorMessage = error.localizedDescription
            showSaveError = true
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}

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
                    ForEach(garden.scans ?? []) { scan in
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
    /// True when the CloudKit-enabled ModelContainer failed validation and the
    /// app fell back to local-only storage (GUI #18). Read by the Gardens
    /// banner and Settings → Sync. A pure computed view of the one-time
    /// container setup — no mutable global state (audit §E3: the old
    /// `nonisolated(unsafe) static var` was only ever written from the
    /// container closure, so it never needed to be writable at all).
    static var cloudKitSyncDegraded: Bool { GardenPlannerApp.containerSetup.cloudKitDegraded }

    /// True when even the on-disk stores failed and the app is running on an
    /// in-memory container (audit §E2): nothing persists beyond this session.
    /// The Gardens banner says so plainly.
    static var storageDegraded: Bool { GardenPlannerApp.containerSetup.storageDegraded }
    
    /// G-12: re-validate the CloudKit container without relaunching. Builds a
    /// throwaway in-memory container against the same private database — the
    /// same validation that failed at launch runs again, so "fixed" and
    /// "still broken" are both real answers. Returns nil on success or the
    /// error description on failure.
    @MainActor
    static func retryCloudKitSync() async -> String? {
        do {
            let schema = Schema([Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
                                 SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
                                 HarvestRecord.self, PlanBlock.self])
            let config = ModelConfiguration(
                "ck-validate-\(UUID().uuidString)",
                schema: schema,
                isStoredInMemoryOnly: true,
                cloudKitDatabase: .private("iCloud.com.josephwoods.GardenPlanner")
            )
            _ = try ModelContainer(for: schema, configurations: config)
            return nil
        } catch {
            return error.localizedDescription
        }
    }
    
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
