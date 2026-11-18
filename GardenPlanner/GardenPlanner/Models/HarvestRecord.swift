import Foundation
import SwiftData

@Model
class HarvestRecord: Identifiable {
    // CloudKit does not support unique constraints; UUIDs are already globally unique.
    var id: UUID = UUID()
    var plantName: String = ""
    var quantity: Int = 1
    var harvestDate: Date = Date()
    var notes: String?
    
    init(
        id: UUID = UUID(),
        plantName: String,
        quantity: Int = 1,
        harvestDate: Date = Date(),
        notes: String? = nil
    ) {
        self.id = id
        self.plantName = plantName
        self.quantity = quantity
        self.harvestDate = harvestDate
        self.notes = notes
    }
}
