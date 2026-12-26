import SwiftData
import SwiftUI

/// Design system tokens for the app.
/// Consistent colors, typography, and spacing across all views.

// MARK: - Colors

extension Color {
    static let gardenPrimary = Color("PrimaryGreen")
    static let gardenSecondary = Color("SecondaryGreen")
    static let gardenAccent = Color("AccentGold")
    static let gardenBackground = Color("Background")
    static let gardenSurface = Color("Surface")

    // Semantic colors
    static let gardenWarning = Color("WarningOrange")
    static let gardenError = Color("ErrorRed")
    static let gardenSuccess = Color("SuccessGreen")
    // G-4 (GUI audit 2026-12-17): the missing pair in the semantic set — views
    // reached for raw .blue/.yellow instead. No asset-catalog entries yet, so
    // these alias system colors; still one source of truth, and swappable for
    // catalog colors later without touching call sites.
    static let gardenInfo = Color.blue
    static let gardenCaution = Color.yellow

    // Convenience
    static func gardenGradient() -> LinearGradient {
        LinearGradient(
            colors: [.green.opacity(0.8), .green],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

// MARK: - Typography

extension Font {
    static let gardenTitle = Font.system(.title, design: .rounded)
    static let gardenHeadline = Font.system(.headline, design: .rounded)
    static let gardenBody = Font.system(.body, design: .rounded)
    static let gardenCaption = Font.system(.caption, design: .rounded)
    static let gardenCaption2 = Font.system(.caption2, design: .rounded)
}

// MARK: - Safety helper

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

// MARK: - Color hex convenience

extension Color {
    /// Initialize from a "#RRGGBB" string (falls back to gray on bad input).
    init(hexString: String) {
        var value: UInt64 = 0
        let cleaned = hexString.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        let scanned = Scanner(string: cleaned)
        scanned.scanHexInt64(&value)
        if scanned.currentIndex == cleaned.endIndex, cleaned.count == 6 {
            let r = Double((value >> 16) & 0xFF) / 255
            let g = Double((value >> 8) & 0xFF) / 255
            let b = Double(value & 0xFF) / 255
            self = Color(red: r, green: g, blue: b)
        } else {
            self = .gray
        }
    }
}

// MARK: - Shared garden selection (GUI improvement #1, 2026-12-16)

/// Persisted "current garden" so every tab agrees on which garden is active.
/// Stored as a UUID string — @AppStorage-friendly. Falls back to the first
/// garden when nothing is stored or the stored garden was deleted.
@MainActor
enum GardenSelection {
    static let storageKey = "selectedGardenId"

    static func save(_ garden: Garden?) {
        UserDefaults.standard.set(garden?.id.uuidString ?? "", forKey: storageKey)
    }

    static func load(in gardens: [Garden]) -> Garden? {
        let stored = UserDefaults.standard.string(forKey: storageKey) ?? ""
        return gardens.first { $0.id.uuidString == stored } ?? gardens.first
    }
}

// MARK: - Hub row (GUI improvement #15, 2026-12-16)

/// Standard navigation-hub row: icon + title + subtitle + optional count badge.
/// Used by the Track hub so those views stay declarative and consistent.
struct HubRow: View {
    let systemImage: String
    let title: String
    let subtitle: String
    var tint: Color = .gardenPrimary
    var badge: Int = 0

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .accessibilityHidden(true)
                .font(.title3)
                .foregroundStyle(tint)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if badge > 0 {
                Text("\(badge)")
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.gardenWarning, in: Capsule())
                    .accessibilityLabel("\(badge) needing attention")
            }
        }
        .padding(.vertical, 2)
        // GUI #11: one VoiceOver element per row instead of four fragments.
        .accessibilityElement(children: .combine)
    }
}

// MARK: - CloudKit degraded banner (GUI improvement #18, 2026-12-16)

