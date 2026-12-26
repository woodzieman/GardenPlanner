import SwiftData
import SwiftUI
import UIKit

/// Today — the morning glance: overdue and due-today tasks, frost risk from
/// the cached forecast, harvests ready now, and the top health
/// recommendations for the selected garden. Everything is computed offline
/// from `@Query` rows + `ForecastStore.shared.days` (polled on launch and
/// foreground); this view never fetches, so it renders instantly and keeps
/// working with no signal.
struct TodayView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TaskItem.dueDate) private var tasks: [TaskItem]
    @Query(sort: \Garden.name) private var gardens: [Garden]
    @State private var showingAddGarden = false

    private var selectedGarden: Garden? { GardenSelection.load(in: gardens) }

    private var overdue: [TaskItem] { TodayService.overdueTasks(tasks) }
    private var dueToday: [TaskItem] { TodayService.dueTodayTasks(tasks) }
    private var upcoming: [TaskItem] { TodayService.upcomingTasks(tasks) }
    private var frostAlerts: [TodayService.FrostAlert] { TodayService.frostAlerts(from: ForecastStore.shared.days) }
    private var harvestItems: [TodayService.HarvestItem] {
        guard let garden = selectedGarden else { return [] }
        return TodayService.harvestItems(from: garden.plantInstances ?? [])
    }

    private var readyHarvests: [TodayService.HarvestItem] { TodayService.readyNow(harvestItems) }
    private var weekHarvests: [TodayService.HarvestItem] { TodayService.thisWeek(harvestItems) }
    private var recommendations: [GardenHealthService.Recommendation] {
        selectedGarden.map(GardenHealthService.recommendations(for:)) ?? []
    }

    var body: some View {
        NavigationStack {
            if gardens.isEmpty {
                ContentUnavailableView {
                    Label("Today", systemImage: "sun.max.fill")
                } description: {
                    Text(
                        "Create a garden and Today will show what needs you — overdue tasks, frost risk, and harvests ready to pick."
                    )
                } actions: {
                    Button("Create Garden") { showingAddGarden = true }
                        .buttonStyle(.borderedProminent)
                }
                .navigationTitle("Today")
            } else {
                List {
                    headerSection
                    if !overdue.isEmpty || !dueToday.isEmpty {
                        tasksSection
                    }
                    if !frostAlerts.isEmpty {
                        frostSection
                    }
                    if !readyHarvests.isEmpty || !weekHarvests.isEmpty {
                        harvestSection
                    }
                    if !recommendations.isEmpty {
                        recommendationsSection
                    }
                    if !upcoming.isEmpty {
                        upcomingSection
                    }
                    quickLinksSection
                }
                .navigationTitle("Today")
                .sheet(isPresented: $showingAddGarden) { AddGardenSheet() }
            }
        }
        .maxContentWidth()
    }

    // MARK: - Sections

    private var headerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text(Date(), format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.title2.bold())
                if let garden = selectedGarden {
                    Text(garden.name)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if let updated = ForecastStore.shared.lastUpdatedCopy {
                    Text("Forecast \(updated)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .accessibilityLabel("Forecast updated \(updated)")
                } else {
                    Text("No forecast yet — it refreshes when you open Weather or Reminders.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var tasksSection: some View {
        Section {
            ForEach(overdue) { task in
                taskRow(task, overdue: true)
            }
            ForEach(dueToday) { task in
                taskRow(task, overdue: false)
            }
        } header: {
            Text("Needs you now")
        } footer: {
            Text("Tap a circle to complete a task.")
        }
    }

    @ViewBuilder
    private func taskRow(_ task: TaskItem, overdue: Bool) -> some View {
        HStack(spacing: 10) {
            Button {
                task.completed.toggle()
                try? modelContext.save()
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                Image(systemName: task.completed ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(task.completed ? .green : (overdue ? .red : .gray))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.completed ? "Task completed" : "Task not completed")
            .accessibilityHint(task.completed ? "Mark task as not completed" : "Mark task as completed")
            Text(task.title)
            Spacer()
            if overdue {
                Text("Overdue")
                    .font(.caption.bold())
                    .foregroundStyle(.red)
                    .accessibilityLabel("Overdue")
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var frostSection: some View {
        Section("Frost") {
            ForEach(frostAlerts) { alert in
                NavigationLink {
                    WeatherView()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: alert.isWarning ? "snowflake" : "cloud.snow")
                            .foregroundStyle(alert.isWarning ? .blue : .orange)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(alert.summary)
                                .font(.body)
                            Text(alert.isWarning ? "Warning — lows below freezing" : "Watch — lows near freezing")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private var harvestSection: some View {
        Section("Harvest") {
            ForEach(readyHarvests) { item in
                NavigationLink {
                    HarvestForecastView()
                } label: {
                    harvestRow(item, urgent: true)
                }
            }
            ForEach(weekHarvests) { item in
                NavigationLink {
                    HarvestForecastView()
                } label: {
                    harvestRow(item, urgent: false)
                }
            }
        }
    }

    private func harvestRow(_ item: TodayService.HarvestItem, urgent: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: urgent ? "fork.knife" : "clock")
                .foregroundStyle(urgent ? Color.gardenWarning : .secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.quantity > 1 ? "\(item.name) ×\(item.quantity)" : item.name)
                if let zone = item.zoneName {
                    Text(zone)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(item.readiness)
                .font(.caption.bold())
                .foregroundStyle(urgent ? Color.gardenWarning : .secondary)
                .accessibilityLabel(item.readiness)
        }
    }

    private var recommendationsSection: some View {
        Section("Health recommendations") {
            ForEach(recommendations) { rec in
                NavigationLink {
                    PlantingHealthView()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: rec.systemImage)
                            .foregroundStyle(rec.isUrgent ? Color.gardenWarning : Color.gardenInfo)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(rec.title)
                                .font(.body)
                            Text(rec.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                }
            }
        }
    }

    private var upcomingSection: some View {
        Section("Coming up") {
            ForEach(upcoming) { task in
                HStack {
                    Text(task.title)
                    Spacer()
                    Text(task.dueDate, style: .date)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel("\(task.title), due \(task.dueDate.formatted(date: .abbreviated, time: .omitted))")
            }
        }
    }

    private var quickLinksSection: some View {
        Section("Jump to") {
            NavigationLink {
                RemindersView()
            } label: {
                HubRow(
                    systemImage: "bell.badge",
                    title: "Reminders",
                    subtitle: "Sow, harden off, and transplant dates",
                    tint: .indigo
                )
            }
            NavigationLink {
                WateringPlanView()
            } label: {
                HubRow(
                    systemImage: "drop.fill",
                    title: "Watering Plan",
                    subtitle: "Per-bed verdicts — add urgent beds as tasks",
                    tint: .cyan
                )
            }
            NavigationLink {
                TasksView()
            } label: {
                HubRow(
                    systemImage: "checkmark.circle",
                    title: "All Tasks",
                    subtitle: "Weekly list and common-task library",
                    tint: .green
                )
            }
        }
    }
}

#Preview {
    TodayView()
        .previewEnvironment()
}
