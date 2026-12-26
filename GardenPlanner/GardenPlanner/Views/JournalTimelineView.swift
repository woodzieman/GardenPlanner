import SwiftData
import SwiftUI
import UIKit

/// Journal Timeline (idea #9 from the 2026-12-16 brainstorm) — per-plant
/// photo time-lapse. Groups journal entries that carry photos by plant and
/// shows them oldest → newest, so you can watch a bed or a crop grow through
/// the season.
struct JournalTimelineView: View {
    @Query(sort: \JournalEntry.date) private var allEntries: [JournalEntry]

    // G-2 (GUI audit): the 110 pt tile was hard-coded, so photos stayed tiny
    // at accessibility text sizes. ScaledMetric keeps proportions while
    // allowing growth with the user's text size.
    @ScaledMetric(relativeTo: .body) private var tileSide: CGFloat = 110

    private var photoEntries: [JournalEntry] {
        allEntries.filter { $0.photoData != nil }
    }

    /// plantName (or "General") → entries, oldest first.
    private var grouped: [(plant: String, entries: [JournalEntry])] {
        let byPlant = Dictionary(grouping: photoEntries) { entry in
            let name = entry.plantName?.trimmingCharacters(in: .whitespaces) ?? ""
            return name.isEmpty ? "General" : name
        }
        return byPlant
            .map { (plant: $0.key, entries: $0.value.sorted { $0.date < $1.date }) }
            .sorted { $0.plant < $1.plant }
    }

    var body: some View {
        NavigationStack {
            List {
                if photoEntries.isEmpty {
                    ContentUnavailableView(
                        "No Photos Yet",
                        systemImage: "camera",
                        description: Text("Add photos to journal notes, and each plant grows a season time-lapse here.")
                    )
                } else {
                    ForEach(grouped, id: \.plant) { group in
                        Section(group.plant) {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(alignment: .bottom, spacing: 12) {
                                    ForEach(group.entries) { entry in
                                        NavigationLink {
                                            JournalPhotoDetail(entry: entry)
                                        } label: {
                                            VStack(spacing: 4) {
                                                thumbnail(entry)
                                                Text(entry.date, style: .date)
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }

                    Section {
                        Text(
                            "\(photoEntries.count) photo\(photoEntries.count == 1 ? "" : "s") across \(grouped.count) subject\(grouped.count == 1 ? "" : "s"). Snap one photo of the same plant monthly to build a season time-lapse."
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Photo Timeline")
        }
    }

    @ViewBuilder
    private func thumbnail(_ entry: JournalEntry) -> some View {
        if let data = entry.photoData, let uiImage = UIImage(data: data) {
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFill()
                .frame(width: tileSide, height: tileSide)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        } else {
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.gray.opacity(0.2))
                .frame(width: tileSide, height: tileSide)
                .overlay { Image(systemName: "photo").foregroundStyle(.secondary) }
        }
    }
}

// MARK: - Full-screen photo detail

struct JournalPhotoDetail: View {
    let entry: JournalEntry
    @State private var zoomed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let data = entry.photoData, let uiImage = UIImage(data: data) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                        .onTapGesture { withAnimation { zoomed.toggle() } }
                        // G-3: bare tap gestures are invisible to VoiceOver as
                        // actionable — add the button trait + state announcement.
                        .accessibilityAddTraits(.isButton)
                        .accessibilityLabel(zoomed ? "Zoom out photo" : "Zoom in photo")
                        .accessibilityValue(zoomed ? "2× zoom" : "fitted to screen")
                        .scaleEffect(zoomed ? 2 : 1)
                }

                Text(entry.date, style: .date)
                    .font(.headline)
                if let plant = entry.plantName, !plant.isEmpty {
                    Text(plant)
                        .font(.subheadline)
                        .foregroundStyle(Color.gardenPrimary)
                }
                if !entry.note.isEmpty {
                    Text(entry.note)
                        .font(.body)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(entry.date.formatted(.dateTime.month().day()))
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    JournalTimelineView()
        .previewEnvironment()
}
