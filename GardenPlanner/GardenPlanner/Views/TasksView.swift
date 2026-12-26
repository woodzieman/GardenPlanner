import SwiftData
import SwiftUI
import UIKit

/// Tasks view — derived from calendar + manual tasks.
/// Shows "do this now" list with push notification support (Phase 2).
struct TasksView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \TaskItem.dueDate) private var tasks: [TaskItem]
    @State private var showingNewTask = false
    @State private var showingTaskLibrary = false
    @State private var newTaskTitle = ""
    @State private var newTaskDueDate = Date()

    /// Single source of "today" (start of day) — refreshed when the calendar day rolls over.
    @State private var _today: Date?

    init() {
        self._today = Calendar.current.startOfDay(for: Date())
    }

    /// The current day, refreshing the cached value if the day has changed.
    private func ensureToday() -> Date {
        let now = Calendar.current.startOfDay(for: Date())
        if let stored = _today, !Calendar.current.isDate(stored, inSameDayAs: now) {
            _today = now
        }
        return _today ?? now
    }

    @State private var showCompleted = false

    var body: some View {
        NavigationStack {
            List {
                // Overdue
                overdueTasksSection

                // Today
                todayTasksSection

                // Future (manual and calendar-derived tasks both live here)
                futureTasksSection

                completedSection

                // Discoverability: the library is one toolbar tap away, but a
                // brand-new user with an empty list never sees the toolbar
                // affordance as clearly as an inline one.
                libraryEntrySection
            }
            .navigationTitle("Tasks")
            // G-5: pull-to-refresh re-checks the day rollover, so a list left
            // open overnight re-sorts into Overdue/Today without relaunching.
            .refreshable {
                _today = Calendar.current.startOfDay(for: Date())
            }
            .toolbar {
                ToolbarItemGroup(placement: .confirmationAction) {
                    // Common-task library: 50 curated jobs, one tap each.
                    Button {
                        showingTaskLibrary = true
                    } label: {
                        Label("Browse Common Tasks", systemImage: "square.grid.2x2")
                    }
                    Button {
                        showingNewTask = true
                    } label: {
                        Label("Add Task", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingNewTask) {
                NewTaskSheet()
            }
            .sheet(isPresented: $showingTaskLibrary) {
                TaskLibrarySheet()
            }
        }
    }

    @ViewBuilder
    private var overdueTasksSection: some View {
        // `isOverdue` is the single definition (also used by the tab badge).
        let overdue = tasks.filter(\.isOverdue)
        if !overdue.isEmpty {
            Section("Overdue") {
                ForEach(overdue) { task in
                    TaskRow(task: task)
                        .listRowSeparator(.hidden)
                }
                .onDelete { indexSet in
                    deleteTasks(at: indexSet)
                }
            }
        }
    }

    @ViewBuilder
    private var todayTasksSection: some View {
        let today = ensureToday()
        let todayTasks = tasks.filter { Calendar.current.isDate($0.dueDate, inSameDayAs: today) && !$0.completed }
        if !todayTasks.isEmpty {
            Section("Today") {
                ForEach(todayTasks) { task in
                    TaskRow(task: task)
                        .listRowSeparator(.hidden)
                }
                .onDelete { indexSet in
                    deleteTasks(at: indexSet)
                }
            }
        }
    }

    @ViewBuilder
    private var futureTasksSection: some View {
        let today = ensureToday()
        let future = tasks.filter { $0.dueDate > today && !$0.completed }
        if !future.isEmpty {
            Section("Upcoming") {
                ForEach(future) { task in
                    TaskRow(task: task)
                        .listRowSeparator(.hidden)
                }
                .onDelete { indexSet in
                    deleteTasks(at: indexSet)
                }
            }
        }
    }

    // Completed tasks used to vanish from the list entirely with no way to
    // un-complete them (audit §4.6). They now live in a collapsible section.
    @ViewBuilder
    private var completedSection: some View {
        let done = tasks.filter(\.completed)
        if !done.isEmpty {
            Section("Completed") {
                if showCompleted {
                    ForEach(done) { task in
                        TaskRow(task: task)
                            .listRowSeparator(.hidden)
                    }
                } else {
                    Button {
                        // GUI #14: honor Reduce Motion.
                        if reduceMotion {
                            showCompleted = true
                        } else {
                            withAnimation { showCompleted = true }
                        }
                    } label: {
                        Label(
                            "Show \(done.count) completed task\(done.count == 1 ? "" : "s")",
                            systemImage: "checkmark.circle"
                        )
                    }
                }
            }
        }
    }

    /// Inline entry point to the common-task catalog. Shown always, but only
    /// as a single quiet row so it never competes with real tasks.
    @ViewBuilder
    private var libraryEntrySection: some View {
        Section {
            Button {
                showingTaskLibrary = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "square.grid.2x2")
                        .foregroundStyle(Color.gardenPrimary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Browse \(TaskLibrary.all.count) common tasks")
                            .font(Font.gardenBody)
                        Text("Seasonal jobs grouped by category — add any with one tap.")
                            .font(Font.gardenCaption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            .listRowSeparator(.hidden)
        }
    }

    private func deleteTasks(at offsets: IndexSet) {
        for index in offsets {
            if let task = tasks[safe: index] {
                modelContext.delete(task)
            }
        }
    }
}

// MARK: - Task Row

struct TaskRow: View {
    @Environment(\.modelContext) private var modelContext
    let task: TaskItem

    var body: some View {
        HStack(spacing: 8) {
            Button {
                task.completed.toggle()
                // GUI #6: tactile confirmation for the app's most-tapped control.
                UIImpactFeedbackGenerator(style: task.completed ? .medium : .light).impactOccurred()
            } label: {
                Image(systemName: task.completed ? "checkmark.circle.fill" : "circle")
                    .accessibilityLabel(task.completed ? "Task completed" : "Task not completed")
                    .accessibilityValue(task.completed ? "Completed" : "Not completed")
                    .foregroundStyle(task
                        .completed ? .green : (Calendar.current.startOfDay(for: task.dueDate) < today ? .red : .gray))
            }
            .buttonStyle(.plain)
            .accessibilityHint(task.completed ? "Mark task as not completed" : "Mark task as completed")

            Text(task.title)
                .font(.body)
                .strikethrough(task.completed, color: .gray)
                .foregroundStyle(task.completed ? .secondary : .primary)

            Spacer()

            if !task.isManual {
                Text(task.dueDate, style: .date)
                    .accessibilityLabel("Due date")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Image(systemName: task.isManual ? "plus.circle.fill" : "calendar.badge.clock")
                .accessibilityLabel(task.isManual ? "Manual task" : "Calendar-derived task")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        // GUI #7: long-press actions on task rows.
        .contextMenu {
            Button(task.completed ? "Mark Not Completed" : "Mark Completed") {
                task.completed.toggle()
                UINotificationFeedbackGenerator().notificationOccurred(task.completed ? .success : .warning)
            }
            Button("Delete", role: .destructive) {
                modelContext.delete(task)
            }
        }
    }

    private var today: Date {
        Calendar.current.startOfDay(for: Date())
    }
}

// MARK: - New Task Sheet

struct NewTaskSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var title = ""
    @State private var dueDate = Date().addingTimeInterval(86400) // Tomorrow

    var body: some View {
        NavigationStack {
            Form {
                Section("Task Details") {
                    TextField("Task title", text: $title)
                    DatePicker("Due date", selection: $dueDate, displayedComponents: [.date])
                }
            }
            .navigationTitle("New Task")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveTask() }
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func saveTask() {
        let task = TaskItem(
            title: title,
            dueDate: dueDate,
            completed: false,
            isManual: true
        )
        modelContext.insert(task)

        title = ""
        dismiss()
    }
}

// G-9 (GUI audit 2026-12-17): seeded preview — see PreviewData in DesignSystem.swift.
#Preview {
    TasksView()
        .previewEnvironment()
}
