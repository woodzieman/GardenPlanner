import AppIntents
import Foundation
import SwiftData

// MARK: - Siri / Shortcuts across the whole app

//
// The seed-tray voice actions live in `SeedTrayIntents.swift`; this file
// deepens voice control everywhere else:
//
//   • "How's my garden?"            → GardenStatusIntent (read-only digest)
//   • "How are my seed trays?"      → SeedTrayStatusIntent
//   • "Remind me to water the tomatoes tomorrow" → AddGardenTaskIntent
//   • "Mark water the tomatoes done" → CompleteGardenTaskIntent (fuzzy match)
//   • "I harvested 3 pounds of basil" → LogHarvestIntent
//   • "Add a journal note: …"        → AddJournalEntryIntent
//   • "Open my Bench 1 tray" / "Open my back garden" → deep links that
//     launch the app straight into the detail screen (`openAppWhenRun`).
//
// Same split as everywhere else in this codebase: the logic lives in
// `GardenIntentService` (testable against an in-memory container, like
// `SeedTrayIntentService`), the intents are thin wrappers, and
// `GardenPlannerShortcuts` supplies the suggested phrases.

// MARK: - Service

enum GardenIntentService {
    /// Result of completing a task by voice: either it was open (and is now
    /// done) or it was already done — the dialog differs.
    struct CompleteTaskOutcome {
        let task: TaskItem
        let wasAlreadyComplete: Bool
    }

    // MARK: Read-only digests

    /// One-paragraph digest of gardens, tasks, and seed trays — what Siri
    /// reads back for "How's my garden?".
    static func statusSummary(context: ModelContext) -> String {
        let gardens = (try? context.fetch(FetchDescriptor<Garden>())) ?? []
        let tasks = (try? context.fetch(FetchDescriptor<TaskItem>())) ?? []
        let trays = (try? context.fetch(FetchDescriptor<SeedTray>())) ?? []
        guard !gardens.isEmpty || !tasks.isEmpty || !trays.isEmpty else {
            return "Your garden planner is empty — add a garden, a task, or a seed tray to get started."
        }

        var lines: [String] = []
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today

        if !gardens.isEmpty {
            let named = gardens.prefix(3).map { garden in
                "\(garden.name): \(garden.plantCount) plant\(garden.plantCount == 1 ? "" : "s"), \(garden.plantableZoneCount) plantable zone\(garden.plantableZoneCount == 1 ? "" : "s")"
            }
            var line = "Gardens — \(gardens.count): \(named.joined(separator: "; "))"
            if gardens.count > 3 { line += ", and \(gardens.count - 3) more" }
            lines.append(line)
        }

        let open = tasks.filter { !$0.completed }
        let overdue = open.count(where: { $0.dueDate < today })
        let dueToday = open.count(where: { $0.dueDate >= today && $0.dueDate < tomorrow })
        if overdue > 0 || dueToday > 0 {
            lines.append("Tasks — \(overdue) overdue, \(dueToday) due today.")
        } else {
            lines.append("Tasks — nothing due.")
        }

        if !trays.isEmpty {
            let sown = trays.reduce(0) { $0 + $1.sownCount }
            let ready = trays.reduce(0) { $0 + $1.readyCount }
            lines
                .append(
                    "Seed trays — \(trays.count), \(sown) cell\(sown == 1 ? "" : "s") sown, \(ready) ready to transplant."
                )
        }

        return lines.joined(separator: " ")
    }

    /// Per-tray digest for "How are my seed trays?".
    static func trayStatusSummary(context: ModelContext) -> String {
        let trays = (try? context.fetch(FetchDescriptor<SeedTray>())) ?? []
        guard !trays.isEmpty else {
            return "You have no seed trays yet. Say “new seed tray in Garden Planner” to create one."
        }
        let lines = trays.prefix(5).map { tray in
            let name = tray.name.isEmpty ? (tray.type?.name ?? "Seed Tray") : tray.name
            return "\(name): \(tray.sownCount) of \(tray.totalCells) cells sown, \(tray.germinatedCount) germinated, \(tray.readyCount) ready to transplant."
        }
        var summary = lines.joined(separator: " ")
        if trays.count > 5 {
            summary += " And \(trays.count - 5) more trays."
        }
        return summary
    }

    // MARK: Tasks

