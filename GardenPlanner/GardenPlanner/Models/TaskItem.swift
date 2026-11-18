import Foundation
import SwiftData

@Model
class TaskItem: Identifiable {
    // CloudKit does not support unique constraints; UUIDs are already globally unique.
    var id: UUID = UUID()
    var title: String = ""
    var dueDate: Date = Date()
    var completed: Bool = false
    var isManual: Bool = false
    
    init(
        id: UUID = UUID(),
        title: String,
        dueDate: Date = Date(),
        completed: Bool = false,
        isManual: Bool = false
    ) {
        self.id = id
        self.title = title
        self.dueDate = dueDate
        self.completed = completed
        self.isManual = isManual
    }
}
