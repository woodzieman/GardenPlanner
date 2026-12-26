import SwiftData
import SwiftUI

// MARK: - Plan Library (Phase Three: plan-block / succession library UI)

//
// Browse the curated plan-block library, view a block's contents, and apply a
// block to a garden zone. Applying creates calendar-aware PlantInstance records
// (see `PlanBlock.apply(to:in:context:)`).

struct PlanLibraryView: View {
    @Query(sort: \PlanBlock.name) private var blocks: [PlanBlock]
    @State private var showingAddGarden = false

    private let columns = [GridItem(.adaptive(minimum: 260), spacing: 12)]

    var body: some View {
        NavigationStack {
            if blocks.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(blocks) { block in
                            NavigationLink(destination: PlanBlockDetailView(block: block)) {
                                planCard(block)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                }
            }
        }
        .navigationTitle("Plan Library")
        // Audit §A2/§A5: cap content width on iPad / landscape.
        .maxContentWidth()
        .sheet(isPresented: $showingAddGarden) {
            AddGardenSheet()
        }
    }

    private var emptyState: some View {
        // G-2 + G-17: the hand-rolled 48 pt glyph didn't scale with Dynamic
        // Type; ContentUnavailableView is system-standard, scales, and matches
        // the app-wide empty-state pattern. Plans are seeded at launch, so the
        // description tells the user what would fix an empty library.
        ContentUnavailableView {
            Label("No plans yet", systemImage: "stack.3d")
        } description: {
            Text("Create a garden to start planning, or restart the app to reseed the plan library.")
        } actions: {
            Button("Create Garden") {
                showingAddGarden = true
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private func planCard(_ block: PlanBlock) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: block.icon)
                    .font(.title2)
                    .foregroundStyle(Color.gardenSuccess)
                Text(block.name)
                    .font(Font.gardenHeadline)
                Spacer()
                Text(block.difficulty)
                    .font(Font.gardenCaption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.gardenPrimary.opacity(0.15), in: Capsule())
                    .foregroundStyle(.green)
            }

            Text(block.blurb)
                .font(Font.gardenBody)
                .foregroundStyle(.secondary)
                .lineLimit(3)

            HStack {
                Image(systemName: "plant.fill")
                    .foregroundStyle(.teal)
                Text("\(block.totalPlants) plants · \(block.items.count) varieties")
                    .font(Font.gardenCaption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.gardenSurface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(.opacity(0.08), lineWidth: 1)
        )
    }
}

// MARK: - Plan Block Detail

struct PlanBlockDetailView: View {
    let block: PlanBlock
    @Environment(\.modelContext) private var modelContext
    @State private var showingApply = false

    var body: some View {
        List {
            Section("Overview") {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: block.icon)
                        .font(.title)
                        .foregroundStyle(.green)
                    VStack(alignment: .leading) {
                        Text(block.name).font(Font.gardenHeadline)
                        Text(block.difficulty)
                            .font(Font.gardenCaption)
                            .foregroundStyle(.secondary)
                    }
                }

                Text(block.blurb)
                    .font(Font.gardenBody)
            }

            Section("What's in the plan") {
                if block.items.isEmpty {
                    Text("No items.")
                        .foregroundStyle(.secondary)
                }
                ForEach(block.items) { item in
                    HStack {
                        Image(systemName: "plant.fill")
                            .foregroundStyle(Color.gardenPrimary)
                            // GUI #12: minWidth so large Dynamic Type icons aren't clipped.
                            .frame(minWidth: 20)
                        Text(item.varietyName)
                        Spacer()
                        Text(qtyText(for: item))
                            .font(Font.gardenCaption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                Button {
                    showingApply = true
                } label: {
                    Label("Add plan to a garden", systemImage: "plus.circle.fill")
                        .frame(maxWidth: .infinity)
                }
            } footer: {
                Text(
                    "Creates plants in the chosen zone, with sowing dates computed from the planting calendar (indoor-start vs. direct-sow)."
                )
            }
        }
        .navigationTitle("Plan")
        .sheet(isPresented: $showingApply) {
            PlanApplySheet(block: block)
        }
    }

    private func qtyText(for item: PlanBlockItem) -> String {
        var parts = ["×\(max(1, item.quantity))"]
        if item.replantCount > 0 {
            parts.append("+\(item.replantCount) succession")
        }
        return parts.joined(separator: " ")
    }
}

// MARK: - Apply-to-garden sheet

struct PlanApplySheet: View {
    let block: PlanBlock
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \Garden.name) private var gardens: [Garden]

