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
        // Trim stray whitespace so "Water beds " and "Water beds" are
        // the same task in lists and dedupe.
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.dueDate = dueDate
        self.completed = completed
        self.isManual = isManual
    }

    /// Past its due date and not done yet — the one definition every
    /// badge/count uses, instead of each view re-deriving it.
    var isOverdue: Bool {
        !completed && dueDate < Calendar.current.startOfDay(for: Date())
    }
}