    /// Add a to-do task. `dueDate` nil means today (Siri parses "tomorrow"
    /// and friends into the Date parameter when the user says one).
    @discardableResult
    static func addTask(title: String, dueDate: Date? = nil, context: ModelContext) throws -> TaskItem {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw SeedTrayIntentError(message: "What should the task be?")
        }
        let task = TaskItem(title: trimmed, dueDate: dueDate ?? Date(), isManual: true)
        context.insert(task)
        try context.save()
        return task
    }

    /// Words too common to identify a task on their own. Word-overlap
    /// scoring subtracts them from the query, so "water the tomatoes"
    /// can no longer match "Prune the roses" on the stopword "the" alone.
    static let taskStopwords: Set<String> = [
        "the", "a", "an", "my", "our", "your", "some", "any", "up",
        "all", "to", "and", "of", "in", "on", "for", "at", "please",
    ]

    /// Fuzzy-match a task by voice against any list: exact title first,
    /// then "contains", then most shared words (stopwords excluded).
    static func matchTask(query: String, in tasks: [TaskItem]) -> TaskItem? {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return nil }
        guard !tasks.isEmpty else { return nil }

        if let exact = tasks.first(where: { $0.title.lowercased() == normalized }) { return exact }
        // Bound separately: an `if let x = chain.min(by: { … }) { … }` puts
        // two closure literals back-to-back and the parser reads the second
        // as another trailing argument to `min(by:)`.
        let contained = tasks
            .filter { $0.title.lowercased().contains(normalized) }
            .min(by: { $0.title.count < $1.title.count })
        if let contained { return contained }

        let queryWords = Set(normalized.split(separator: " ").map(String.init))
            .subtracting(Self.taskStopwords)
        guard !queryWords.isEmpty else { return nil }
        let scored = tasks.map { task -> (TaskItem, Int) in
            let words = Set(task.title.lowercased().split(separator: " ").map(String.init))
            return (task, queryWords.intersection(words).count)
        }
        return scored.filter { $0.1 > 0 }.max { $0.1 < $1.1 }?.0
    }

    /// Fuzzy-match an *open* task by voice. Completed tasks are never
    /// matched here — `completeTask` checks them separately so it can say
    /// "already done" instead of silently re-completing.
    static func bestTaskMatch(query: String, in tasks: [TaskItem]) -> TaskItem? {
        matchTask(query: query, in: tasks.filter { !$0.completed })
    }

    /// Complete the best-matching task. Throws when nothing matches; when
    /// the best match is already done, reports that instead of re-completing.
    static func completeTask(matching query: String, context: ModelContext) throws -> CompleteTaskOutcome {
        let tasks = (try? context.fetch(FetchDescriptor<TaskItem>())) ?? []
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw SeedTrayIntentError(message: "Which task should I complete?")
        }
        if let open = bestTaskMatch(query: trimmed, in: tasks) {
            open.completed = true
            try context.save()
            return CompleteTaskOutcome(task: open, wasAlreadyComplete: false)
        }
        // Matched only among completed tasks: say it's already done rather
        // than throwing "couldn't find" — the user clearly meant this task.
        if let done = matchTask(query: trimmed, in: tasks.filter(\.completed)) {
            return CompleteTaskOutcome(task: done, wasAlreadyComplete: true)
        }
        throw SeedTrayIntentError(message: "I couldn't find a task called \(trimmed).")
    }

    // MARK: Harvest + journal

    @discardableResult
    static func logHarvest(plantName: String, quantity: Int, notes: String? = nil,
                           context: ModelContext) throws -> HarvestRecord
    {
        let plant = plantName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !plant.isEmpty else {
            throw SeedTrayIntentError(message: "What did you harvest?")
        }
        let record = HarvestRecord(
            plantName: plant,
            quantity: max(1, quantity),
            notes: notes?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? notes : nil
        )
        context.insert(record)
        try context.save()
        return record
    }

    @discardableResult
    static func addJournalEntry(note: String, plantName: String? = nil, context: ModelContext) throws -> JournalEntry {
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            throw SeedTrayIntentError(message: "What should the journal entry say?")
        }
        let entry = JournalEntry(
            note: text,
            plantName: plantName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? plantName : nil
        )
        context.insert(entry)
        try context.save()
        return entry
    }

    // MARK: Entities

    /// All gardens as Siri-facing entities (for the entity query and
    /// OpenGardenIntent).
    static func gardenEntities(context: ModelContext) -> [GardenEntity] {
        guard let gardens = try? context.fetch(FetchDescriptor<Garden>()) else { return [] }
        return gardens.map { garden in
            GardenEntity(
                id: garden.id,
                name: garden.name,
                plantCount: garden.plantCount,
                zoneCount: garden.plantableZoneCount
            )
        }
    }
}

// MARK: - Garden entity + query

struct GardenEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Garden"
    static let defaultQuery = GardenEntityQuery()

    var id: UUID
    var name: String
    var plantCount: Int
    var zoneCount: Int

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(plantCount) plants · \(zoneCount) zones")
    }
}