    @State private var selectedGardenID: UUID?
    @State private var selectedZoneID: UUID?
    @State private var resultAlert: String? = nil

    var body: some View {
        NavigationStack {
            Form {
                Section("Garden") {
                    if gardens.isEmpty {
                        Text("Create a garden first.")
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("Garden", selection: $selectedGardenID) {
                            Text("Select").tag(nil as UUID?)
                            ForEach(gardens) { garden in
                                Text(garden.name).tag(garden.id)
                            }
                        }
                    }
                }

                if let garden = selectedGarden {
                    Section("Zone") {
                        if (garden.surfaceZones ?? []).filter(\.isPlantable).isEmpty {
                            Text("No plantable zones yet. Add a garden bed or raised bed in the Layout tab.")
                                .font(Font.gardenCaption)
                                .foregroundStyle(.secondary)
                        } else {
                            Picker("Zone", selection: $selectedZoneID) {
                                Text("Select").tag(nil as UUID?)
                                ForEach((garden.surfaceZones ?? []).filter(\.isPlantable)) { zone in
                                    Text(zone.name ?? zone.surfaceType.rawValue).tag(zone.id)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Add \(block.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { apply() }
                        .disabled(!canApply)
                }
            }
            .onAppear {
                if selectedGardenID == nil, let first = gardens.first {
                    selectedGardenID = first.id
                }
                selectFirstZoneIfNeeded()
            }
            .onChange(of: selectedGardenID) { _, _ in
                selectedZoneID = nil
                selectFirstZoneIfNeeded()
            }
            .alert("Plan applied", isPresented: Binding(
                get: { resultAlert != nil },
                set: { if !$0 { resultAlert = nil } }
            )) {
                Button("Done") { dismiss() }
            } message: {
                Text(resultAlert ?? "")
            }
        }
    }

    private var canApply: Bool {
        guard let garden = selectedGarden, selectedZoneID != nil else { return false }
        return (garden.surfaceZones ?? []).contains { $0.isPlantable && $0.id == selectedZoneID }
    }

    private var selectedGarden: Garden? {
        gardens.first(where: { $0.id == selectedGardenID })
    }

    private func selectFirstZoneIfNeeded() {
        guard selectedZoneID == nil, let garden = selectedGarden,
              let firstPlantable = (garden.surfaceZones ?? []).first(where: { $0.isPlantable }) else { return }
        selectedZoneID = firstPlantable.id
    }

    private func apply() {
        guard let garden = selectedGarden,
              let zone = (garden.surfaceZones ?? []).first(where: { $0.id == selectedZoneID }) else { return }

        let created = block.apply(to: zone, in: garden, context: modelContext)
        try? modelContext.save()

        // Report the outcome via an alert — the previous in-sheet banner was
        // set and then instantly dismissed, so the user never saw it.
        var message = "Added \(created.count) plant(s) to \(garden.name)."
        let known = Set(created.map(\.varietyName))
        let skipped = block.items.filter { !known.contains($0.varietyName) }.map(\.varietyName)
        if !skipped.isEmpty {
            message += "\nCouldn't find in the plant database: \(skipped.joined(separator: ", "))."
        }
        resultAlert = message
    }
}

// G-9 (GUI audit 2026-12-17): seeded preview — see PreviewData in DesignSystem.swift.
#Preview {
    PlanLibraryView()
        .previewEnvironment()
}
