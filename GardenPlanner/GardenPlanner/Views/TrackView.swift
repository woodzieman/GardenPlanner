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

                // Harvest Forecast ("Eat It or Preserve It")
                NavigationLink {
                    HarvestForecastView()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "fork.knife")
                            .accessibilityLabel("Harvest forecast icon")
                            .font(.title3)
                            .foregroundStyle(.red)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Harvest Forecast")
                                .font(.body)
                            Text("What's ready now — and what to do with a glut")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                // Watering Plan (per-bed)
                NavigationLink {
                    WateringPlanView()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "drop.fill")
                            .accessibilityLabel("Watering plan icon")
                            .font(.title3)
                            .foregroundStyle(.cyan)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Watering Plan")
                                .font(.body)
                            Text("Per-bed water verdicts from rain + zone wetness")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                // Rotation Planner
                NavigationLink {
                    RotationPlannerView()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .accessibilityLabel("Rotation planner icon")
                            .font(.title3)
                            .foregroundStyle(.teal)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Rotation Planner")
                                .font(.body)
                            Text("What to plant in each bed next season")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                // Pollinators & Blooms
                NavigationLink {
                    BloomSequenceView()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "flower")
                            .accessibilityLabel("Pollinators and blooms icon")
                            .font(.title3)
                            .foregroundStyle(.pink)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Pollinators & Blooms")
                                .font(.body)
                            Text("Bloom calendar and pollinator-friendly plants")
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
