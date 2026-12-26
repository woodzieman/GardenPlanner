import SwiftData
import SwiftUI

/// Track view — navigation hub for Calendar, Tasks, Harvest, Journal, and Weather.
/// Regrouped into Plan / Monitor / Log sections with live badges (GUI #2,
/// 2026-12-16 review) and built on the shared HubRow component (GUI #15).
struct TrackView: View {
    @Query private var tasks: [TaskItem]
    @Query private var gardens: [Garden]
    /// @Observable singleton (audit §4.2/§8.1): reading `dueTodayCount` in
    /// `body` is all the tracking that's needed — no property wrapper.
    private let reminderStatus = ReminderStatus.shared

    /// Tasks due today or overdue (badge on the Tasks row).
    /// Audit §7.4 accepted as-is: `tasks` is an in-memory @Query fetch (a
    /// personal garden is dozens of rows, not thousands), so the O(n) scan
    /// only runs at render time; pre-computing in a store would add staleness
    /// for no measurable gain. Revisit only if badge scans ever show in a
    /// profiler trace.
    private var dueTaskCount: Int {
        let today = Calendar.current.startOfDay(for: Date())
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: today) ?? today
        return tasks.count(where: { !$0.completed && $0.dueDate < tomorrow })
    }

    /// Plants across all gardens whose harvest date has arrived (badge).
    /// Same §7.4 acceptance as `dueTaskCount`: small in-memory arrays, render-time only.
    private var readyHarvestCount: Int {
        let now = Date()
        return gardens.reduce(0) { partial, garden in
            partial + (garden.plantInstances ?? []).count(where: { plant in
                guard let harvest = plant.harvestDate, harvest <= now else { return false }
                return plant.status != .dead && plant.status != .harvested
            })
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Plan") {
                    NavigationLink {
                        RemindersView()
                    } label: {
                        HubRow(systemImage: "bell.badge", title: "Reminders",
                               subtitle: "Sow, harden off, and transplant dates from the daily forecast",
                               tint: .indigo, badge: reminderStatus.dueTodayCount)
                    }

                    NavigationLink {
                        PlantingCalendarView()
                    } label: {
                        HubRow(systemImage: "calendar", title: "Planting Calendar",
                               subtitle: "Sow, transplant, and harvest dates", tint: .blue)
                    }

                    NavigationLink {
                        RotationPlannerView()
                    } label: {
                        HubRow(systemImage: "arrow.triangle.2.circlepath", title: "Rotation Planner",
                               subtitle: "What to plant in each bed next season", tint: .teal)
                    }

                    NavigationLink {
                        WateringPlanView()
                    } label: {
                        HubRow(systemImage: "drop.fill", title: "Watering Plan",
                               subtitle: "Per-bed water verdicts from rain + zone wetness", tint: .cyan)
                    }
                }

                Section("Monitor") {
                    NavigationLink {
                        PlantingHealthView()
                    } label: {
                        HubRow(systemImage: "heart.shape", title: "Planting Health",
                               subtitle: "Placement matches and companion conflicts", tint: .pink)
                    }

                    NavigationLink {
                        HarvestForecastView()
                    } label: {
                        HubRow(systemImage: "fork.knife", title: "Harvest Forecast",
                               subtitle: "What's ready now — and what to do with a glut",
                               tint: .red, badge: readyHarvestCount)
                    }

                    NavigationLink {
                        WeatherView()
                    } label: {
                        HubRow(systemImage: "cloud.sun", title: "Weather",
                               subtitle: "7-day forecast + frost alerts", tint: .orange)
                    }

                    NavigationLink {
                        BloomSequenceView()
                    } label: {
                        HubRow(systemImage: "flower", title: "Pollinators & Blooms",
                               subtitle: "Bloom calendar and pollinator-friendly plants", tint: .pink)
                    }
                }

                Section("Log") {
                    NavigationLink {
                        TasksView()
                    } label: {
                        HubRow(systemImage: "checkmark.circle", title: "Tasks",
                               subtitle: "Weekly to-do list from your calendar",
                               tint: .green, badge: dueTaskCount)
                    }

                    NavigationLink {
                        HarvestView()
                    } label: {
                        HubRow(systemImage: "leaf.fill", title: "Harvest",
                               subtitle: "Log yields and track seasonal analytics", tint: .green)
                    }

                    NavigationLink {
                        JournalView()
                    } label: {
                        HubRow(systemImage: "journal.text", title: "Journal",
                               subtitle: "Per-plant notes and season archive", tint: .purple)
                    }

                    NavigationLink {
                        SeasonHistoryView()
                    } label: {
                        HubRow(systemImage: "calendar.arrow.forward", title: "Season History",
                               subtitle: "Restore last season's zones + plants", tint: .orange)
                    }
                }
            }
            .navigationTitle("Track Season")
        }
        // Audit §A2/§A5: cap content width on iPad / landscape.
        .maxContentWidth()
    }
}

// G-9 (GUI audit 2026-12-17): seeded preview — see PreviewData in DesignSystem.swift.
#Preview {
    TrackView()
        .previewEnvironment()
}
