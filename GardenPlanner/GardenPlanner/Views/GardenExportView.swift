import SwiftData
import SwiftUI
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
    // G-11: the export used to jump straight from the button to the share
    // sheet. Now it lands on a preview (summary + JSON sample + size) with the
    // share action inside it.
    @State private var exportPreview: ExportPreview?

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
                                buildExport(for: garden)
                            }
                            .accessibilityLabel("Create a JSON export of this garden and preview it")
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
        // G-11: preview before sharing — contents, size, and the share action
        // all live in one sheet, so nothing leaves the device unreviewed.
        .sheet(item: $exportPreview) { preview in
            NavigationStack {
                List {
                    Section("Export preview") {
                        Text(preview.summary)
                            .font(.subheadline)
                            .accessibilityLabel("Export contents: \(preview.summary)")
                        LabeledContent("File", value: preview.fileName)
                        LabeledContent("Size", value: ByteCountFormatter.string(
                            fromByteCount: Int64(preview.byteCount), countStyle: .file
                        ))
                    }
                    Section {
                        ScrollView {
                            Text(preview.jsonSample)
                                .font(.system(.caption2, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 260)
                    } header: {
                        Text("JSON contents (truncated)")
                    }
                }
                .navigationTitle("Preview export")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { exportPreview = nil }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        ShareLink(item: preview.url) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                        .accessibilityLabel("Share this export file")
                    }
                }
            }
        }
    }

    /// G-11: build the export file, then present the preview sheet.
    private func buildExport(for garden: Garden) {
        let fileURL = URL.temporaryDirectory.appendingPathComponent(exportFileName(for: garden))
        guard let payload = GardenExportService.encode(garden) else {
            errorMessage = "Could not encode this garden for export."
            return
        }
        do {
            try payload.write(to: fileURL)
        } catch {
            errorMessage = "Could not create the export file: \(error.localizedDescription)"
            return
        }
        let sample = String(data: payload.prefix(1500), encoding: .utf8) ?? ""
        exportPreview = ExportPreview(
            url: fileURL,
            fileName: exportFileName(for: garden),
            byteCount: payload.count,
            jsonSample: sample + (payload.count > 1500 ? "\n…" : ""),
            summary: "\(garden.name): \(garden.surfaceZones?.count ?? 0) zone(s), \(garden.plantCount) plant(s)"
        )
    }

    /// Identifiable wrapper so the preview can drive `.sheet(item:)`.
    private struct ExportPreview: Identifiable {
        let id = UUID()
        let url: URL
        let fileName: String
        let byteCount: Int
        let jsonSample: String
        let summary: String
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
        case let .success(urls):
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
        for plant in garden.plantInstances ?? [] {
            if let variety = PlantDatabaseService.shared.search(query: plant.varietyName).first {
                plant.variety = variety
            }
        }
    }
}

// G-11: the hand-rolled ShareSheet wrapper is gone — the export preview sheet
// uses SwiftUI's ShareLink directly (it presents the same system share sheet
// and handles iPad popover anchoring).

// G-9 (GUI audit 2026-12-17): seeded preview — see PreviewData in DesignSystem.swift.
#Preview {
    GardenExportView()
        .previewEnvironment()
}
