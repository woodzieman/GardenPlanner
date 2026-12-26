import CoreSpotlight
import SwiftData
import SwiftUI
import UIKit

@main
struct GardenPlannerApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .task {
                    DeviceDiagnostics.checkLiDARCapability()
                }
                // Spotlight result tapped: the activity carries the
                // `uniqueIdentifier` SpotlightIndexer stamped on each tray /
                // garden. Parse it into a DeepLinkTarget and let the tab bar /
                // list views consume it (works cold or foreground).
                .onContinueUserActivity(CSSearchableItemActionType) { activity in
                    guard let identifier = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
                          let target = DeepLinkTarget.parse(identifier) else { return }
                    Task { @MainActor in
                        DeepLinkRouter.shared.route(target)
                    }
                }
        }
        .modelContainer(Self.modelContainer)
    }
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
            DeviceDiagnostics.checkLiDARCapability()
            SpotlightIndexer.reindex(context: modelContext)
            await pollWeatherReminders()
        }
        // Daily weather poll: refresh whenever the app returns to the
        // foreground. ForecastStore no-ops while its cached outlook is under
        // 12 h old, so this is cheap; notifications for the days ahead are
        // re-scheduled from whatever the latest poll produced.
        // Spotlight is refreshed on the same beat: the store is tiny, so a
        // full re-index (with stale-item deletion) is simpler and more robust
        // than hooking every mutation site.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            SpotlightIndexer.reindex(context: modelContext)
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
    // Today is the morning entry point; fresh installs land there, while
    // returning users keep whatever tab they last used (@AppStorage wins).
    @AppStorage("selectedTab") private var selectedTab = "today"
    @Environment(\.modelContext) private var modelContext
    /// Siri / Spotlight deep links park their destination here; the tab bar
    /// consumes the tab and the list views consume their own IDs, so a tray
    /// link and a garden link can never steal each other's destination.
    private let deepLinks = DeepLinkRouter.shared
    @Query private var tasks: [TaskItem]
    /// Seed cells ready to go out — drives the Seed Starting tab badge.
    /// Same in-memory @Query scan as `overdueTaskCount` above.
    @Query private var seedCells: [SeedCell]
    /// @Observable singleton (audit §4.2/§8.1) — plain reference; `body` tracks
    /// `dueTodayCount` through it automatically.
    private let reminderStatus = ReminderStatus.shared

    /// GUI #3: overdue-task count surfaced on the Track tab icon.
    /// Audit §7.4 accepted as-is: `tasks` is an in-memory @Query fetch, so
    /// this is an O(n) scan over dozens of rows at render time only — see
    /// the note in TrackView.dueTaskCount.
    private var overdueTaskCount: Int {
        let today = Calendar.current.startOfDay(for: Date())
        return tasks.count(where: { !$0.completed && $0.dueDate < today })
    }

    /// Overdue tasks + weather reminders due today (sowing, hardening off,
    /// transplanting, frost protection).
    private var trackBadgeCount: Int {
        overdueTaskCount + reminderStatus.dueTodayCount
    }

    private var seedReadyCount: Int {
        seedCells.count(where: { $0.status == .readyToTransplant })
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            TodayView()
                .tabItem {
                    Label("Today", systemImage: "sun.max.fill")
                }
                .tag("today")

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

            SeedStartingView()
                .tabItem {
                    Label("Seed Starting", systemImage: "square.grid.3x3.fill")
                }
                .badge(seedReadyCount)
                .tag("seeds")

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
            // Built-in tray types (the owner's 4 × 4 and 9 × 9 trays);
            // idempotent and CloudKit-aware, same as PlanBlock seeding.
            SeedTrayType.seedIfNeeded(modelContext)
            // A deep link may have been routed before this view first
            // appeared (cold launch from Siri / Spotlight) — consume it.
            if let tab = deepLinks.consumeTab() { selectedTab = tab }
        }
        // …or arrive while the tab bar is already on screen (app in
        // foreground, or a second "open …" while browsing).
        .onChange(of: deepLinks.pendingTab) { _, newValue in
            if let tab = newValue {
                selectedTab = tab
                deepLinks.consumeTab()
            }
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
    /// Path-based navigation so a Siri / Spotlight deep link can push a
    /// specific garden by ID (the link carries a UUID, not the model).
    @State private var path: [UUID] = []
    private let deepLinks = DeepLinkRouter.shared

    var body: some View {
        NavigationStack(path: $path) {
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
                        NavigationLink(value: garden.id) {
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
            .navigationDestination(for: UUID.self) { id in
                if let garden = gardens.first(where: { $0.id == id }) {
                    GardenDetailView(garden: garden)
                } else {
                    // The garden was deleted between the link being created
                    // and this screen appearing (e.g. synced from another
                    // device). Say so instead of showing a blank screen.
                    ContentUnavailableView(
                        "Garden not found",
                        systemImage: "leaf",
                        description: Text("It may have been deleted on another device.")
                    )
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
        // Deep link: "Open my back garden" / tapped Spotlight result. The
        // tab bar has already switched to this tab; push the garden.
        .onAppear { consumeGardenDeepLink() }
        .onChange(of: deepLinks.pendingGardenID) { _, newValue in
            if newValue != nil { consumeGardenDeepLink() }
        }
    }

    /// Push the pending garden (if it still exists) and consume the link so
    /// it fires exactly once. A deleted garden is consumed and ignored —
    /// the navigationDestination's "not found" state covers the race where
    /// the ID lands in the path before the deletion is noticed.
    private func consumeGardenDeepLink() {
        guard let id = deepLinks.consumeGarden() else { return }
        guard gardens.contains(where: { $0.id == id }) else { return }
        if path.last != id { path.append(id) }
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
                .accessibilityLabel((garden.surfaceZones ?? [])
                    .isEmpty ? "Garden with no zones" : "Garden with \(garden.surfaceZones?.count ?? 0) zones")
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
                Button("OK", role: .cancel) {}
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
