import SwiftUI
import SwiftData

/// Watering Plan (idea #4 from the 2026-12-16 brainstorm) — per-bed watering
/// verdicts built on `WateringPlanService`: zone wetness + plant water needs +
/// the 3-day rain forecast, plus drip-line length estimates from bed geometry.
///
/// Complements WeatherView's per-plant advice with a "walk the beds" checklist.
struct WateringPlanView: View {
    @Query(sort: \Garden.name) private var gardens: [Garden]
    @State private var selectedGardenID: UUID?
    @State private var forecast: [WeatherService.Forecast] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    private var selectedGarden: Garden? {
        gardens.first { $0.id == selectedGardenID }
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
                    Text("No gardens yet.").foregroundStyle(.secondary)
                } else {
                    Picker("Garden", selection: $selectedGardenID) {
                        Text("Select…").tag(nil as UUID?)
                        ForEach(gardens) { garden in
                            Text(garden.name).tag(garden.id)
                        }
                    }
                    .onChange(of: selectedGardenID) { _, _ in
                        forecast = []
                        errorMessage = nil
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
                        } else if plans.isEmpty && !forecast.isEmpty {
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

                            Section {
                                Text("Verdicts combine each bed's wetness setting, its plants' water needs, and the forecast. Drip-line estimates come from your bed geometry.")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Watering Plan")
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
        case .skip: return "checkmark.circle.fill"
        case .normal: return "drop.fill"
        case .urgent: return "exclamationmark.triangle.fill"
        }
    }

    private func levelColor(_ level: WeatherService.WateringAdvice.Level) -> Color {
        switch level {
        case .skip: return .green
        case .normal: return .blue
        case .urgent: return .orange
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
              location.lowercased() != "auto" else {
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
}
