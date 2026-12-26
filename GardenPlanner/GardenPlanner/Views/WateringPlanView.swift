import SwiftData
import SwiftUI

/// Watering Plan (idea #4 from the 2026-12-16 brainstorm) — per-bed watering
/// verdicts built on `WateringPlanService`: zone wetness + plant water needs +
/// the 3-day rain forecast, plus drip-line length estimates from bed geometry.
///
/// Complements WeatherView's per-plant advice with a "walk the beds" checklist.
struct WateringPlanView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Garden.name) private var gardens: [Garden]
    @Query private var existingTasks: [TaskItem]
    @State private var wateringTaskMessage: String?
    @State private var selectedGardenID: UUID?
    @State private var forecast: [WeatherService.Forecast] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    /// Falls back to the shared garden selection (GUI #1) until the user
    /// explicitly picks one here.
    private var selectedGarden: Garden? {
        if let id = selectedGardenID {
            return gardens.first { $0.id == id }
        }
        return GardenSelection.load(in: gardens)
    }

    private var plans: [ZoneWateringPlan] {
        guard let garden = selectedGarden, !forecast.isEmpty else { return [] }
        return WateringPlanService.plan(for: garden, forecast: forecast)
    }

    private var rain3d: Double {
        forecast.prefix(3).reduce(0) { $0 + $1.precipitation }
    }

    var body: some View {
        NavigationStack {
            List {
                if gardens.isEmpty {
                    // GUI #17: standard empty state.
                    ContentUnavailableView(
                        "No gardens yet",
                        systemImage: "leaf.fill",
                        description: Text("Create a garden first, then build a watering plan.")
                    )
                } else {
                    Picker("Garden", selection: $selectedGardenID) {
                        Text("Select…").tag(nil as UUID?)
                        ForEach(gardens) { garden in
                            Text(garden.name).tag(garden.id)
                        }
                    }
                    .onChange(of: selectedGardenID) { _, newValue in
                        forecast = []
                        errorMessage = nil
                        // GUI #1: keep the shared selection in sync.
                        GardenSelection.save(gardens.first { $0.id == newValue })
                    }

                    if let garden = selectedGarden {
                        loadButton(for: garden)

                        if isLoading {
                            HStack {
                                ProgressView()
                                Text("Checking the forecast…")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } else if let errorMessage {
                            Label(errorMessage, systemImage: "exclamationmark.triangle")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        } else if plans.isEmpty, !forecast.isEmpty {
                            Text("No planted beds to water yet.")
                                .foregroundStyle(.secondary)
                        } else {
                            if !forecast.isEmpty {
                                Section {
                                    Label(
                                        String(format: "%.1f mm of rain expected in the next 3 days", rain3d),
                                        systemImage: "cloud.rain"
                                    )
                                    .font(.caption)
                                    .foregroundStyle(rain3d >= 8 ? .blue : .secondary)
                                }
                            }

                            ForEach(plans) { plan in
                                zoneRow(plan)
                            }

                            let urgent = plans.filter { $0.level == .urgent }
                            if !urgent.isEmpty {
                                Button {
                                    addUrgentBedsAsTasks(for: urgent)
                                } label: {
                                    Label("Add \(urgent.count) urgent bed(s) as tasks", systemImage: "checkmark.circle")
                                }
                                if let wateringTaskMessage {
                                    Text(wateringTaskMessage)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            Section {
                                Text(
                                    "Verdicts combine each bed's wetness setting, its plants' water needs, and the forecast. Drip-line estimates come from your bed geometry."
                                )
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Watering Plan")
            .onAppear {
                // GUI #1: default to the shared garden selection.
                if selectedGardenID == nil {
                    selectedGardenID = GardenSelection.load(in: gardens)?.id
                }
            }
            // GUI #9: pull-to-refresh for the forecast-driven plan.
            .refreshable {
                if let garden = selectedGarden {
                    await loadPlan(for: garden)
                }
            }
        }
    }

    // MARK: - Pieces

    @ViewBuilder
    private func loadButton(for garden: Garden) -> some View {
        Button {
            Task { await loadPlan(for: garden) }
        } label: {
            Label(forecast.isEmpty ? "Build watering plan" : "Refresh plan", systemImage: "arrow.clockwise")
        }
        .disabled(isLoading)
    }

    private func zoneRow(_ plan: ZoneWateringPlan) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: levelIcon(plan.level))
                    .foregroundStyle(levelColor(plan.level))
                    // GUI #11: verdicts were color+icon only — give VoiceOver the words.
                    .accessibilityLabel(verdictLabel(plan.level))
                Text(plan.zoneName)
                    .font(.body)
                    .fontWeight(.medium)
                Spacer()
                Text("\(plan.plantCount) plant\(plan.plantCount == 1 ? "" : "s")")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Text(plan.message)
                .font(.caption)
                .foregroundStyle(levelColor(plan.level))

            HStack(spacing: 12) {
                if let drip = plan.dripLineMeters, drip > 0 {
                    Label("≈ \(Int(drip)) m drip line", systemImage: "drop")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if plan.rainBarrelHint {
                    Label("Rain barrel or deep soak", systemImage: "drop.triangle")
                        .font(.caption2)
                        .foregroundStyle(.blue)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func levelIcon(_ level: WeatherService.WateringAdvice.Level) -> String {
        switch level {
        case .skip: "checkmark.circle.fill"
        case .normal: "drop.fill"
        case .urgent: "exclamationmark.triangle.fill"
        }
    }

    private func levelColor(_ level: WeatherService.WateringAdvice.Level) -> Color {
        switch level {
        case .skip: .gardenSuccess
        case .normal: .blue
        case .urgent: .gardenWarning
        }
    }

    /// GUI #11: verbal verdicts for assistive tech.
    private func verdictLabel(_ level: WeatherService.WateringAdvice.Level) -> String {
        switch level {
        case .skip: "No watering needed"
        case .normal: "Normal watering"
        case .urgent: "Urgent — water today"
        }
    }

    /// Persist one due-today task per urgent bed, skipping beds that
    /// already have an incomplete task for today (refresh-safe).
    @MainActor
    private func addUrgentBedsAsTasks(for urgent: [ZoneWateringPlan]) {
        let candidates = urgent.map { plan in
            TaskItem(title: "Water \(plan.zoneName)", dueDate: Calendar.current.startOfDay(for: Date()), isManual: true)
        }
        let fresh = WateringPlanService.newWateringTasks(existing: existingTasks, candidates: candidates)
        guard !fresh.isEmpty else {
            wateringTaskMessage = "Urgent beds already have tasks for today."
            return
        }
        fresh.forEach { modelContext.insert($0) }
        do {
            try modelContext.save()
            wateringTaskMessage = "Added \(fresh.count) watering task(s) for today."
        } catch {
            fresh.forEach { modelContext.delete($0) }
            wateringTaskMessage = "Couldn't save the tasks: \(error.localizedDescription)"
        }
    }

    // MARK: - Loading

    @MainActor
    private func loadPlan(for garden: Garden) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        guard let location = garden.profile?.location,
              !location.isEmpty,
              location.lowercased() != "auto"
        else {
            errorMessage = "Add your city or ZIP in Settings → Edit Profile to get local weather."
            return
        }

        guard let (lat, lon) = await WeatherService.geocode(location) else {
            errorMessage = "Couldn't find \"\(location)\". Check the city or ZIP in Settings → Edit Profile."
            return
        }

        do {
            forecast = try await WeatherService.forecast(latitude: lat, longitude: lon)
        } catch {
            errorMessage = "Couldn't load the forecast: \(error.localizedDescription)"
        }
    }
}

#Preview {
    WateringPlanView()
        .previewEnvironment()
}