struct GardenEntityQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [GardenEntity] {
        let context = await ModelContext(GardenPlannerApp.modelContainer)
        return GardenIntentService.gardenEntities(context: context)
            .filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [GardenEntity] {
        let context = await ModelContext(GardenPlannerApp.modelContainer)
        return GardenIntentService.gardenEntities(context: context)
    }

    func entities(matching string: String) async throws -> [GardenEntity] {
        let context = await ModelContext(GardenPlannerApp.modelContainer)
        return GardenIntentService.gardenEntities(context: context)
            .filter { $0.name.localizedCaseInsensitiveContains(string) }
    }
}

// MARK: - Read-only intents (answer without opening the app)

struct GardenStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "Garden Status"
    static let description =
        IntentDescription("Summarize your gardens, tasks, and seed trays — for example, “How's my garden?”")

    func perform() async throws -> some IntentResult {
        let context = await ModelContext(GardenPlannerApp.modelContainer)
        let summary = GardenIntentService.statusSummary(context: context)
        // Interpolated literal, not a bare String variable: `dialog:` takes
        // an IntentDialog, and this matches the pattern every other intent
        // in the app uses.
        return .result(dialog: "\(summary)")
    }
}

struct SeedTrayStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "Seed Tray Status"
    static let description =
        IntentDescription(
            "Summarize every seed tray — sown, germinated, and ready to transplant — for example, “How are my seed trays?”"
        )

    func perform() async throws -> some IntentResult {
        let context = await ModelContext(GardenPlannerApp.modelContainer)
        let summary = GardenIntentService.trayStatusSummary(context: context)
        return .result(dialog: "\(summary)")
    }
}

// MARK: - Write intents

struct AddGardenTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Garden Task"
    static let description =
        IntentDescription("Add a to-do task — for example, “Remind me to water the tomatoes tomorrow.”")

    @Parameter(title: "Task", description: "What needs doing, for example “Water the tomatoes”.")
    var taskTitle: String

    @Parameter(
        title: "Due date",
        description: "When it's due — “tomorrow”, “next Friday”, or a specific date. Defaults to today."
    )
    var dueDate: Date?

    static var parameterSummary: some ParameterSummary {
        Summary("Add task \(\.$taskTitle)")
    }

    func perform() async throws -> some IntentResult {
        let context = await ModelContext(GardenPlannerApp.modelContainer)
        let task = try GardenIntentService.addTask(title: taskTitle, dueDate: dueDate, context: context)
        let when = task.dueDate.formatted(date: .abbreviated, time: .omitted)
        return .result(dialog: "Added “\(task.title)”, due \(when).")
    }
}

struct CompleteGardenTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Complete Garden Task"
    static let description =
        IntentDescription(
            "Mark a task done — for example, “Mark water the tomatoes done.” Matches loosely, so “water tomatoes” finds “Water the tomatoes”."
        )

    @Parameter(title: "Task", description: "The task to complete, for example “Water the tomatoes”.")
    var taskTitle: String

    static var parameterSummary: some ParameterSummary {
        Summary("Complete \(\.$taskTitle)")
    }

    func perform() async throws -> some IntentResult {
        let context = await ModelContext(GardenPlannerApp.modelContainer)
        let outcome = try GardenIntentService.completeTask(matching: taskTitle, context: context)
        if outcome.wasAlreadyComplete {
            return .result(dialog: "“\(outcome.task.title)” is already marked done.")
        }
        return .result(dialog: "Completed “\(outcome.task.title)”.")
    }
}

struct LogHarvestIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Harvest"
    static let description =
        IntentDescription("Record something you harvested — for example, “I harvested 3 pounds of basil.”")

    @Parameter(title: "Plant", description: "What you harvested, for example Basil.")
    var plantName: String

    @Parameter(title: "Quantity", description: "How many.", default: 1)
    var quantity: Int

    @Parameter(title: "Notes", description: "Optional notes about the harvest.")
    var notes: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Log a \(\.$quantity) harvest of \(\.$plantName)")
    }

    func perform() async throws -> some IntentResult {
        let context = await ModelContext(GardenPlannerApp.modelContainer)
        let record = try GardenIntentService.logHarvest(
            plantName: plantName,
            quantity: quantity,
            notes: notes,
            context: context
        )
        return .result(dialog: "Logged \(record.quantity) × \(record.plantName).")
    }
}

struct AddJournalEntryIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Journal Entry"
    static let description =
        IntentDescription("Write a journal note — for example, “Add a journal note: the tomatoes set fruit today.”")

    @Parameter(title: "Note", description: "What happened in the garden.")
    var note: String

    @Parameter(title: "Plant", description: "Optional plant the note is about.")
    var plantName: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Add a journal note \(\.$note)")
    }

    func perform() async throws -> some IntentResult {
        let context = await ModelContext(GardenPlannerApp.modelContainer)
        let entry = try GardenIntentService.addJournalEntry(note: note, plantName: plantName, context: context)
        return .result(dialog: "Journal entry added: “\(entry.note)”.")
    }
}

