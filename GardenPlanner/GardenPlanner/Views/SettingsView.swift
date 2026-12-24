import SwiftUI
import SwiftData
import CloudKit
import ARKit
import UIKit

/// Settings view — profile management, garden management, sync, about.
struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    
    @Query(sort: \Garden.name) private var gardens: [Garden]
    
    @State private var showingEditProfile = false
    @State private var showingManageGardens = false
    @State private var showingExportImport = false
    @State private var showingDeleteConfirmation = false
    @State private var gardenToDelete: Garden? = nil
    @State private var cloudAvailable = false
    // G-12: in-app re-validation of the CloudKit container.
    @State private var isRetryingSync = false
    @State private var syncRetryResult: String?
    /// Whether the bundled plant database fell back to demo data (audit §5.2).
    @State private var plantDatabaseDegraded = false

    // Garden Reminders (mirrors of the persisted settings so the Form re-renders).
    @State private var climatePhase: ClimatePhase = ReminderSettings.climatePhase
    @State private var notificationsOn: Bool = ReminderSettings.notificationsEnabled
    @State private var frostShiftDays: Int = ReminderSettings.extraShiftDays
    
    /// Real bundle version instead of a hardcoded string (was stale at
    /// "2.0.0-beta" while the app shipped 2.1.0 build 8).
    private var appVersionString: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        return "\(short) (\(build))"
    }
    
    var body: some View {
        NavigationStack {
            Form {
                // Profile section
                Section("Profile") {
                    Button {
                        showingEditProfile = true
                    } label: {
                        HStack {
                            Image(systemName: "person.crop.circle")
                                .foregroundStyle(.blue)
                                .accessibilityHidden(true)
                            Text("Edit Profile")
                        }
                    }
                    
                    if let garden = gardens.first {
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
                                Text("Last Frost")
                                Spacer()
                                Text(profile.lastFrostDate ?? "—")
                                    .foregroundStyle(.secondary)
                            }
                            
                            HStack {
                                Text("LiDAR Device")
                                Spacer()
                                Text(Self.isSceneDepthAvailable ? "Yes" : "No — manual fallback")
                                    .foregroundStyle(Self.isSceneDepthAvailable ? .green : .orange)
                            }
                        }
                    }
                }
                
                // Weather-driven reminders (ENSO toggle + notifications).
                Section {
                    Picker("Weather year", selection: $climatePhase) {
                        ForEach(ClimatePhase.allCases) { option in
                            Label(option.label, systemImage: option.icon).tag(option)
                        }
                    }

                    Text(climatePhase.summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Stepper(value: $frostShiftDays, in: -21...21) {
                        HStack {
                            Text("Frost date adjustment")
                            Spacer()
                            Text("\(frostShiftDays >= 0 ? "+" : "")\(frostShiftDays) days")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }

                    Toggle("Daily reminder notifications", isOn: $notificationsOn)
                } header: {
                    Text("Garden Reminders")
                } footer: {
                    Text("El Niño / La Niña shift the frost dates that sowing, hardening-off, transplant, and frost-protection reminders are built from. Full list, per-plant weather gates, and snooze controls live on Track → Reminders.")
                }
                .onChange(of: climatePhase) { _, newValue in
                    ReminderSettings.climatePhase = newValue
                }
                .onChange(of: frostShiftDays) { _, newValue in
                    ReminderSettings.extraShiftDays = newValue
                }
                .onChange(of: notificationsOn) { _, newValue in
                    ReminderSettings.notificationsEnabled = newValue
                    Task {
                        if !newValue { ReminderScheduler.cancelAll() }
                    }
                }

                // Gardens section
                Section("Gardens") {
                    Button {
                        showingManageGardens = true
                    } label: {
                        HStack {
                            Image(systemName: "square.on.square")
                                .foregroundStyle(.green)
                                .accessibilityHidden(true)
                            Text("Manage Gardens (\(gardens.count))")
                        }
                    }
                }
                
                Section("Export / Import") {
                    Button("Export / Import garden …") {
                        showingExportImport = true
                    }
                }

                // CloudKit Sync — full-content automatic sync (replaces garden-names-only backup).
                Section("Sync") {
                    HStack {
                        Image(systemName: cloudAvailable ? "cloud.checkmark" : "cloud.slash")
                            .foregroundStyle(cloudAvailable ? .green : .orange)

                        VStack(alignment: .leading) {
                            Text(cloudAvailable ? "Synced to iCloud" : "iCloud sync off")
                            Text(cloudAvailable
                                 ? "All gardens, plants, zones, scans, tasks, journal, and harvests sync automatically between devices."
                                 : "Turn on iCloud for this app in Settings to sync between devices.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .foregroundStyle(cloudAvailable ? .primary : .secondary)
                    
                    // GUI #18: distinguish "iCloud is off" from "the sync engine
                    // fell back to local-only storage" — both are user-visible.
                    if AppState.cloudKitSyncDegraded {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("The sync engine fell back to local-only storage (CloudKit schema issue). Your data is safe on this device and will sync once this is fixed.", systemImage: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(.orange)
                            // G-12: retry path — re-run the container validation
                            // without relaunching; the Gardens-tab banner has
                            // the same action.
                            Button(isRetryingSync ? "Checking…" : "Try again") {
                                isRetryingSync = true
                                syncRetryResult = nil
                                Task {
                                    let error = await AppState.retryCloudKitSync()
                                    isRetryingSync = false
                                    syncRetryResult = error == nil
                                        ? "iCloud is reachable again — restart the app to resume syncing."
                                        : "Still unavailable: \(error ?? "unknown error")"
                                }
                            }
                            .font(.caption.weight(.medium))
                            if let syncRetryResult {
                                Text(syncRetryResult)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .opacity(cloudAvailable ? 1.0 : 0.7)
                
                // App info
                Section("About") {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text(appVersionString)
                            .foregroundStyle(.secondary)
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Plant Database")
                            Spacer()
                            Text("\(PlantDatabaseService.shared.cachedVarieties?.count ?? 0) varieties")
                                .foregroundStyle(.secondary)
                        }
                        // GUI #18-style: a silent fallback to demo data is
                        // user-visible (audit §5.2), not hidden behind a
                        // DEBUG-only print.
                        if plantDatabaseDegraded {
                            Label("The bundled plant database didn't load — showing a small demo set. Reinstall the app or contact support if this persists.", systemImage: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                    
                    HStack {
                        Text("Free Forever")
                        Spacer()
                        Text("No ads · No paywall · No accounts")
                            .foregroundStyle(.green)
                    }
                    .font(.subheadline)
                }
                
                // Danger zone
                Section {
                    Button(role: .destructive) {
                        showingDeleteConfirmation = true
                    } label: {
                        HStack {
                            Image(systemName: "trash")
                            Text("Reset App Data")
                        }
                    }
                }
                .foregroundStyle(.red)
            }
            .navigationTitle("Settings")
            .onAppear {
                Task {
                    cloudAvailable = await Self.cloudSyncAvailable()
                }
                plantDatabaseDegraded = PlantDatabaseService.isDegraded
            }

            .sheet(isPresented: $showingEditProfile) {
                EditProfileSheet()
            }
            .sheet(isPresented: $showingManageGardens) {
                ManageGardensSheet(gardens: gardens)
            }
            .sheet(isPresented: $showingExportImport) {
                GardenExportView()
            }
            .confirmationDialog(
                "Reset all app data?",
                isPresented: $showingDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("Reset Everything", role: .destructive) {
                    deleteAllData()
                }
            } message: {
                Text("This will delete all gardens, zones, plantings, and records. This cannot be undone.")
            }
        }
        // Audit §A2/§A5: cap content width on iPad / landscape.
        .maxContentWidth()
    }
    
    /// Whether the user is signed into iCloud and this app may sync to it.
    /// Once true, content syncs automatically; no manual push is required.
    private static func cloudSyncAvailable() async -> Bool {
        do {
            let status = try await CKContainer.default().accountStatus()
            return status == .available
        } catch {
            return false
        }
    }
    
    /// Live device check for scene-depth (LiDAR/stereo) capture support.
    static var isSceneDepthAvailable: Bool { DeviceDiagnostics.sceneDepthAvailable }
    
    private func deleteAllData() {
        // Gardens cascade to zones/plants/scans; the standalone record types
        // (tasks, journal, harvests, seed scans) must be deleted explicitly.
        deleteAll(Garden.self)
        deleteAll(TaskItem.self)
        deleteAll(JournalEntry.self)
        deleteAll(HarvestRecord.self)
        deleteAll(SeedRecord.self)
        try? modelContext.save()
        
        // Reset onboarding flag so user re-enters onboarding
        hasCompletedOnboarding = false

        // Reset app storage — also drop the shared garden selection so the
        // app doesn't keep pointing at a deleted garden, and clear the
        // dismissed next-steps card so the fresh onboarding re-shows it
        // (audit 2026-12-18, B5: the reset used to leave both behind).
        UserDefaults.standard.removeObject(forKey: "selectedTab")
        UserDefaults.standard.removeObject(forKey: GardenSelection.storageKey)
        UserDefaults.standard.removeObject(forKey: "nextStepsCardDismissed")

        // Reminder preferences + any notifications already scheduled.
        ReminderSettings.reset()
        ReminderScheduler.cancelAll()
        ReminderStatus.shared.clear()
        climatePhase = .normal
        notificationsOn = true
        frostShiftDays = 0
    }
    
    /// Delete every instance of a model type.
    private func deleteAll<M: PersistentModel>(_ type: M.Type) {
        guard let all = try? modelContext.fetch(FetchDescriptor<M>()) else { return }
        for item in all {
            modelContext.delete(item)
        }
    }
}

// MARK: - Edit Profile Sheet

struct EditProfileSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    
    @Query(sort: \Garden.name) private var gardens: [Garden]
    
    @State private var location = ""
    @State private var usdaZone = "5"
    @State private var lastFrostDate = "Apr 15"
    @State private var firstFrostDate = "Oct 15"
    @State private var householdSize = 1
    /// Set when the typed zone has no digit in it, so the fallback is explained
    /// instead of applied silently (audit N3).
    @State private var zoneWarning: String?
    /// Set when either frost date is unparseable — the save is blocked and
    /// the field shows the reason (audit 2026-12-18, B3).
    @State private var frostWarning: String?
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Profile") {
                    TextField("Location (city or ZIP)", text: $location)
                    TextField("USDA Growing Zone (1-10)", text: $usdaZone)
                        .keyboardType(.numbersAndPunctuation)

                    // Says what the typed value will actually be used as, before
                    // saving — the field used to accept anything and mis-zone
                    // silently.
                    if let parsed = FrostDateService.parseZone(usdaZone) {
                        // Verbatim: the zone values are runtime data, not a
                        // localizable template (avoids the deprecated
                        // LocalizedStringKey interpolation warning).
                        Text(verbatim: parsed == FrostDateService.effectiveZone(usdaZone)
                             ? "Used as zone \(parsed)"
                             : "Zone \(parsed) — outside \(FrostDateService.supportedZoneRange), clamped")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if let zoneWarning {
                        // Shown after a save attempt: the value was rejected.
                        Text(zoneWarning)
                            .font(.caption)
                            .foregroundStyle(Color.gardenWarning)
                    }
                    
                    TextField("Last Spring Frost (MM DD)", text: $lastFrostDate)
                    frostCaption(text: lastFrostDate, label: "Last spring frost")

                    TextField("First Fall Frost (MM DD)", text: $firstFrostDate)
                    frostCaption(text: firstFrostDate, label: "First fall frost")

                    if let frostWarning {
                        Text(frostWarning)
                            .font(.caption)
                            .foregroundStyle(Color.gardenWarning)
                    }
                    
                    Stepper("Household Size: \(householdSize)", value: $householdSize, in: 1...20)
                }
            }
            .navigationTitle("Edit Profile")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if let garden = gardens.first, let profile = garden.profile {
                    location = profile.location ?? ""
                    usdaZone = profile.usdaZone
                    lastFrostDate = profile.lastFrostDate ?? "Apr 15"
                    firstFrostDate = profile.firstFrostDate ?? "Oct 15"
                    householdSize = profile.householdSize
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveProfile() }
                }
            }
        }
    }
    
    @ViewBuilder
    private func frostCaption(text: String, label: String) -> some View {
        if FrostDateService.parseFrostDate(text, calendar: .current) == nil {
            Text("\(label): \"\(text)\" isn't a date — use e.g. Apr 15")
                .font(.caption)
                .foregroundStyle(Color.gardenWarning)
        }
    }

    private func saveProfile() {
        // B3: reject unparseable frost dates instead of silently storing a
        // string the frost maths can't read.
        if FrostDateService.parseFrostDate(lastFrostDate, calendar: .current) == nil
            || FrostDateService.parseFrostDate(firstFrostDate, calendar: .current) == nil {
            frostWarning = "Fix the frost dates above — both need an e.g. Apr 15 format."
            return
        }
        frostWarning = nil

        guard let garden = gardens.first else { return }
        garden.profile?.location = location
        // Store the *normalised* zone, not whatever was typed. "5b" saves as
        // "5", "99" as "10", and "abc" as the default — so the About screen and
        // the frost maths agree on one value instead of re-interpreting the raw
        // string every time (audit N3).
        if let parsed = FrostDateService.parseZone(usdaZone) {
            garden.profile?.usdaZone = "\(parsed)"
            zoneWarning = nil
        } else if usdaZone.trimmingCharacters(in: .whitespaces).isEmpty {
            garden.profile?.usdaZone = "\(FrostDateService.defaultZone)"
            zoneWarning = nil
        } else {
            // No digit at all: keep what they typed visible but say plainly that
            // it isn't being used, rather than silently zoning them.
            zoneWarning = "\"\(usdaZone)\" isn't a USDA zone. Using zone \(FrostDateService.defaultZone) for frost dates — enter a number from \(FrostDateService.supportedZoneRange.lowerBound) to \(FrostDateService.supportedZoneRange.upperBound) (a half-zone like 5b is fine)."
        }
        garden.profile?.lastFrostDate = lastFrostDate
        garden.profile?.firstFrostDate = firstFrostDate
        garden.profile?.householdSize = householdSize
        dismiss()
    }
}

// MARK: - Manage Gardens Sheet

struct ManageGardensSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    
    let gardens: [Garden]
    // G-1 (High): deletion now has exactly one path — swipe or context-menu
    // Delete → confirmation alert. Rows are inert: the old tap-to-delete made
    // a "look at this garden" tap present a delete prompt, and the swipe path
    // deleted with no confirmation at all.
    @State private var gardensToDelete: [Garden] = []
    
    var body: some View {
        NavigationStack {
            List {
                ForEach(gardens) { garden in
                    HStack {
                        Text(garden.name)
                            .font(.body)
                        
                        Spacer()
                        
                        Text("\(garden.surfaceZones?.count ?? 0) zones · \(garden.plantInstances?.count ?? 0) plants")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    // B8: one combined VoiceOver element — the row previously
                    // exposed name and stats as separate elements.
                    .accessibilityElement(children: .combine)
                    // G-3: the delete affordance is discoverable (swipe or
                    // long-press), not hidden in a bare tap gesture.
                    .contextMenu {
                        Button("Delete", role: .destructive) {
                            gardensToDelete = [garden]
                        }
                    }
                }
                .onDelete { indexSet in
                    gardensToDelete = indexSet.compactMap { gardens[safe: $0] }
                }
            }
            .navigationTitle("Manage Gardens")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                // G-1: make the swipe/edit affordance discoverable.
                ToolbarItem(placement: .primaryAction) {
                    EditButton()
                }
            }
        }
        .alert(gardensToDelete.count > 1
               ? "Delete \(gardensToDelete.count) gardens?"
               : "Delete Garden?",
               isPresented: Binding(
                    get: { !gardensToDelete.isEmpty },
                    set: { if !$0 { gardensToDelete = [] } }
               )) {
            Button("Delete", role: .destructive) {
                for garden in gardensToDelete {
                    modelContext.delete(garden)
                }
                UINotificationFeedbackGenerator().notificationOccurred(.warning)
                gardensToDelete = []
            }
            Button("Cancel", role: .cancel) {
                gardensToDelete = []
            }
        } message: {
            Text("This removes its zones, plants, tasks, and history. This cannot be undone.")
        }
    }
}


// G-9 (GUI audit 2026-12-17): seeded preview — see PreviewData in DesignSystem.swift.
#Preview {
    SettingsView()
        .previewEnvironment()
}
