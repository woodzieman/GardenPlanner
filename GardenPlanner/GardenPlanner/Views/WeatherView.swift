import SwiftUI
import SwiftData
import CoreLocation

/// Weather view — 7-day forecast with frost alerts and planting window info.
/// Uses Open-Meteo API (free, keyless) — no server required.
struct WeatherView: View {
    @Environment(\.modelContext) private var modelContext
    
    @Query(sort: \Garden.name) private var gardens: [Garden]
    @State private var forecast: [WeatherService.Forecast] = []
    @State private var frostAlerts: [WeatherService.FrostAlert] = []
    @State private var loading = false
    @State private var error: String?
    // G-5: the forecast was never timestamped, so users couldn't tell how old
    // a safety-critical frost alert was.
    @State private var lastUpdated: Date?
    
    var body: some View {
        NavigationStack {
            Group {
                // GUI #1: respect the shared garden selection for advice.
                if let garden = GardenSelection.load(in: gardens) {
                    weatherContent(garden)
                } else {
                    ContentUnavailableView(
                        "No Garden",
                        systemImage: "cloud.sun",
                        description: Text("Create a garden first to see local weather.")
                    )
                }
            }
            .navigationTitle("Weather")
            .overlay {
                if loading {
                    ProgressView("Loading forecast...")
                }
            }
            .onAppear {
                Task {
                    await loadWeather()
                }
            }
            .refreshable {
                await loadWeather()
            }
        }
    }
    
