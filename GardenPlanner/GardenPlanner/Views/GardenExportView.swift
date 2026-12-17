import SwiftUI
import SwiftData
import UIKit

/// Sheet for exporting a garden to JSON (written to a file, then shared through
/// the system share sheet) and importing a garden from a JSON file — the
/// on-device "share a map with a partner" capability. Importing creates a *new*
/// garden; it never overwrites an existing one.
struct GardenExportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \Garden.name) private var gardens: [Garden]

    @State private var exportGardenID: UUID?
    @State private var showingImporter = false
    @State private var errorMessage: String?
    @State private var importSummary: String? = nil
    @State private var shareURL: URL?

    var body: some View {
        NavigationStack {
            Form {
                Section("Export") {
                    if gardens.isEmpty {
                        Text("No gardens yet.")
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("Garden to export", selection: $exportGardenID) {
                            Text("Select…").tag(nil as UUID?)
                            ForEach(gardens) { garden in
                                Text(garden.name).tag(garden.id)
                            }
                        }

                        if let garden = selectedExportGarden {
                            Button("Export garden to JSON") {
                                let fileURL = URL.temporaryDirectory
                                    .appendingPathComponent(exportFileName(for: garden))
                                if let payload = GardenExportService.encode(garden) {
                                    try? payload.write(to: fileURL)
                                    shareURL = fileURL
                                }
                            }
                        }
                    }
                }

                Section("Import") {
                    Button("Import garden from file …") {
                        errorMessage = nil
                        showingImporter = true
                    }
                    Text("Creates a new garden from a .json export (from this app or another device).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Export / Import")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                importFile(result)
            }
            .alert("Import complete", isPresented: Binding(
                get: { importSummary != nil },
                set: { if !$0 { importSummary = nil } }
            )) {
                Button("Done") { dismiss() }
            } message: {
                Text(importSummary ?? "")
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

        }
        .sheet(isPresented: Binding(
            get: { shareURL != nil },
            set: { if !$0 { shareURL = nil } }
        )) {
            if let shareURL {
                ShareSheet(item: shareURL)
            } else {
                EmptyView()
            }
        }
    }

    private var selectedExportGarden: Garden? {
        gardens.first(where: { $0.id == exportGardenID })
    }

    private func exportFileName(for garden: Garden) -> String {
        let base = garden.name
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "_")
            .components(separatedBy: CharacterSet(charactersIn: "/\\:*?\"<> |"))
            .joined()
        return String((base.isEmpty ? "garden" : base).prefix(60)) + ".json"
    }

    private func importFile(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            guard let data = try? Data(contentsOf: url) else {
                errorMessage = "Could not read the selected file."
                return
            }
            guard let export = GardenExportService.decode(data) else {
                errorMessage = "That file isn't a GardenPlanner export."
                return
            }
            let garden = GardenExportService.makeGarden(from: export)
            assignVarieties(in: garden)
            modelContext.insert(garden)
            do {
                try modelContext.save()
                // Confirm via alert and keep the sheet open until the user
                // taps Done (the old inline text was dismissed unseen).
                importSummary = "Imported \(garden.name) — \(garden.surfaceZones?.count ?? 0) zone(s), \(garden.plantInstances?.count ?? 0) plant(s)."
            } catch {
                errorMessage = "Import failed: \(error.localizedDescription)"
            }
        case .failure:
            errorMessage = "Import cancelled."
        }
    }

    /// Best-effort: give imported plants a resolved `variety` via the DB.
    private func assignVarieties(in garden: Garden) {
        for plant in (garden.plantInstances ?? []) {
            if let variety = PlantDatabaseService.shared.search(query: plant.varietyName).first {
                plant.variety = variety
            }
        }
    }
}

/// On-device share sheet (file URL) — a stable, version-independent wrapper
/// around `UIActivityViewController`.
struct ShareSheet: UIViewControllerRepresentable {
    let item: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(
            activityItems: [item],
            applicationActivities: nil
        )
        if let anchor = controller.popoverPresentationController {
            anchor.sourceView = nil
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