/// Persistent warning shown when the CloudKit container failed validation and
/// the app is running local-only. Surfaces the fallback instead of hiding it.
struct CloudKitDegradedBanner: View {
    // G-12: the banner previously had no way out — sync could never be
    // re-checked without relaunching. Re-run the container validation in place.
    @State private var isRetrying = false
    @State private var retryResult: String?

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "cloud.slash.fill")
                .accessibilityHidden(true)
            if let retryResult {
                Text(retryResult)
                    .font(.caption)
            } else {
                Text("iCloud sync is off — changes stay on this device only.")
                    .font(.caption)
            }
            Spacer()
            Button(isRetrying ? "Checking…" : "Try again") {
                retry()
            }
            .font(.caption.weight(.medium))
            .disabled(isRetrying)
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(Color.gardenWarning.opacity(0.15))
        // G-3: no children:.combine here — the Try again button must stay a
        // separate actionable element for VoiceOver.
    }

    private func retry() {
        isRetrying = true
        retryResult = nil
        Task {
            let error = await AppState.retryCloudKitSync()
            isRetrying = false
            if error == nil {
                retryResult = "iCloud is reachable again — restart the app to resume syncing."
            } else {
                retryResult = "Still unavailable: \(error ?? "unknown error")"
            }
        }
    }
}

/// Audit §E2: even the on-disk stores failed to build, so the app is running
/// on an in-memory container. Nothing changed this session will persist —
/// say so plainly instead of crash-looping at launch (the old tier-3 path
/// ended in `fatalError`).
struct StorageDegradedBanner: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .accessibilityHidden(true)
            Text(
                "Storage is unavailable — changes made now won't be saved. Restart the app, and free up device storage or reinstall if this persists."
            )
            .font(.caption)
            Spacer()
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(Color.gardenWarning.opacity(0.15))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Preview support (G-9, GUI audit 2026-12-17)

/// Seeded, in-memory stores for `#Preview` blocks. Mirrors the graceful
/// multi-tier fallback the app uses at launch (`AppState.modelContainer`):
/// returns nil rather than force-trying, so a preview that can't build its
/// store degrades to an empty state instead of crashing the debug session.
///
/// Deliberately NOT `@MainActor`: everything here (ModelContainer, ModelContext,
/// model inits, seedIfNeeded) is isolation-free, so both MainActor-isolated
/// `#Preview` closures and nonisolated helpers like `previewEnvironment()`
/// can call it without dance-floor isolation errors.
enum PreviewData {
    static func container(seed: Bool = true) -> ModelContainer? {
        let config = ModelConfiguration("Preview-\(UUID().uuidString)", cloudKitDatabase: .none)
        guard let container = try? ModelContainer(
            for: Garden.self, SurfaceZone.self, PlantInstance.self, Scan.self,
            SeedRecord.self, Profile.self, JournalEntry.self, TaskItem.self,
            HarvestRecord.self, PlanBlock.self,
            SeedTrayType.self, SeedTray.self, SeedCell.self,
            configurations: config
        ) else { return nil }
        if seed { insertSampleData(into: container) }
        return container
    }

    /// A small but representative garden: two zones, a few plants (one with a
    /// placement warning), tasks, journal notes, a harvest log, and the seeded
    /// plan blocks — enough for every list/chart view to render populated.
    static func insertSampleData(into container: ModelContainer) {
        let context = ModelContext(container)
        let garden = Garden(name: "Sample Backyard Garden", details: "Preview sample data")
        garden.profile?.usdaZone = "5b"
        context.insert(garden)

        let bed = SurfaceZone(name: "Raised Bed A", surfaceType: .raisedBed,
                              polygonPoints: [[0, 0], [4, 0], [4, 2], [0, 2]],
                              elevation: 0, lightLevel: 80, wetness: .moderate)
        let path = SurfaceZone(name: "Walkway", surfaceType: .path,
                               polygonPoints: [[5, 0], [6, 0], [6, 6], [5, 6]],
                               elevation: 0, lightLevel: 90, wetness: .dry)
        context.insert(bed)
        context.insert(path)
        garden.surfaceZones = [bed, path]

        let tomatoes = PlantInstance(varietyName: "Tomatoes", quantity: 4,
                                     plantedDate: Date().addingTimeInterval(-40 * 86400),
                                     x: 1, y: 1)
        tomatoes.zone = bed
        tomatoes.garden = garden
        let beans = PlantInstance(varietyName: "Bush Bean", quantity: 6,
                                  plantedDate: Date().addingTimeInterval(-20 * 86400),
                                  x: 3, y: 0.5)
        beans.zone = bed
        beans.garden = garden
        // Deliberately misplaced: low light on a walkway → warning badge.
        let lettuce = PlantInstance(varietyName: "Lettuce", quantity: 8,
                                    plantedDate: Date().addingTimeInterval(-10 * 86400),
                                    x: 5.5, y: 3)
        lettuce.zone = path
        lettuce.garden = garden
        context.insert(tomatoes)
        context.insert(beans)
        context.insert(lettuce)
        garden.plantInstances = [tomatoes, beans, lettuce]

        let task = TaskItem(title: "Start tomatoes indoors", isManual: true)
        context.insert(task)
        context.insert(JournalEntry(date: Date().addingTimeInterval(-5 * 86400),
                                    note: "Transplanted the beans — they look happy.",
                                    plantName: "Bush Bean"))
        context.insert(HarvestRecord(plantName: "Tomatoes", quantity: 12))
        PlanBlock.seedIfNeeded(context)
        try? context.save()
    }

