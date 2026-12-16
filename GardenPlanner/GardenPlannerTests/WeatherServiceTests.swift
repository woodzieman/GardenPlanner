import XCTest
@testable import GardenPlanner

/// Frost-alert derivation and watering advice — pure logic over Forecast/PlantInstance.
final class WeatherServiceTests: XCTestCase {

    private func forecast(
        min: Double, max: Double = 10, precip: Double = 0,
        wind: Double = 5, humidity: Double = 50
    ) -> WeatherService.Forecast {
        WeatherService.Forecast(
            temperature: min, temperatureMax: max,
            precipitation: precip, windSpeed: wind, humidity: humidity
        )
    }

    private func plant(
        _ name: String,
        need: WaterNeed? = nil,
        status: PlantStatus = .planted,
        wetness: WetnessLevel? = nil
    ) -> PlantInstance {
        let p = PlantInstance(varietyName: name, quantity: 1, status: status)
        if let need {
            p.variety = Variety(
                name: name, family: "", category: .vegetable,
                spacing: 1, depth: 1, daysToMature: 1,
                sunReq: .fullSun, moistureReq: .moderate,
                frostTolerance: .hardy, waterNeed: need,
                sowOffset: 0, transplantOffset: 0,
                harvestWindow: 0, sfgPerSquare: 1
            )
        }
        if let wetness {
            p.zone = SurfaceZone(name: "z", wetness: wetness)
        }
        return p
    }

    // MARK: - frostAlerts

    func testFrostAlertsSeverityAndThreeDayWindow() throws {
        let days = [
            forecast(min: 2),    // watch (0–4 °C)
            forecast(min: -1),   // warning (< 0 °C)
            forecast(min: 5),    // no alert (≥ 4 °C)
            forecast(min: -10),  // ignored: beyond the 3-day window
        ]
        let alerts = WeatherService.frostAlerts(from: days)
        XCTAssertEqual(alerts.count, 2)
        XCTAssertEqual(alerts[0].minTemperature, 2)

        if case .watch = alerts[0].severity {} else { XCTFail("expected .watch for 2 °C") }
        if case .warning = alerts[1].severity {} else { XCTFail("expected .warning for -1 °C") }

        // Alert dates are today and today+1.
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        XCTAssertEqual(cal.dateComponents([.day], from: today, to: alerts[0].alertDate).day, 0)
        XCTAssertEqual(cal.dateComponents([.day], from: today, to: alerts[1].alertDate).day, 1)
    }

    func testFrostAlertsEmptyWhenMild() {
        let days = (0..<3).map { _ in forecast(min: 6) }
        XCTAssertEqual(WeatherService.frostAlerts(from: days).count, 0)
    }

    func testFrostAlertsBoundaryAtThreshold() {
        // The risk threshold is strictly "< 4 °C".
        XCTAssertEqual(WeatherService.frostAlerts(from: [forecast(min: 4)]).count, 0)
        XCTAssertEqual(WeatherService.frostAlerts(from: [forecast(min: 3.9)]).count, 1)
    }

    // MARK: - wateringAdvice

    func testWateringAdviceRequiresAtLeastTwoForecastDays() {
        XCTAssertEqual(
            WeatherService.wateringAdvice(forecast: [forecast(min: 5)], plants: [plant("Kale")]).count, 0
        )
        XCTAssertEqual(
            WeatherService.wateringAdvice(forecast: [], plants: []).count, 0
        )
    }

    func testWateringAdviceSkipsHarvestedAndDead() {
        let days = [forecast(min: 5), forecast(min: 5)]
        let plants = [plant("Kale", status: .harvested), plant("Beet", status: .dead)]
        XCTAssertEqual(WeatherService.wateringAdvice(forecast: days, plants: plants).count, 0)
    }

    func testWateringAdviceRainSkipsEvenThirstyPlants() {
        // 3 × 8 mm = 24 mm ≥ 20 mm full-skip threshold.
        let days = [
            forecast(min: 5, precip: 8), forecast(min: 5, precip: 8), forecast(min: 5, precip: 8),
        ]
        let advice = WeatherService.wateringAdvice(forecast: days, plants: [plant("Tomatoes", need: .veryHigh)])
        XCTAssertEqual(advice.count, 1)
        XCTAssertEqual(advice.first?.level, .skip)
    }

    func testWateringAdviceHotDryUrgentForThirstyPlants() {
        // No rain; max 30 °C ≥ 26 and humidity 20 ≤ 35 → dry-and-hot.
        let days = [
            forecast(min: 15, max: 30, precip: 0, humidity: 20),
            forecast(min: 15, max: 28, precip: 0, humidity: 30),
        ]
        let advice = WeatherService.wateringAdvice(forecast: days, plants: [plant("Tomatoes", need: .veryHigh)])
        XCTAssertEqual(advice.first?.level, .urgent)
    }

    func testWateringAdviceHotDrySkipsLowNeedPlants() {
        let days = [
            forecast(min: 15, max: 30, precip: 0, humidity: 20),
            forecast(min: 15, max: 28, precip: 0, humidity: 30),
        ]
        let advice = WeatherService.wateringAdvice(forecast: days, plants: [plant("Rosemary", need: .low)])
        XCTAssertEqual(advice.first?.level, .skip)
    }

    func testWateringAdviceMildBaselineFollowsWaterNeed() {
        // Little rain, no heat: veryHigh → urgent, moderate → normal, low → skip.
        let days = [
            forecast(min: 10, max: 18, precip: 1, humidity: 60),
            forecast(min: 10, max: 18, precip: 1, humidity: 60),
        ]
        let advice = WeatherService.wateringAdvice(forecast: days, plants: [
            plant("Tomatoes", need: .veryHigh),
            plant("Kale", need: .moderate),
            plant("Sage", need: .low),
        ])
        let byTarget = Dictionary(uniqueKeysWithValues: advice.map { ($0.target, $0.level) })
        XCTAssertEqual(byTarget["Tomatoes"], .urgent)
        XCTAssertEqual(byTarget["Kale"], .normal)
        XCTAssertEqual(byTarget["Sage"], .skip)
    }

    func testWateringAdviceDryZoneNudgesUrgency() {
        let days = [
            forecast(min: 10, max: 18, precip: 1, humidity: 60),
            forecast(min: 10, max: 18, precip: 1, humidity: 60),
        ]
        // Moderate need → normal baseline; a dry zone nudges one step up.
        let advice = WeatherService.wateringAdvice(
            forecast: days, plants: [plant("Kale", need: .moderate, wetness: .dry)]
        )
        XCTAssertEqual(advice.first?.level, .urgent)
    }
}
