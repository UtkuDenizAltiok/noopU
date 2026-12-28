package com.noop.ui

import com.noop.analytics.SkinTempDisplay
import com.noop.widget.StressTrace
import org.junit.Assert.assertEquals
import org.junit.Test

class ReadingPrecisionTest {
    @Test fun oneDecimalMatchesChargeAcrossMeasurementSurfaces() {
        assertEquals("72.3 kg", UnitFormatter.massFromKilograms(72.25, UnitSystem.METRIC))
        assertEquals("5.1 km", UnitFormatter.distanceFromKilometers(5.05, UnitSystem.METRIC))
        assertEquals("36.3 °C", UnitFormatter.temperatureFromCelsius(36.25, TemperatureUnit.CELSIUS))
        assertEquals("-0.3 °C", UnitFormatter.temperatureDeltaFromCelsius(-0.25, TemperatureUnit.CELSIUS))
        assertEquals("0.0 °C", UnitFormatter.temperatureDeltaFromCelsius(-0.01, TemperatureUnit.CELSIUS))
        assertEquals("-0.3", SkinTempDisplay.numberString(-0.25, SkinTempDisplay.Kind.DEVIATION, false))
        assertEquals("+0.3", SkinTempDisplay.numberString(0.25, SkinTempDisplay.Kind.DEVIATION, false))
    }

    @Test fun conversionComesBeforeRounding() {
        assertEquals("0.5 °F", UnitFormatter.temperatureDeltaFromCelsius(0.25, TemperatureUnit.FAHRENHEIT))
        assertEquals("-0.5 °F", UnitFormatter.temperatureDeltaFromCelsius(-0.25, TemperatureUnit.FAHRENHEIT))
        assertEquals("97.3 °F", UnitFormatter.temperatureFromCelsius(36.25, TemperatureUnit.FAHRENHEIT))
        assertEquals("36.25 °C", UnitFormatter.temperatureFromCelsius(36.25, TemperatureUnit.CELSIUS, 2))
        for (quarters in -20..20) {
            val tenths = (kotlin.math.abs(quarters) * 9 + 1) / 2
            val sign = if (quarters < 0) "-" else ""
            assertEquals("$sign${tenths / 10}.${tenths % 10} °F",
                UnitFormatter.temperatureDeltaFromCelsius(quarters / 4.0, TemperatureUnit.FAHRENHEIT))
        }
    }

    @Test fun malformedReadingsDoNotBecomeZero() {
        for (bad in listOf(Double.NaN, Double.POSITIVE_INFINITY, Double.NEGATIVE_INFINITY)) {
            assertEquals("—", UnitFormatter.oneDecimal(bad))
            assertEquals("—", UnitFormatter.distanceFromMeters(bad, UnitSystem.METRIC))
            assertEquals("—", UnitFormatter.heightFromCentimeters(bad, UnitSystem.IMPERIAL))
            assertEquals("—", UnitFormatter.paceFromSecPerKm(bad, UnitSystem.METRIC))
            assertEquals("—", StressTrace.formatLevel(bad))
            assertEquals("—", StressTrace.formatRatio(bad))
        }
        assertEquals("3.0", StressTrace.formatLevel(Double.MAX_VALUE))
        assertEquals("—", StressTrace.formatRatio(Double.MAX_VALUE))
        assertEquals("0.4", StressTrace.formatLevel(Math.nextDown(0.45)))
        assertEquals("0.5", StressTrace.formatRatio(Math.nextUp(0.45)))
    }
}
