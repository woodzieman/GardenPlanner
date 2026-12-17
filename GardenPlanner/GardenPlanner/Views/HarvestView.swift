import SwiftUI
import SwiftData
import UIKit

/// Harvest view — yield logs, season-over-season analytics.
/// Records what was harvested, when, and how much.
struct HarvestView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \HarvestRecord.harvestDate) private var harvests: [HarvestRecord]
    @Query(sort: \Garden.name) private var gardens: [Garden]
    @State private var showingNewHarvest = false
    @State private var pendingHarvestDeletes: [HarvestRecord] = []
    @State private var showHarvestDeleteConfirm = false
    
    var body: some View {
        NavigationStack {
            List {
                // Summary stats
                summarySection
                
                // Harvest logs
                Section("Harvest Records (\(harvests.count))") {
                    ForEach(harvests) { record in
                        harvestRow(record)
                            // G-13: match Tasks/Reminders/Layout — long-press
                            // Delete routes through the same confirmation
                            // dialog as swipe, instead of swipe-only.
                            .contextMenu {
                                Button("Delete", role: .destructive) {
                                    pendingHarvestDeletes = [record]
                                    showHarvestDeleteConfirm = true
                                }
                            }
                    }
                    .onDelete { indexSet in
                        // GUI #8: confirm before deleting harvest records.
                        pendingHarvestDeletes = indexSet.compactMap { harvests[safe: $0] }
                        if !pendingHarvestDeletes.isEmpty { showHarvestDeleteConfirm = true }
                    }
                }
                
                // Season analytics
                seasonAnalyticsSection
            }
            .navigationTitle("Harvest")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        showingNewHarvest = true
                    } label: {
                        Label("Log Harvest", systemImage: "leaf")
                    }
                    .accessibilityLabel("Log a new harvest record")
                }
            }
            .sheet(isPresented: $showingNewHarvest) {
                NewHarvestSheet()
            }
            .confirmationDialog(
                "Delete \(pendingHarvestDeletes.count) harvest \(pendingHarvestDeletes.count == 1 ? "record" : "records")?",
                isPresented: $showHarvestDeleteConfirm
            ) {
                Button("Delete", role: .destructive) {
                    for record in pendingHarvestDeletes { modelContext.delete(record) }
                    pendingHarvestDeletes = []
                    UINotificationFeedbackGenerator().notificationOccurred(.warning)
                }
                Button("Cancel", role: .cancel) { pendingHarvestDeletes = [] }
            } message: {
                Text("This cannot be undone.")
            }
        }
    }
    
    private var summarySection: some View {
        let totalYield = harvests.reduce(0) { $0 + $1.quantity }
        let totalEntries = harvests.count
        let uniquePlants = Set(harvests.map { $0.plantName }).count
        
        return Section("Season Summary") {
            HStack {
                Text("Total Records")
                Spacer()
                Text("\(totalEntries)")
                    .foregroundStyle(.secondary)
            }
            
            HStack {
                Text("Total Yield")
                Spacer()
                Text("\(totalYield) units")
                    .foregroundStyle(.secondary)
            }
            
            HStack {
                Text("Plant Types Harvested")
                Spacer()
                Text("\(uniquePlants)")
                    .foregroundStyle(.secondary)
            }
        }
    }
    
    @ViewBuilder
    private var seasonAnalyticsSection: some View {
        let topHarvested = topHarvestedPlants()
        if !topHarvested.isEmpty {
        Section("Top Harvested") {
            ForEach(Array(topHarvested.enumerated()), id: \.offset) { index, plant in
                HStack {
                    Text("\(index + 1). \(plant.name)")
                    Spacer()
                    Text("\(plant.total) units")
                        .foregroundStyle(Color.gardenPrimary)
                }
                .font(.caption)
            }
        }
        }
    }
    
    private func harvestRow(_ record: HarvestRecord) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "leaf.fill")
                .accessibilityLabel("Harvest icon")
                .foregroundStyle(Color.gardenPrimary)
                .font(.title3)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(record.plantName)
                    .font(.body)
                    .fontWeight(.medium)
                
                HStack(spacing: 4) {
                    Text("📅 \(record.harvestDate, style: .date)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    
                    Text("· \(record.quantity) units")
                        .font(.caption)
                        .foregroundStyle(Color.gardenPrimary)
                    
                    if let notes = record.notes, !notes.isEmpty {
                        Text("· \(notes)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
    
    private func topHarvestedPlants() -> [(name: String, total: Int)] {
        let grouped = Dictionary(grouping: harvests) { $0.plantName }
        return grouped.map { name, records in
            (name: name, total: records.reduce(0) { $0 + $1.quantity })
        }
        .sorted { $0.total > $1.total }
        .prefix(5)
        .map { ($0.name, $0.total) }
    }
}

// MARK: - New Harvest Sheet

struct NewHarvestSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    
    @State private var plantName = ""
    @State private var quantity = 1
    @State private var harvestDate = Date()
    @State private var notes = ""
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Harvest Details") {
                    TextField("Plant name (e.g., 'Tomato Celebrity')", text: $plantName)
                    
                    Stepper("Quantity: \(quantity) units", value: $quantity, in: 1...1000)
                    
                    DatePicker("Harvest date", selection: $harvestDate, displayedComponents: [.date])
                    
                    TextField("Notes (optional)", text: $notes)
                }
            }
            .navigationTitle("Log Harvest")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveHarvest() }
                        .disabled(plantName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
    
    private func saveHarvest() {
        let record = HarvestRecord(
            plantName: plantName,
            quantity: quantity,
            harvestDate: harvestDate,
            notes: notes
        )
        modelContext.insert(record)
        // GUI #6: tactile save confirmation.
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        
        plantName = ""
        quantity = 1
        notes = ""
        dismiss()
    }
}


// G-9 (GUI audit 2026-12-17): seeded preview — see PreviewData in DesignSystem.swift.
#Preview {
    HarvestView()
        .previewEnvironment()
}
