import SwiftUI
import SwiftData
import PhotosUI
import UIKit
import ImageIO

/// Journal view — per-plant/zone notes, dated entries, season archive.
/// Entries can carry a photo; the Photo Timeline turns those into a per-plant
/// season time-lapse (idea #9, 2026-12-16 brainstorm).
struct JournalView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \JournalEntry.date, order: .reverse) private var entries: [JournalEntry]
    @State private var showingNewEntry = false
    @State private var pendingDeletes: [JournalEntry] = []
    @State private var showDeleteConfirm = false
    
    var body: some View {
        NavigationStack {
            List {
                if entries.isEmpty {
                    ContentUnavailableView(
                        "No Journal Entries",
                        systemImage: "journal.text",
                        description: Text("Start recording notes about your garden.")
                    )
                }
                
                ForEach(entries) { entry in
                    JournalEntryRow(entry: entry)
                        // G-13: match Tasks/Reminders/Layout — long-press
                        // Delete routes through the same confirmation dialog
                        // as swipe, instead of swipe-only.
                        .contextMenu {
                            Button("Delete", role: .destructive) {
                                pendingDeletes = [entry]
                                showDeleteConfirm = true
                            }
                        }
                }
                .onDelete { indexSet in
                    // GUI #8: journal entries used to vanish on swipe with no
                    // confirmation — notes are irreplaceable.
                    pendingDeletes = indexSet.compactMap { entries[safe: $0] }
                    if !pendingDeletes.isEmpty { showDeleteConfirm = true }
                }
            }
            .navigationTitle("Journal")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    NavigationLink {
                        JournalTimelineView()
                    } label: {
                        Label("Photo Timeline", systemImage: "clock.arrow.circlepath")
                    }
                    .accessibilityLabel("Open the photo time-lapse timeline")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        showingNewEntry = true
                    } label: {
                        Label("New Note", systemImage: "plus")
                    }
                    .accessibilityLabel("Create a new journal note")
                }
            }
            .sheet(isPresented: $showingNewEntry) {
                NewJournalEntrySheet(availablePlants: availablePlants())
            }
            .confirmationDialog(
                "Delete \(pendingDeletes.count) journal \(pendingDeletes.count == 1 ? "entry" : "entries")?",
                isPresented: $showDeleteConfirm
            ) {
                Button("Delete", role: .destructive) {
                    for entry in pendingDeletes { modelContext.delete(entry) }
                    pendingDeletes = []
                    UINotificationFeedbackGenerator().notificationOccurred(.warning)
                }
                Button("Cancel", role: .cancel) { pendingDeletes = [] }
            } message: {
                Text("This cannot be undone.")
            }
        }
    }
    
    private func availablePlants() -> [String] {
        guard let garden = try? modelContext.fetch(FetchDescriptor<Garden>()).first else { return [] }
        return (garden.plantInstances ?? []).map { $0.varietyName }
    }
    
}

// MARK: - Journal Entry Row

struct JournalEntryRow: View {
    let entry: JournalEntry
    // G-2 (GUI audit): thumbnail scales with Dynamic Type instead of staying
    // fixed at 52pt at accessibility sizes.
    @ScaledMetric(relativeTo: .body) private var thumbnailSide: CGFloat = 52
    
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if let data = entry.photoData, let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: thumbnailSide, height: thumbnailSide)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            
            VStack(alignment: .leading, spacing: 4) {
                if !entry.note.isEmpty {
                    Text(entry.note)
                        .font(.body)
                }
                
                HStack(spacing: 6) {
                    Text(entry.date, style: .date)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    
                    if let plantName = entry.plantName, !plantName.isEmpty {
                        Text("· \(plantName)")
                            .font(.caption)
                            .foregroundStyle(Color.gardenPrimary)
                    }
                    
                    Text("· \(entry.date, style: .time)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - New Journal Entry Sheet

struct NewJournalEntrySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    // G-2 (GUI audit): photo preview scales with Dynamic Type.
    @ScaledMetric(relativeTo: .title) private var photoSide: CGFloat = 64
    
    let availablePlants: [String]
    
    @State private var date = Date()
    @State private var note = ""
    @State private var selectedPlant = ""
    @State private var isSaving = false
    @State private var photoItem: PhotosPickerItem?
    @State private var photoData: Data?
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Date & Time") {
                    DatePicker("Date", selection: $date, displayedComponents: [.date, .hourAndMinute])
                        .datePickerStyle(.compact)
                }
                
                Section("Note") {
                    TextEditor(text: $note)
                        .frame(minHeight: 100)
                }
                
                Section("Photo (optional)") {
                    if let photoData,
                       let uiImage = UIImage(data: photoData) {
                        HStack {
                            Image(uiImage: uiImage)
                                .resizable()
                                .scaledToFill()
                                .frame(width: photoSide, height: photoSide)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            
                            Spacer()
                            
                            Button("Remove", role: .destructive) {
                                self.photoData = nil
                                photoItem = nil
                            }
                            .font(.caption)
                        }
                    } else {
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            Label("Add photo", systemImage: "camera")
                        }
                        .accessibilityLabel("Attach a photo to this journal entry")
                    }
                }
                
                if !availablePlants.isEmpty {
                    Section("Plant") {
                        Picker("Select Plant (optional)", selection: $selectedPlant) {
                            Text("— None —").tag("")
                            ForEach(availablePlants, id: \.self) { plant in
                                Text(plant).tag(plant)
                            }
                        }
                    }
                }
            }
            .navigationTitle("New Note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveEntry() }
                        .disabled(
                            note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                && photoData == nil
                        )
                }
            }
            .onChange(of: photoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let raw = try? await newItem.loadTransferable(type: Data.self) {
                        photoData = Self.compressForCloudKit(raw)
                    }
                }
            }
        }
    }
    
    private func saveEntry() {
        let entry = JournalEntry(
            date: date,
            note: note,
            plantName: selectedPlant.isEmpty ? nil : selectedPlant,
            photoData: photoData
        )
        modelContext.insert(entry)
        // GUI #6: tactile save confirmation.
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        
        note = ""
        selectedPlant = ""
        photoData = nil
        photoItem = nil
        isSaving = false
        dismiss()
    }
    
    // MARK: - CloudKit upload budget (audit §9.7 — named, not magic numbers)

    /// Long-edge cap for journal photos. CloudKit records have a hard size
    /// limit, so images are downscaled before encoding.
    private static let cloudKitPhotoMaxPixelSize = 1024
    /// JPEG quality for the downscaled copy — low enough to stay well inside
    /// the record limit, high enough to keep photos legible.
    private static let cloudKitPhotoJPEGQuality: CGFloat = 0.6

    /// Downscale to ≤`cloudKitPhotoMaxPixelSize`px on the long edge and
    /// re-encode as JPEG so the bytes stay comfortably inside CloudKit's
    /// record size limits.
    static func compressForCloudKit(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(
                source, 0,
                [kCGImageSourceCreateThumbnailFromImageAlways: true,
                 kCGImageSourceThumbnailMaxPixelSize: cloudKitPhotoMaxPixelSize,
                 kCGImageSourceShouldCache: false] as CFDictionary
              )
        else { return data }
        let uiImage = UIImage(cgImage: thumbnail)
        return uiImage.jpegData(compressionQuality: cloudKitPhotoJPEGQuality) ?? data
    }
}



// G-9 (GUI audit 2026-12-17): seeded preview — see PreviewData in DesignSystem.swift.
#Preview {
    JournalView()
        .previewEnvironment()
}