    /// The seeded sample garden, for previews of views that take a `Garden`
    /// parameter (ManualMapEditorView, SurfaceZoneEditorView, …).
    static func firstGarden(in container: ModelContainer) -> Garden? {
        // Local ModelContext — `container.mainContext` is MainActor-isolated
        // and this helper must stay callable from nonisolated preview code.
        let context = ModelContext(container)
        return (try? context.fetch(FetchDescriptor<Garden>()))?.first
    }
}

extension View {
    /// Attach a seeded in-memory container when one can be built; otherwise
    /// render the view's empty state instead of crashing the debug session.
    @ViewBuilder
    func previewEnvironment() -> some View {
        previewEnvironment(PreviewData.container())
    }

    /// Same, but for previews that already built the container (so the view
    /// and any `Garden`/`SurfaceZone` parameters come from the *same* store —
    /// mixing containers across contexts would fault relationships).
    @ViewBuilder
    func previewEnvironment(_ container: ModelContainer?) -> some View {
        if let container {
            modelContainer(container)
        } else {
            self
        }
    }
}

/// Persistent warning shown when the bundled plant database failed to load and
/// the app fell back to demo varieties (audit §5.2). Same pattern as
/// `CloudKitDegradedBanner`: surface the fallback instead of hiding it.
struct PlantDatabaseDegradedBanner: View {
    @State private var isReloading = false
    @State private var reloadResult: String?

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(
                    "Plant database unavailable — showing demo varieties. Reinstall or update the app to restore the full list."
                )
                .font(.caption)
                if let reloadResult {
                    Text(reloadResult)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button(isReloading ? "Reloading…" : "Reload") {
                reload()
            }
            .font(.caption.weight(.medium))
            .disabled(isReloading)
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(Color.gardenWarning.opacity(0.15))
        // Keep the Reload button as a separate VoiceOver action rather than
        // combining the whole banner into one non-actionable element.
    }

    private func reload() {
        isReloading = true
        reloadResult = nil
        let varieties = PlantDatabaseService.shared.reloadVarieties()
        isReloading = false
        if PlantDatabaseService.isDegraded {
            reloadResult = "Database is still unavailable — showing demo varieties."
        } else {
            reloadResult = "Loaded \(varieties.count) varieties."
        }
    }
}

// MARK: - Large-screen content cap (audit 2026-12-18, §A2/§A5)

/// Cap a tab's content at a comfortable reading width on regular/large size
/// classes (iPad, landscape). Screens narrower than `maxWidth` render as
/// before; wider screens get centered, not stretched. Applied to the tab
/// roots (the NavigationStacks in the six tabs) so list rows and form
/// content keep a comfortable measure. Sheets presented from a tab render
/// above it and are NOT capped — same as the app root does not cap them.
public extension View {
    @ViewBuilder
    func maxContentWidth(_ maxWidth: CGFloat = 680) -> some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            self.frame(maxWidth: maxWidth)
            Spacer(minLength: 0)
        }
    }
}
