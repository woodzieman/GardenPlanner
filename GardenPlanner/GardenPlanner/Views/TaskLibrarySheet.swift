import SwiftData
import SwiftUI
import UIKit

// MARK: - Common task picker

//
// The sheet behind the Tasks toolbar's "Browse Tasks" button. It presents
// `TaskLibrary`'s 50 curated jobs, grouped into category chips and filterable
// by search, and turns a tap into a real `TaskItem`.
//
// Two behaviours carry the weight here:
//   • Duplicate suppression — a template already on the list (incomplete) is
//     badged and its button disabled, so tapping through the catalog can't
//     pile up five copies of "Scout leaf undersides".
//   • Suggested dates — each template proposes an offset from today, and the
//     row shows that in words ("Due tomorrow") rather than a raw date, so the
//     catalog reads as a sequence of jobs rather than a spreadsheet.

struct TaskLibrarySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Query(sort: \TaskItem.dueDate) private var tasks: [TaskItem]

    @State private var query = ""
    @State private var selectedCategory: TaskCategory? = nil
    /// Templates added during this sheet's lifetime, so the row can flip to an
    /// "Added" state immediately instead of waiting for the query to refill.
    @State private var addedIDs: Set<String> = []
    @State private var lastAddedTitle: String? = nil

    private var visibleCategories: [TaskCategory] {
        TaskLibrary.categories(withMatchesFor: query)
    }

    private var visibleTemplates: [TaskTemplate] {
        if let category = selectedCategory {
            return TaskLibrary.templates(in: category, matching: query)
        }
        return TaskLibrary.templates(matching: query)
    }

    var body: some View {
        NavigationStack {
            List {
                categoryChips

                if visibleTemplates.isEmpty {
                    ContentUnavailableView(
                        searchResultTitle,
                        systemImage: "magnifyingglass",
                        description: Text("Try a different word, or clear the category filter.")
                    )
                } else if selectedCategory == nil {
                    // Grouped view: every category in catalog order, so the
                    // sheet reads as a table of contents rather than a flat 50.
                    ForEach(visibleCategories) { category in
                        Section(category.label) {
                            ForEach(TaskLibrary.templates(in: category, matching: query)) { template in
                                templateRow(template)
                            }
                        }
                    }
                } else {
                    Section(selectedCategory!.label) {
                        ForEach(visibleTemplates) { template in
                            templateRow(template)
                        }
                    }
                }

                footer
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Common Tasks")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .automatic),
                        prompt: "Search tasks")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .animation(reduceMotion ? nil : .default, value: addedIDs)
            .overlay(alignment: .bottom) {
                if let lastAddedTitle {
                    addedBanner(lastAddedTitle)
                }
            }
        }
    }

    // MARK: Pieces

    /// Horizontally scrolling category chips. "All" resets the filter; chips
    /// for categories with no search matches disappear instead of showing
    /// empty sections.
    private var categoryChips: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    chip(label: "All", icon: "square.grid.2x2", isSelected: selectedCategory == nil) {
                        selectedCategory = nil
                    }
                    ForEach(visibleCategories) { category in
                        chip(label: category.label, icon: category.icon,
                             isSelected: selectedCategory == category)
                        {
                            selectedCategory = selectedCategory == category ? nil : category
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
            .listRowSeparator(.hidden)
        }
    }

    private func chip(label: String, icon: String, isSelected: Bool,
                      action: @escaping () -> Void) -> some View
    {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption)
                Text(label)
                    .font(.caption)
                    .fontWeight(isSelected ? .semibold : .regular)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(isSelected ? Color.gardenPrimary.opacity(0.18) : Color.gardenSurface,
                        in: Capsule())
            .foregroundStyle(isSelected ? Color.gardenPrimary : Color.secondary)
            .overlay(
                Capsule().strokeBorder(isSelected ? Color.gardenPrimary.opacity(0.5) : .clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private func templateRow(_ template: TaskTemplate) -> some View {
        let isDuplicate = TaskLibrary.isDuplicate(title: template.title, among: tasks)
        let isAdded = addedIDs.contains(template.id)
        let isDisabled = isAdded || isDuplicate

        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: template.icon)
                .font(.body)
                .foregroundStyle(isDisabled ? Color.secondary : Color.gardenPrimary)
                .frame(width: 26)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(template.title)
                    .font(Font.gardenBody)
                    .foregroundStyle(isDisabled ? .secondary : .primary)

                Text(template.detail)
                    .font(Font.gardenCaption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    Image(systemName: isDuplicate ? "checkmark.circle.fill" : "calendar")
                        .font(.caption2)
                    Text(isDuplicate ? "Already on your list" : TaskLibrary.dueLabel(for: template))
                        .font(.caption2)
                }
                .foregroundStyle(isDuplicate ? Color.gardenSuccess : Color.secondary)
            }

            Spacer(minLength: 4)

            Button {
                add(template)
            } label: {
                Image(systemName: isAdded ? "checkmark.circle.fill" : "plus.circle.fill")
                    .font(.title3)
                    .foregroundStyle(isAdded ? Color.gardenSuccess : Color.gardenPrimary)
            }
            .buttonStyle(.plain)
            .disabled(isDisabled)
            .accessibilityLabel(isAdded ? "Added \(template.title)" : "Add \(template.title)")
            .accessibilityHint(isDisabled ? "" : "Adds it to your task list")
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var footer: some View {
        Section {
            Text(
                "\(TaskLibrary.all.count) common jobs across \(TaskCategory.allCases.count) categories. Adding one creates a normal task you can complete, reschedule, or delete."
            )
            .font(Font.gardenCaption)
            .foregroundStyle(.secondary)
        }
    }

    private func addedBanner(_ title: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Color.gardenSuccess)
            Text("Added \(title)")
                .font(Font.gardenCaption)
            Spacer()
            Button("Undo") { undoLastAdd() }
                .font(Font.gardenCaption)
                .fontWeight(.semibold)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.opacity(0.1), lineWidth: 1))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .transition(reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity))
    }

    private var searchResultTitle: LocalizedStringKey {
        query.isEmpty ? "Nothing here" : "No matches for “\(query)”"
    }

    // MARK: Actions

    private func add(_ template: TaskTemplate) {
        // Re-check against the live query: a row can be stale if the user
        // completed the matching task from another screen mid-sheet.
        guard !TaskLibrary.isDuplicate(title: template.title, among: tasks) else { return }

        let task = TaskLibrary.makeTask(
            from: template,
            dueDate: TaskLibrary.suggestedDueDate(for: template)
        )
        modelContext.insert(task)

        addedIDs.insert(template.id)
        lastAddedTitle = template.title
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    /// Removes the task just added, so a mis-tap is one tap to reverse.
    private func undoLastAdd() {
        guard let title = lastAddedTitle else { return }
        if let task = tasks.last(where: { $0.title == title && !addedIDs.isEmpty }) {
            modelContext.delete(task)
        }
        // `Set.removeAll(where:)` is iOS 18+; the target is 17.0, so filter
        // into a new set instead (keeps the "Added" badges in sync).
        addedIDs = Set(addedIDs.filter { id in
            TaskLibrary.all.first(where: { $0.id == id })?.title != title
        })
        lastAddedTitle = nil
    }
}

// G-9: seeded preview — see PreviewData in DesignSystem.swift.
#Preview {
    TaskLibrarySheet()
        .previewEnvironment()
}
