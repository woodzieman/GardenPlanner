import SwiftUI

/// Track view — navigation hub for Calendar, Tasks, Harvest, Journal, and Weather.
/// All sub-features for tracking your growing season.
struct TrackView: View {
    var body: some View {
        NavigationStack {
            List {
                // Calendar
                NavigationLink {
                    PlantingCalendarView()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "calendar")
                            .accessibilityLabel("Planting calendar icon")
                            .font(.title3)
                            .foregroundStyle(.blue)
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Planting Calendar")
                                .font(.body)
                            Text("Sow, transplant, and harvest dates")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                
                // Planting Health
                NavigationLink {
                    PlantingHealthView()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "heart.shape")
                            .accessibilityLabel("Planting health icon")
                            .font(.title3)
                            .foregroundStyle(.pink)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Planting Health")
                                .font(.body)
                            Text("Placement matches and companion conflicts")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                // Tasks
                NavigationLink {
                    TasksView()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.circle")
                            .accessibilityLabel("Tasks icon")
                            .font(.title3)
                            .foregroundStyle(.green)
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Tasks")
                                .font(.body)
                            Text("Weekly to-do list from your calendar")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                
                // Season History
                NavigationLink {
                    SeasonHistoryView()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "calendar.arrow.forward")
                            .accessibilityLabel("Season history icon")
                            .font(.title3)
                            .foregroundStyle(.orange)
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Season History")
                                .font(.body)
                            Text("Restore last season's zones + plants")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                
                // Weather
                NavigationLink {
                    WeatherView()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "cloud.sun")
                            .accessibilityLabel("Weather icon")
                            .font(.title3)
                            .foregroundStyle(.orange)
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Weather")
                                .font(.body)
                            Text("7-day forecast + frost alerts")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                
                // Harvest
                NavigationLink {
                    HarvestView()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "leaf.fill")
                            .accessibilityLabel("Harvest icon")
                            .font(.title3)
                            .foregroundStyle(.green)
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Harvest")
                                .font(.body)
                            Text("Log yields and track seasonal analytics")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                
                // Journal
                NavigationLink {
                    JournalView()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "journal.text")
                            .accessibilityLabel("Journal icon")
                            .font(.title3)
                            .foregroundStyle(.purple)
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Journal")
                                .font(.body)
                            Text("Per-plant notes and season archive")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Track Season")
        }
    }
}
