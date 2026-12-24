import SwiftUI
import SwiftData
import UIKit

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
