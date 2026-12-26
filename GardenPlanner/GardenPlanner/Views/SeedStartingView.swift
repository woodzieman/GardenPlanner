import SwiftData
import SwiftUI
import UIKit

/// Seed Starting tab — the bench, not the bed.
///
/// Lists physical trays (each a pre-built grid of cells from a tray type),
/// the tray shapes on hand (built-in presets + custom types), and a quick
/// "at a glance" roll-up of what's sown, germinating, and ready to go out.
struct SeedStartingView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SeedTray.createdDate) private var trays: [SeedTray]
    @Query(sort: \SeedTrayType.sortOrder) private var types: [SeedTrayType]

    @State private var showingNewTray = false
    @State private var showingTrayTypes = false
    @State private var pendingTrayDeletes: [SeedTray] = []
    @State private var showDeleteConfirm = false
    @State private var filter: TrayFilter = .all
    /// Path-based navigation so a Siri / Spotlight deep link ("open my
    /// Bench 1 tray") can push a specific tray by ID — the link carries a
    /// UUID, not the model.
    @State private var path: [UUID] = []
    private let deepLinks = DeepLinkRouter.shared

    enum TrayFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case active = "Active"
        case ready = "Ready"
        case empty = "Empty"
        var id: String { rawValue }
    }

    private var filteredTrays: [SeedTray] {
        switch filter {
        case .all: trays
        case .active: trays.filter { $0.sownCount > 0 && $0.status != .done }
        case .ready: trays.filter { $0.status == .ready }
        case .empty: trays.filter { $0.status == .empty }
        }
    }

    private var totalCells: Int { trays.reduce(0) { $0 + $1.totalCells } }
    private var sownCells: Int { trays.reduce(0) { $0 + $1.sownCount } }
    private var germinatedCells: Int { trays.reduce(0) { $0 + $1.germinatedCount } }
    private var readyCells: Int { trays.reduce(0) { $0 + $1.readyCount } }

    var body: some View {
        NavigationStack(path: $path) {
            if trays.isEmpty {
                ContentUnavailableView {
                    Label("No seed trays yet", systemImage: "square.grid.3x3")
                } description: {
                    Text(
                        "Add a tray to track every cell — your 2′ × 2′ 4 × 4 and 1′ × 1′ 9 × 9 trays are already set up as types."
                    )
                } actions: {
                    Button("Add a Tray") { showingNewTray = true }
                        .buttonStyle(.borderedProminent)
                }
                .navigationTitle("Seed Starting")
                .toolbar { addTrayToolbar }
            } else {
                trayList
            }
        }
        .navigationDestination(for: UUID.self) { id in
            if let tray = trays.first(where: { $0.id == id }) {
                SeedTrayDetailView(tray: tray)
            } else {
                // Deleted between the link being created and this screen
                // appearing (e.g. synced from another device).
                ContentUnavailableView(
                    "Tray not found",
                    systemImage: "square.grid.3x3",
                    description: Text("It may have been deleted on another device.")
                )
            }
        }
        .maxContentWidth()
        .task {
            // Idempotent + CloudKit-aware; safe to re-run (MainTabView also
            // seeds on appear, so opening this tab never races first launch).
            SeedTrayType.seedIfNeeded(modelContext)
        }
        .sheet(isPresented: $showingNewTray) { NewSeedTraySheet() }
        .sheet(isPresented: $showingTrayTypes) { TrayTypesView() }
        // Deep link: "Open my Bench 1 tray" / tapped Spotlight result. The
        // tab bar has already switched to this tab; push the tray.
        .onAppear { consumeTrayDeepLink() }
        .onChange(of: deepLinks.pendingTrayID) { _, newValue in
            if newValue != nil { consumeTrayDeepLink() }
        }
        .confirmationDialog(
            "Delete \(pendingTrayDeletes.count) tray\(pendingTrayDeletes.count == 1 ? "" : "s")?",
            isPresented: $showDeleteConfirm
        ) {
            Button("Delete", role: .destructive) {
                for tray in pendingTrayDeletes {
                    modelContext.delete(tray)
                }
                pendingTrayDeletes = []
                UINotificationFeedbackGenerator().notificationOccurred(.warning)
            }
            Button("Cancel", role: .cancel) { pendingTrayDeletes = [] }
        } message: {
            Text("This deletes the tray and every cell in it. This cannot be undone.")
        }
    }

    @ToolbarContentBuilder
    private var addTrayToolbar: some ToolbarContent {
        ToolbarItem(placement: .navigationBarLeading) {
            Button {
                showingTrayTypes = true
            } label: {
                Label("Tray Types", systemImage: "rectangle.grid.1x2")
            }
            .accessibilityLabel("Manage tray types and sizes")
        }
        ToolbarItem(placement: .confirmationAction) {
            Button {
                showingNewTray = true
            } label: {
                Image(systemName: "plus")
                    .accessibilityLabel("Add a seed tray")
            }
        }
    }

    private var trayList: some View {
        List {
            atAGlanceSection

            Section("Tray Types") {
                ForEach(types) { type in
                    HStack(spacing: 10) {
                        Image(systemName: "square.grid.3x3")
                            .foregroundStyle(Color.gardenPrimary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(type.name)
                                .fontWeight(.medium)
                            Text("\(type.gridLabel) · \(type.cellSizeLabel)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(trays.count(where: { $0.type?.id == type.id })) in use")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if type.isBuiltIn {
                            Text("Built-in")
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.gardenPrimary.opacity(0.12), in: Capsule())
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                Button("Manage tray types…") { showingTrayTypes = true }
            }

            Section {
                Picker("Filter", selection: $filter) {
                    ForEach(TrayFilter.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("Filter trays")
            }

            Section("Trays (\(filteredTrays.count))") {
                ForEach(filteredTrays) { tray in
                    NavigationLink(value: tray.id) {
                        trayRow(tray)
                    }
                    .contextMenu {
                        Button("Delete Tray…", role: .destructive) {
                            pendingTrayDeletes = [tray]
                            showDeleteConfirm = true
                        }
                    }
                }
                .onDelete { indexSet in
                    pendingTrayDeletes = indexSet.compactMap { filteredTrays[safe: $0] }
                    if !pendingTrayDeletes.isEmpty { showDeleteConfirm = true }
                }
                if filteredTrays.isEmpty {
                    Text("No trays match this filter.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Seed Starting")
        .toolbar { addTrayToolbar }
    }

    /// Push the pending tray (if it still exists) and consume the link so
    /// it fires exactly once. A deleted tray is consumed and ignored.
    private func consumeTrayDeepLink() {
        guard let id = deepLinks.consumeTray() else { return }
        guard trays.contains(where: { $0.id == id }) else { return }
        if path.last != id { path.append(id) }
    }

    private var atAGlanceSection: some View {
        Section("At a Glance") {
            statRow(icon: "square.grid.3x3.fill", label: "Trays", value: "\(trays.count)")
            statRow(icon: "square.stack.3d.up.fill", label: "Cells", value: "\(totalCells)")
            statRow(icon: "leaf.fill", label: "Sown", value: "\(sownCells)")
            statRow(icon: "sprout.fill", label: "Germinated", value: "\(germinatedCells)")
            statRow(
                icon: "sun.max.fill",
                label: "Ready to transplant",
                value: "\(readyCells)",
                tint: readyCells > 0 ? Color.gardenSuccess : Color.secondary
            )
        }
    }

    private func statRow(icon: String, label: LocalizedStringKey, value: String, tint: Color = .primary) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(Color.gardenPrimary)
                .accessibilityHidden(true)
            Text(label)
            Spacer()
            Text(value)
                .fontWeight(.semibold)
                .foregroundStyle(tint)
        }
    }

    private func trayRow(_ tray: SeedTray) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(tray.name.isEmpty ? (tray.type?.name ?? "Seed Tray") : tray.name)
                    .fontWeight(.medium)
                Spacer()
                Text(tray.status.label)
                    .font(.caption2)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(statusTint(tray.status).opacity(0.15), in: Capsule())
                    .foregroundStyle(statusTint(tray.status))
            }
            HStack(spacing: 6) {
                if let type = tray.type {
                    Text("\(type.gridLabel) · \(type.dimensionLabel)")
                }
                if !tray.location.isEmpty {
                    Text("·")
                    Text(tray.location)
                }
                if let sowingDate = tray.sowingDate {
                    Text("·")
                    Text(sowingDate, style: .date)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            ProgressView(value: tray.progress)
            Text("\(tray.sownCount) of \(tray.totalCells) cells sown" +
                (tray.readyCount > 0 ? " · \(tray.readyCount) ready" : ""))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private func statusTint(_ status: SeedTrayStatus) -> Color {
        switch status {
        case .empty: .secondary
        case .sown: Color.gardenWarning
        case .growing: Color.gardenPrimary
        case .ready: Color.gardenSuccess
        case .done: Color.gardenInfo
        }
    }
}
