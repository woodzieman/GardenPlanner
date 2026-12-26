import Foundation
@testable import GardenPlanner
import SwiftData
import XCTest

// MARK: - TaskLibrary tests

//
// The catalog is static data, so the tests that matter are the invariants a
// human editor can quietly break: duplicate ids, a category that drifts to
// six items, an id that stops being a slug, due dates that land in the past,
// and duplicate-suppression that misses a rephrasing of the same job.

final class TaskLibraryTests: XCTestCase {
    // MARK: Catalog integrity

    func testCatalogHoldsExactlyFiftyTasks() {
        XCTAssertEqual(TaskLibrary.all.count, 50)
    }

    func testEveryTaskIDIsUnique() {
        let ids = TaskLibrary.all.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count,
                       "duplicate ids: \(duplicateValues(in: ids))")
    }

    func testEveryTaskTitleIsUnique() {
        let titles = TaskLibrary.all.map { TaskLibrary.normalize($0.title) }
        XCTAssertEqual(Set(titles).count, titles.count,
                       "duplicate titles: \(duplicateValues(in: titles))")
    }

    func testIDsAreStableSlugsNotDisplayText() {
        for task in TaskLibrary.all {
            XCTAssertEqual(task.id, task.id.lowercased(), "id has uppercase: \(task.id)")
            XCTAssertFalse(task.id.contains(" "), "id has a space: \(task.id)")
            // The id must not be a re-typed copy of the title, or editing a
            // title would silently orphan the row the picker keys on.
            XCTAssertNotEqual(task.id, TaskLibrary.normalize(task.title))
        }
    }

    func testEveryCategoryIsPopulatedAndEvenlyWeighted() {
        for category in TaskCategory.allCases {
            let count = TaskLibrary.templates(in: category).count
            XCTAssertEqual(count, 5, "\(category.rawValue) has \(count) tasks, expected 5")
        }
    }

    func testEveryTaskBelongsToACataloguedCategory() {
        let known = Set(TaskCategory.allCases.map(\.rawValue))
        for task in TaskLibrary.all {
            XCTAssertTrue(known.contains(task.category.rawValue),
                          "\(task.id) uses uncatalogued category \(task.category.rawValue)")
        }
    }

    func testTitlesAndDetailsArePopulatedAndSpecific() {
        for task in TaskLibrary.all {
            XCTAssertFalse(TaskLibrary.normalize(task.title).isEmpty, "\(task.id) has no title")
            XCTAssertLessThanOrEqual(task.title.count, 60, "\(task.id) title is too long for a row")
            // The detail is the reason the library exists over a bare list.
            XCTAssertGreaterThanOrEqual(task.detail.count, 40, "\(task.id) detail is too thin")
            XCTAssertFalse(task.icon.isEmpty, "\(task.id) has no icon")
        }
    }

    func testSuggestedOffsetsAreSane() {
        for task in TaskLibrary.all {
            XCTAssertGreaterThanOrEqual(task.suggestedOffsetDays, 0, "\(task.id) suggests a past date")
            XCTAssertLessThanOrEqual(task.suggestedOffsetDays, 90, "\(task.id) is scheduled absurdly far out")
        }
    }

    func testCategoryLabelsAndIconsAreAllPresent() {
        for category in TaskCategory.allCases {
            XCTAssertFalse(category.label.isEmpty)
            XCTAssertFalse(category.icon.isEmpty)
        }
    }

    // MARK: Search

    func testEmptyQueryReturnsWholeCatalog() {
        XCTAssertEqual(TaskLibrary.templates(matching: "").count, 50)
        XCTAssertEqual(TaskLibrary.templates(matching: "   ").count, 50)
    }

    func testSearchMatchesTitleDetailAndCategoryLabel() {
        XCTAssertFalse(TaskLibrary.templates(matching: "ph").isEmpty, "title/detail miss")
        XCTAssertFalse(TaskLibrary.templates(matching: "frost").isEmpty, "detail miss")
        XCTAssertFalse(TaskLibrary.templates(matching: "Weeding").isEmpty, "category-label miss")
    }

    func testSearchIsCaseAndWhitespaceInsensitive() {
        let lower = TaskLibrary.templates(matching: "scout leaf undersides").count
        let upper = TaskLibrary.templates(matching: "SCOUT LEAF UNDERSIDES").count
        let padded = TaskLibrary.templates(matching: "  scout   leaf  ").count
        XCTAssertGreaterThan(lower, 0)
        XCTAssertEqual(lower, upper)
        XCTAssertEqual(lower, padded)
    }

    func testNonsenseQueryReturnsNothing() {
        XCTAssertTrue(TaskLibrary.templates(matching: "zzzqqq").isEmpty)
        XCTAssertTrue(TaskLibrary.categories(withMatchesFor: "zzzqqq").isEmpty)
    }

    func testCategoryFilterIntersectsWithSearch() {
        let matches = TaskLibrary.templates(in: .harvest, matching: "frost")
        XCTAssertFalse(matches.isEmpty)
        XCTAssertTrue(matches.allSatisfy { $0.category == .harvest })
    }

    func testCategoriesWithMatchesHidesEmptyCategories() {
        // "frost" only appears in harvest copy, so the chip row must not
        // offer all ten categories.
        let categories = TaskLibrary.categories(withMatchesFor: "frost")
        XCTAssertFalse(categories.isEmpty)
        XCTAssertLessThan(categories.count, TaskCategory.allCases.count)
        for category in categories {
            XCTAssertFalse(TaskLibrary.templates(in: category, matching: "frost").isEmpty)
        }
    }

    func testTemplatesInCategoryAreSortedSoonestFirst() {
        for category in TaskCategory.allCases {
            let offsets = TaskLibrary.templates(in: category).map(\.suggestedOffsetDays)
            XCTAssertEqual(offsets, offsets.sorted(), "\(category.rawValue) is not soonest-first")
        }
    }

    // MARK: Due dates

    func testSuggestedDueDateIsStartOfDayPlusOffset() {
        let calendar = Calendar.current
        let reference = calendar.date(from: DateComponents(year: 2026, month: 6, day: 15,
                                                           hour: 23, minute: 45))!

        let immediate = template(id: "t", offset: 0)
        XCTAssertTrue(
            calendar.isDate(TaskLibrary.suggestedDueDate(for: immediate, from: reference, calendar: calendar),
                            inSameDayAs: reference),
            "offset 0 must stay on the reference day even when added late at night"
        )

        let later = template(id: "t2", offset: 7)
        let due = TaskLibrary.suggestedDueDate(for: later, from: reference, calendar: calendar)
        // Measured from *start of day*, not from the 23:45 instant: "due in 7
        // days" means seven calendar days out, which is exactly the
        // normalisation the offset exists to give. Counting from 23:45 would
        // report 6 days and 15 minutes.
        XCTAssertEqual(calendar.dateComponents([.day],
                                               from: calendar.startOfDay(for: reference),
                                               to: due).day, 7)
        XCTAssertEqual(calendar.component(.hour, from: due), 0,
                       "due date should be normalised to midnight")
    }

    func testDueLabelsReadAsWordsNearTermAndDatesFurtherOut() {
        XCTAssertEqual(TaskLibrary.dueLabel(for: template(id: "t", offset: 0)), "Due today")
        XCTAssertEqual(TaskLibrary.dueLabel(for: template(id: "t", offset: 1)), "Due tomorrow")
        XCTAssertEqual(TaskLibrary.dueLabel(for: template(id: "t", offset: 5)), "Due in 5 days")
        XCTAssertEqual(TaskLibrary.dueLabel(for: template(id: "t", offset: 14)), "Due in 14 days")

        let far = TaskLibrary.dueLabel(for: template(id: "t", offset: 15))
        XCTAssertTrue(far.hasPrefix("Due "), "far-out label should still read as a due date: \(far)")
        XCTAssertFalse(far.contains("days"), "beyond a fortnight should be an absolute date: \(far)")
    }

    // MARK: Duplicate suppression

    func testIncompleteTaskWithSameTitleIsDuplicate() {
        XCTAssertTrue(TaskLibrary.isDuplicate(title: "Test soil pH", among: [makeTask("Test soil pH")]))
    }

    func testDuplicateDetectionIgnoresCasePaddingAndInnerWhitespace() {
        let existing = [makeTask("Test soil pH")]
        XCTAssertTrue(TaskLibrary.isDuplicate(title: "test soil ph", among: existing))
        XCTAssertTrue(TaskLibrary.isDuplicate(title: "  Test   Soil pH  ", among: existing))
        XCTAssertTrue(TaskLibrary.isDuplicate(title: "TEST SOIL PH", among: existing))
    }

    func testCompletedTasksDoNotBlockReAdd() {
        // A job finished this year is still worth scheduling for next year.
        let done = makeTask("Sow cover crop")
        done.completed = true
        XCTAssertFalse(TaskLibrary.isDuplicate(title: "Sow cover crop", among: [done]))
    }

    func testDifferentTitlesAreNotDuplicates() {
        XCTAssertFalse(TaskLibrary.isDuplicate(title: "Top-dress beds with compost",
                                               among: [makeTask("Test soil pH")]))
    }

    func testEmptyListNeverReportsDuplicate() {
        XCTAssertFalse(TaskLibrary.isDuplicate(title: "Anything", among: []))
    }

    func testBlankTitleIsNotTreatedAsDuplicate() {
        let existing = [makeTask("   ")]
        XCTAssertFalse(TaskLibrary.isDuplicate(title: "", among: existing))
        XCTAssertFalse(TaskLibrary.isDuplicate(title: "Real task", among: existing))
    }

    // MARK: Task construction

    func testMakeTaskProducesManualIncompleteTaskWithSuggestedDate() {
        let source = TaskLibrary.all.first(where: { $0.id == "test-soil-ph" })
        XCTAssertNotNil(source)
        let due = TaskLibrary.suggestedDueDate(for: source!)
        let task = TaskLibrary.makeTask(from: source!, dueDate: due)

        XCTAssertEqual(task.title, source!.title)
        XCTAssertFalse(task.completed)
        // isManual is what separates a typed task from a calendar-derived one
        // in TaskRow's trailing badge; library tasks must read as typed.
        XCTAssertTrue(task.isManual)
        XCTAssertEqual(task.dueDate, due)
    }

    func testEveryTemplateCanProduceATaskWithoutCollision() {
        var seen = Set<UUID>()
        for source in TaskLibrary.all {
            let task = TaskLibrary.makeTask(from: source,
                                            dueDate: TaskLibrary.suggestedDueDate(for: source))
            XCTAssertFalse(task.title.isEmpty)
            XCTAssertTrue(seen.insert(task.id).inserted, "two templates shared a TaskItem id")
        }
    }

    func testNormalizationCollapsesWhitespaceAndCase() {
        XCTAssertEqual(TaskLibrary.normalize("  A   B "), "a b")
        XCTAssertEqual(TaskLibrary.normalize("Tab\tSeparated\n"), "tab separated")
    }

    // MARK: Helpers

    private func template(id: String, offset: Int) -> TaskTemplate {
        TaskTemplate(id: id, title: "T", category: .sowing, icon: "leaf",
                     suggestedOffsetDays: offset, detail: "d")
    }

    private func makeTask(_ title: String) -> TaskItem {
        TaskItem(title: title, dueDate: .now, completed: false, isManual: true)
    }

    private func duplicateValues(in values: [String]) -> [String] {
        var seen = Set<String>()
        var dupes = Set<String>()
        for value in values where !seen.insert(value).inserted {
            dupes.insert(value)
        }
        return Array(dupes).sorted()
    }
}