    private func weatherContent(_ garden: Garden) -> some View {
        List {
            // G-5: freshness — "Updated h:mm" plus a stale warning past an
            // hour, so a frozen forecast is never mistaken for a live one.
            if let lastUpdated {
                Section {
                    HStack(spacing: 6) {
                        Image(systemName: "clock")
                            .accessibilityHidden(true)
                        Text("Updated \(lastUpdated.formatted(date: .omitted, time: .shortened))")
                        if Date.now.timeIntervalSince(lastUpdated) > 3600 {
                            Label("over an hour old — pull to refresh", systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }

            // Frost alerts
            if !frostAlerts.isEmpty {
                Section("Frost Alerts") {
                    ForEach(frostAlerts) { alert in
                        AlertRow(alert: alert)
                    }
                }
            }
            
            if let error = error {
                Section {
                    Label(error, systemImage: "wifi.exclamationmark")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
            
            // 7-day forecast
            Section("7-Day Forecast") {
                ForEach(Array(forecast.enumerated()), id: \.offset) { index, day in
                    forecastRow(day, dayIndex: index)
                }
            }
            
            // Watering advice (derived from the forecast above — no extra API;
            // WeatherKit evaluated & deferred, see HANDOFF_NEXT_SESSION.md)
            let watering = WeatherService.wateringAdvice(forecast: forecast, plants: garden.plantInstances ?? [])
            if !watering.isEmpty {
                Section("Watering") {
                    ForEach(watering) { item in
                        WateringAdviceRow(item: item)
                    }
                }
            } else if !forecast.isEmpty {
                Section("Watering") {
                    Label("No plants in this garden yet — add some to get watering advice.", systemImage: "drop")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            
            // Planting window
            Section("Planting Window") {
                plantingWindowInfo(garden: garden)
            }
        }
    }
    
    private func forecastRow(_ forecast: WeatherService.Forecast, dayIndex: Int) -> some View {
        let calendar = Calendar.current
        // Calendar date addition for small values (0–6 days ahead) is provably valid;
        // fallback to current date if something unexpected happens.
        let forecastDate = calendar.date(byAdding: .day, value: dayIndex, to: Date()) ?? Date()
        let dayName = forecastDate.formatted(date: .abbreviated, time: .omitted)
        
        return HStack(spacing: 12) {
            Text(dayName)
                .frame(minWidth: 60, alignment: .leading)
                .font(.body)
            
            // Temperature
            VStack(alignment: .leading, spacing: 2) {
                Image(systemName: "thermometer.medium")
                    .foregroundStyle(.orange)
                    .font(.caption)
                    .accessibilityHidden(true)
                Text("\(String(format: "%.0f", forecast.temperature))° / \(String(format: "%.0f", forecast.temperatureMax))°C")
                    .font(.body)
            }
            // GUI #12: minWidth instead of a fixed width so large Dynamic Type
            // text can expand the temperature column instead of clipping.
            .frame(minWidth: 82)
            .accessibilityLabel("Low and high temperature")
            
            // Precipitation
            Image(systemName: "cloud.rain")
                .accessibilityLabel("Precipitation")
                .foregroundStyle(.blue)
                .font(.caption)
            
            Text("\(String(format: "%.0f", forecast.precipitation))mm")
                .font(.caption)
                .foregroundStyle(.secondary)
            
            Spacer()
            
            // Wind
            Image(systemName: "wind")
                .accessibilityLabel("Wind speed")
                .foregroundStyle(.secondary)
                .font(.caption)
            
            Text("\(String(format: "%.0f", forecast.windSpeed))km/h")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
    
    private func plantingWindowInfo(garden: Garden) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Based on your frost dates (USDA Zone \(garden.profile?.usdaZone ?? "5"))")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            
            Text("Last spring frost: \(garden.profile?.lastFrostDate ?? "Apr 15")")
                .font(.caption)
            
            Text("First fall frost: \(garden.profile?.firstFrostDate ?? "Oct 15")")
                .font(.caption)
            
            Text("Growing season: ~\(growingDays(garden)) days")
                .font(.caption)
                .foregroundStyle(.green)
        }
    }
    
    private func growingDays(_ garden: Garden) -> String {
        guard let last = garden.profile?.lastFrostDate,
              let first = garden.profile?.firstFrostDate else { return "—" }
        
        let calendar = Calendar.current
        let lastParsed = FrostDateService.parseFrostDate(last, calendar: calendar)
        let firstParsed = FrostDateService.parseFrostDate(first, calendar: calendar)
        
        guard let lp = lastParsed, let fp = firstParsed, fp > lp else { return "—" }
        let days = Int(fp.timeIntervalSince(lp).days)
        return "\(days)"
    }
    
    private func loadWeather() async {
        loading = true
        error = nil
        defer { loading = false }
        
        guard let garden = gardens.first,
              let profile = garden.profile,
              let location = profile.location,
              !location.isEmpty,
              location.lowercased() != "auto" else {
            error = "Add your city or ZIP in Settings → Edit Profile to get local weather."
            return
        }
        
        guard let (lat, lon) = await WeatherService.geocode(location) else {
            error = "Couldn't find \"\(location)\". Check the city or ZIP in Settings → Edit Profile."
            return
        }
        
        do {
            // One fetch; frost alerts are derived from the same forecast
            // (audit 2026-12-16 §4.6 — the old code fetched twice).
            forecast = try await WeatherService.forecast(latitude: lat, longitude: lon)
            frostAlerts = WeatherService.frostAlerts(from: forecast)
            lastUpdated = .now
        } catch {
            self.error = "Couldn't load the forecast: \(error.localizedDescription)"
        }
    }
}

// MARK: - Frost Alert Row

struct AlertRow: View {
    let alert: WeatherService.FrostAlert
    
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: alert.severity == .warning ? "exclamationmark.triangle.fill" : "exclamationmark.circle")
                .accessibilityLabel(alert.severity == .warning ? "Frost warning icon" : "Frost watch icon")
                .foregroundStyle(alert.severity == .warning ? .red : .orange)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(alert.severity == .warning ? "Frost Warning" : "Frost Watch")
                    .font(.body)
                    .fontWeight(.medium)
                
                Text("Low: \(String(format: "%.0f", alert.minTemperature))°C on \(alert.alertDate.formatted(.dateTime.month(.abbreviated).day().year()))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Watering Advice Row

struct WateringAdviceRow: View {
    let item: WeatherService.WateringAdvice
    
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "drop.fill")
                .accessibilityLabel("Watering advice icon")
                .foregroundStyle(color)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(item.target)
                    .font(.body)
                    .fontWeight(.medium)
                Text(item.message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
    
    private var color: Color {
        switch item.level {
        case .urgent: return .orange
        case .normal: return .blue
        case .skip: return .secondary
        }
    }
}

// G-9 (GUI audit 2026-12-17): seeded preview — see PreviewData in DesignSystem.swift.
#Preview {
    WeatherView()
        .previewEnvironment()
}
