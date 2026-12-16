import Foundation
import SwiftData

@Model
class JournalEntry: Identifiable {
    // CloudKit does not support unique constraints; UUIDs are already globally unique.
    var id: UUID = UUID()
    var date: Date = Date()
    var note: String = ""
    var plantName: String?
    /// Optional photo (compressed JPEG, ≤1024px on the long edge — stays well
    /// under CloudKit's record limits). Powers the Photo Timeline time-lapse.
    var photoData: Data?
    
    init(
        id: UUID = UUID(),
        date: Date = Date(),
        note: String,
        plantName: String? = nil,
        photoData: Data? = nil
    ) {
        self.id = id
        self.date = date
        self.note = note
        self.plantName = plantName
        self.photoData = photoData
    }
}
