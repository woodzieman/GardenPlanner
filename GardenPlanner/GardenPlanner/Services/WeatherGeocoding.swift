import Foundation
import CoreLocation

// MARK: - Geocoding

extension WeatherService {
    /// Geocode a profile location (city name or US ZIP) with CLGeocoder —
    /// Apple, keyless. Falls back to a small city table so a recognized city
    /// still resolves. Returns nil when nothing matches, so callers can say so
    /// explicitly. This is the single source of truth (audit §9.1): the
    /// copies that used to live in WateringPlanService and WeatherView are gone.
    static func geocode(_ location: String) async -> (Double, Double)? {
        let placemarks = try? await CLGeocoder().geocodeAddressString(location)
        if let first = placemarks?.first?.location {
            return (first.coordinate.latitude, first.coordinate.longitude)
        }

        let cityMap: [String: (Double, Double)] = [
            "kansas": (39.0, -98.5), "wichita": (37.7, -97.3), "denver": (39.7, -104.9),
            "chicago": (41.9, -87.6), "new york": (40.7, -74.0), "los angeles": (34.1, -118.2),
            "seattle": (47.6, -122.3), "portland": (45.5, -122.7), "phoenix": (33.5, -112.1),
            "austin": (30.3, -97.7), "dallas": (32.8, -96.8), "houston": (29.8, -95.4),
            "atlanta": (33.7, -84.4), "miami": (25.8, -80.2), "boston": (42.4, -71.1),
            "minneapolis": (45.0, -93.3), "milwaukee": (43.0, -87.9), "omaha": (41.3, -95.9),
            "lincoln": (40.8, -96.7)
        ]
        let lower = location.lowercased()
        for (key, coords) in cityMap where lower.contains(key) {
            return coords
        }
        return nil
    }
}

// MARK: - Double extension for convenience

extension Double {
    var days: Double { self / 86400.0 }
}