// MARK: - Deep-link intents (open the app on a screen)

struct OpenSeedTrayIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Seed Tray"
    static let description =
        IntentDescription("Open a seed tray in Garden Planner — for example, “Open my Bench 1 tray.”")
    static let openAppWhenRun: Bool = true

    @Parameter(title: "Tray", description: "The tray to open.")
    var tray: SeedTrayEntity

    func perform() async throws -> some IntentResult {
        await DeepLinkRouter.shared.openSeedTray(tray.id)
        return .result(dialog: "Opening \(tray.name).")
    }
}

struct OpenGardenIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Garden"
    static let description = IntentDescription("Open a garden in Garden Planner — for example, “Open my back garden.”")
    static let openAppWhenRun: Bool = true

    @Parameter(title: "Garden", description: "The garden to open.")
    var garden: GardenEntity

    func perform() async throws -> some IntentResult {
        await DeepLinkRouter.shared.openGarden(garden.id)
        return .result(dialog: "Opening \(garden.name).")
    }
}

// MARK: - Suggested phrases (Shortcuts / Siri discovery)

//
// The app's single AppShortcutsProvider: the metadata processor allows at
// most one per target, so the seed-tray phrases (sow / mark / create tray)
// from SeedTrayIntents.swift live here too.

struct GardenPlannerShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: GardenStatusIntent(),
            phrases: [
                "How's my garden in \(.applicationName)",
                "\(.applicationName) garden status",
                "Garden summary in \(.applicationName)",
            ],
            shortTitle: "Garden Status",
            systemImageName: "leaf.fill"
        )
        // No AppShortcut for SeedTrayStatusIntent: the system allows at most
        // 10 shortcuts per app, and "How's my garden?" already folds the
        // tray roll-up into its digest. The intent + service stay for the
        // tray-only phrasing if a slot ever frees up.
        AppShortcut(
            intent: AddGardenTaskIntent(),
            phrases: [
                "Add a task in \(.applicationName)",
                "Remind me in \(.applicationName)",
                "\(.applicationName) new task",
            ],
            shortTitle: "Add Task",
            systemImageName: "checklist"
        )
        AppShortcut(
            intent: CompleteGardenTaskIntent(),
            phrases: [
                "Complete a task in \(.applicationName)",
                "Mark a task done in \(.applicationName)",
            ],
            shortTitle: "Complete Task",
            systemImageName: "checkmark.circle"
        )
        AppShortcut(
            intent: LogHarvestIntent(),
            phrases: [
                "Log a harvest in \(.applicationName)",
                "I harvested something in \(.applicationName)",
            ],
            shortTitle: "Log Harvest",
            systemImageName: "cart.fill"
        )
        AppShortcut(
            intent: AddJournalEntryIntent(),
            phrases: [
                "Add a journal entry in \(.applicationName)",
                "\(.applicationName) journal note",
            ],
            shortTitle: "Journal Entry",
            systemImageName: "book.fill"
        )
        AppShortcut(
            intent: OpenSeedTrayIntent(),
            phrases: [
                "Open my seed tray in \(.applicationName)",
                "\(.applicationName) open tray",
            ],
            shortTitle: "Open Tray",
            systemImageName: "arrow.up.forward.app"
        )
        AppShortcut(
            intent: OpenGardenIntent(),
            phrases: [
                "Open my garden in \(.applicationName)",
                "\(.applicationName) open garden",
            ],
            shortTitle: "Open Garden",
            systemImageName: "arrow.up.forward.app"
        )

        // Seed-tray phrases (moved from the removed SeedTrayShortcuts —
        // only one AppShortcutsProvider is allowed per target).
        AppShortcut(
            intent: SowSeedCellsIntent(),
            phrases: [
                "Start seeds in \(.applicationName)",
                "Sow seeds in \(.applicationName)",
                "\(.applicationName) start seeds",
            ],
            shortTitle: "Start Seeds",
            systemImageName: "square.grid.3x3.fill"
        )
        AppShortcut(
            intent: MarkSeedCellsIntent(),
            phrases: [
                "Update seed tray in \(.applicationName)",
                "\(.applicationName) seed tray update",
            ],
            shortTitle: "Update Seed Tray",
            systemImageName: "sprout.fill"
        )
        AppShortcut(
            intent: CreateSeedTrayIntent(),
            phrases: [
                "New seed tray in \(.applicationName)",
                "\(.applicationName) new tray",
            ],
            shortTitle: "New Seed Tray",
            systemImageName: "plus.square.on.square"
        )
    }
}
