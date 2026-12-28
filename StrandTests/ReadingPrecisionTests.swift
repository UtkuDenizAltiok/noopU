import XCTest
import StrandAnalytics
@testable import Strand

final class ReadingPrecisionTests: XCTestCase {
    func testOneDecimalMatchesChargeAcrossTheMeasurementSurfaces() {
        XCTAssertEqual(UnitFormatter.massFromKilograms(72.25, system: .metric), "72.3 kg")
        XCTAssertEqual(UnitFormatter.distanceFromKilometers(5.05, system: .metric), "5.1 km")
        XCTAssertEqual(UnitFormatter.temperatureFromCelsius(36.25, unit: .celsius), "36.3 °C")
        XCTAssertEqual(UnitFormatter.temperatureDeltaFromCelsius(-0.25, unit: .celsius), "-0.3 °C")
        XCTAssertEqual(UnitFormatter.temperatureDeltaFromCelsius(-0.01, unit: .celsius), "0.0 °C")
        XCTAssertEqual(SkinTempDisplay.numberString(-0.25, kind: .deviation, fahrenheit: false), "-0.3")
        XCTAssertEqual(SkinTempDisplay.numberString(0.25, kind: .deviation, fahrenheit: false), "+0.3")
        XCTAssertEqual(UnitFormatter.skinTempSignalPhrase(0.25, fahrenheit: false,
                                                         locale: Locale(identifier: "de_DE")), "+0,3 Δ°C")
    }

    func testConversionComesBeforeRounding() {
        XCTAssertEqual(UnitFormatter.temperatureDeltaFromCelsius(0.25, unit: .fahrenheit), "0.5 °F")
        XCTAssertEqual(UnitFormatter.temperatureDeltaFromCelsius(-0.25, unit: .fahrenheit), "-0.5 °F")
        XCTAssertEqual(UnitFormatter.temperatureFromCelsius(36.25, unit: .fahrenheit), "97.3 °F")
        XCTAssertEqual(UnitFormatter.temperatureFromCelsius(36.25, unit: .celsius, decimals: 2), "36.25 °C")
    }

    func testInvalidInputsDoNotCrashViewsOrManufactureZero() {
        for bad in [Double.nan, .infinity, -.infinity] {
            XCTAssertEqual(UnitFormatter.oneDecimal(bad), "—")
            XCTAssertEqual(UnitFormatter.distanceFromMeters(bad, system: .metric), "—")
            XCTAssertEqual(UnitFormatter.heightFromCentimeters(bad, system: .imperial), "—")
            XCTAssertEqual(UnitFormatter.paceFromSecPerKm(bad, system: .metric), "—")
            XCTAssertEqual(StressTrace.formatLevel(bad), "—")
            XCTAssertEqual(StressTrace.formatRatio(bad), "—")
        }
        XCTAssertEqual(StressTrace.formatLevel(Double.greatestFiniteMagnitude), "3.0")
        XCTAssertEqual(StressTrace.formatRatio(Double.greatestFiniteMagnitude), "—")
        XCTAssertEqual(StressTrace.formatLevel(0.45.nextDown), "0.4")
        XCTAssertEqual(StressTrace.formatRatio(0.45.nextUp), "0.5")
    }
}
