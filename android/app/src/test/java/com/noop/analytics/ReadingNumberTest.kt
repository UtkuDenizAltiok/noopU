package com.noop.analytics

import java.util.Locale
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The independent integer reference and optimized Swift agree on all signed and unsigned labels. */
class ReadingNumberTest {
    @Test fun exactGridAndAdjacentRepresentableValues() {
        var count = 0
        var hash = 0L
        fun feed(value: Double) {
            for (signed in listOf(false, true)) {
                val text = ReadingNumber.oneDecimal(value, signed)
                for (b in text.toByteArray(Charsets.UTF_8)) hash = hash * 31 + (b.toInt() and 255)
                hash = hash * 31 + 10
                count++
            }
        }
        for (i in -12_800..12_800) feed(i / 100.0)
        for (i in 0 until 1280) {
            val middle = (2 * i + 1) / 20.0
            for (v in listOf(Math.nextDown(middle), middle, Math.nextUp(middle))) {
                feed(v)
                feed(-v)
            }
        }
        for (v in listOf(Double.NaN, Double.POSITIVE_INFINITY, Double.NEGATIVE_INFINITY,
            Double.MAX_VALUE, -Double.MAX_VALUE, -0.0)) feed(v)
        assertEquals(66_574, count)
        assertEquals("b0917b9cdfb2f6fb", hash.toULong().toString(16))
    }

    @Test fun fixedAndLocalizedOutputUseTheSameReading() {
        assertEquals("0.4", ReadingNumber.oneDecimal(Math.nextDown(0.45)))
        assertEquals("0.5", ReadingNumber.oneDecimal(0.45))
        assertEquals("0.5", ReadingNumber.oneDecimal(Math.nextUp(0.45)))
        assertEquals("15.1", ReadingNumber.oneDecimal(15.05))
        assertEquals("15,1", ReadingNumber.oneDecimal(15.05, locale = Locale.GERMANY))
        assertEquals("+0.0", ReadingNumber.oneDecimal(-0.04, signed = true))
        assertEquals("0.0", ReadingNumber.oneDecimal(-0.04))
        assertNull(ReadingNumber.tenths(Double.POSITIVE_INFINITY))
        assertNull(ReadingNumber.tenths(Double.NaN))
        assertNull(ReadingNumber.tenths(-Double.MAX_VALUE))
        assertEquals(0.4, RecoveryDrivers.displayRounded(Math.nextDown(0.45), 1), 0.0)
        assertEquals(-0.5, RecoveryDrivers.displayRounded(-0.45, 1), 0.0)
    }
}
