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
        
        guard let (lat, lon) = await geocodeLocation(location) else {
            error = "Couldn't find \"\(location)\". Check the city or ZIP in Settings → Edit Profile."
            return
        }
        
        do {
            // One fetch; frost alerts are derived from the same forecast
            // (audit 2026-12-16 §4.6 — the old code fetched twice).
            forecast = try await WeatherService.forecast(latitude: lat, longitude: lon)
            frostAlerts = WeatherService.frostAlerts(from: forecast)
        } catch {
            self.error = "Couldn't load the forecast: \(error.localizedDescription)"
        }
    }
    
    /// Geocode the profile location with CLGeocoder (Apple, keyless) —
    /// handles city names and US ZIP codes. Falls back to a small city table.
    /// Returns nil when nothing matches, so the view can say so instead of
    /// silently showing weather for the center of the United States
    /// (audit 2026-12-16 §4.6).
    private func geocodeLocation(_ location: String) async -> (Double, Double)? {
        // 1. Real geocoding (Apple, keyless) — works for city names and US ZIP codes.
        let placemarks = try? await CLGeocoder().geocodeAddressString(location)
        if let first = placemarks?.first?.location {
            return (first.coordinate.latitude, first.coordinate.longitude)
        }
        
        // 2. Fallback: approximate coordinates for major US cities.
        let cityMap: [String: (Double, Double)] = [
            "kansas": (39.0, -98.5),
            "wichita": (37.7, -97.3),
            "denver": (39.7, -104.9),
            "chicago": (41.9, -87.6),
            "new york": (40.7, -74.0),
            "los angeles": (34.1, -118.2),
            "seattle": (47.6, -122.3),
            "portland": (45.5, -122.7),
            "phoenix": (33.5, -112.1),
            "austin": (30.3, -97.7),
            "dallas": (32.8, -96.8),
            "houston": (29.8, -95.4),
            "atlanta": (33.7, -84.4),
            "miami": (25.8, -80.2),
            "boston": (42.4, -71.1),
            "minneapolis": (45.0, -93.3),
            "milwaukee": (43.0, -87.9),
            "omaha": (41.3, -95.9),
            "lincoln": (40.8, -96.7)
        ]
        
        let lower = location.lowercased()
        for (key, coords) in cityMap {
            if lower.contains(key) {
                return coords
            }
        }
        
        // No match — let the caller surface an explicit error.
        return nil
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
