import Foundation
import SwiftData

@Model
class JournalEntry: Identifiable {
    // CloudKit does not support unique constraints; UUIDs are already globally unique.
    var id: UUID = UUID()
    var date: Date = Date()
    var note: String = ""
    var plantName: String?
    
    init(
        id: UUID = UUID(),
        date: Date = Date(),
        note: String,
        plantName: String? = nil
    ) {
        self.id = id
        self.date = date
        self.note = note
        self.plantName = plantName
    }
}
